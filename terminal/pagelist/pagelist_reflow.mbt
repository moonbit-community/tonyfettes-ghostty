///|
priv enum PageListReflowWriteResult {
  Success
  Repeat
  SkipNext
}

///|
priv struct PageListReflowCursor {
  cols : @size.CellCountInt
  rows : Array[PageListRow]
  mut node : PageListNode
  mut x : Int32
  mut pending_wrap : Bool
  mut new_rows : Int32
  mut total_rows : Int32
}

///|
priv struct PageListPreservedCursor {
  tracked_pin : PageListPin
  remaining_rows : Int32
  wrapped_rows : Int32
}

///|
fn PageList::preserved_cursor(
  self : PageList,
  grid : @grid.ScreenGridState,
  cursor_pin : PageListPin?,
) -> PageListPreservedCursor? {
  match cursor_pin {
    Some(pin) =>
      match self.tracked_pin_index(pin) {
        Some(pin_index) => {
          let pin = self.tracked_pins[pin_index]
          match self.point_from_pin_node(grid, pin, Active) {
            Some(point) => {
              let y = point.y().reinterpret_as_int()
              Some({
                tracked_pin: pin,
                remaining_rows: self.rows.to_int() - y - 1,
                wrapped_rows: self.count_wrap_continuations_left_up(grid, pin),
              })
            }
            None => None
          }
        }
        None => None
      }
    None => None
  }
}

///|
fn PageList::count_wrap_continuations_left_up(
  self : PageList,
  grid : @grid.ScreenGridState,
  pin : PageListPin,
) -> Int32 {
  match self.row_source_for_pin(pin) {
    Some(Screen(index)) => {
      let mut wrapped = 0
      for row_idx in 0..<=index {
        if row_idx < grid.rows.to_int() &&
          grid.row_state(row_idx).wrap_continuation() {
          wrapped += 1
        }
      }
      wrapped
    }
    _ => 0
  }
}

///|
pub fn PageList::resize(
  self : PageList,
  grid : @grid.ScreenGridState,
  cols : @size.CellCountInt,
  rows : @size.CellCountInt,
  cursor : @cursor.TerminalCursorState,
  saved_cursor : ScreenSavedCursor?,
) -> PageListResizeResult {
  let target_cols = @grid.screen_dimension(cols)
  let target_rows = @grid.screen_dimension(rows)
  self.viewport_pin_row_offset = None
  let cursor_pin = self.track_pin_at_point(
    grid,
    Active(@point.Coordinate::new(cursor.x(), cursor.y().to_uint())),
  )
  let saved_pin = match saved_cursor {
    Some(saved) =>
      self.track_pin_at_point(
        grid,
        Active(@point.Coordinate::new(saved.x(), saved.y().to_uint())),
      )
    None => None
  }
  let result = if target_cols == grid.cols {
    self.resize_without_reflow(
      grid, target_cols, target_rows, cursor, cursor_pin, saved_pin,
    )
  } else if target_cols > grid.cols {
    let cols_result = self.resize_cols(grid, target_cols, cursor_pin, saved_pin)
    if target_rows == cols_result.grid.rows {
      cols_result
    } else {
      self.resize_without_reflow(
        cols_result.grid,
        target_cols,
        target_rows,
        cursor,
        cursor_pin,
        saved_pin,
      )
    }
  } else {
    let rows_result = if target_rows == grid.rows {
      { grid, cursor: None, saved_cursor: None, }
    } else {
      self.resize_without_reflow(
        grid,
        grid.cols,
        target_rows,
        cursor,
        cursor_pin,
        saved_pin,
      )
    }
    self.resize_cols(rows_result.grid, target_cols, cursor_pin, saved_pin)
  }
  self.fixup_viewport(0)
  match cursor_pin {
    Some(pin) => self.untrack_pin(pin)
    None => ()
  }
  match saved_pin {
    Some(pin) => self.untrack_pin(pin)
    None => ()
  }
  result
}

///|
fn PageList::resize_without_reflow(
  self : PageList,
  grid : @grid.ScreenGridState,
  cols : @size.CellCountInt,
  rows : @size.CellCountInt,
  cursor : @cursor.TerminalCursorState,
  cursor_pin : PageListPin?,
  saved_pin : PageListPin?,
) -> PageListResizeResult {
  if cols < grid.cols {
    self.clamp_pins_to_cols(cols)
  }
  if cols != grid.cols {
    let resized_history : Array[PageListRow] = []
    self.history.each(row => {
      let resized = make_pinned_row(
        row.row,
        row.cells,
        row.link_ids,
        cols,
        row.row.wrap(),
        row.row.wrap_continuation(),
        false,
      )
      self.move_pins_for_row(row.node, row.y, resized.node, resized.y)
      resized_history.push(resized)
    })
    self.history = @deque.Deque::from_array(resized_history)
  }

  let active_rows : Array[PageListRow] = []
  for row_idx in 0..<grid.rows.to_int() {
    let row = snapshot_scrollback_row(grid, row_idx)
    active_rows.push({
      row: row.row,
      cells: row.cells,
      link_ids: row.link_ids,
      node: self.active_node,
      y: row_idx.to_uint16(),
    })
  }

  let target_rows = rows.to_int()
  let current_rows = active_rows.length()
  let grid_rows : Array[PageListRow] = []

  if target_rows < current_rows {
    let max_trim = current_rows - target_rows
    let trimmed = self.trim_trailing_blank_rows(active_rows, max_trim)
    let remaining = current_rows - trimmed
    // Match upstream PageList.resizeWithoutReflow: row shrink keeps the bottom
    // active rows after trailing blank trim. Cursor pins moved into history
    // stop resolving as active and reload to active top-left.
    let history_count = max_int(0, remaining - target_rows)

    for index in 0..<history_count {
      let source = active_rows[index]
      if self.max_rows > 0 {
        let history_row = make_pinned_row(
          source.row,
          source.cells,
          source.link_ids,
          cols,
          source.row.wrap(),
          source.row.wrap_continuation(),
          false,
        )
        self.move_pins_for_row(
          source.node,
          source.y,
          history_row.node,
          history_row.y,
        )
        self.history.push_back(history_row)
      } else {
        self.mark_pins_for_row_garbage(source)
      }
    }

    for index in history_count..<remaining {
      let row = copy_pinned_row(active_rows[index], cols)
      grid_rows.push(row)
    }
  } else if target_rows > current_rows {
    let grow_count = target_rows - current_rows
    let cursor_at_bottom = cursor.y().to_int() >= current_rows - 1
    let pull_count = if cursor_at_bottom {
      min_int(grow_count, self.history.length())
    } else {
      0
    }
    let history_keep = self.history.length() - pull_count
    let pulled_rows : Array[PageListRow] = []
    for index in history_keep..<self.history.length() {
      pulled_rows.push(copy_pinned_row(self.history[index], cols))
    }
    if pull_count > 0 {
      let history_rows : Array[PageListRow] = []
      for index in 0..<history_keep {
        history_rows.push(self.history[index])
      }
      self.history = @deque.Deque::from_array(history_rows)
    }

    for index in 0..<pulled_rows.length() {
      grid_rows.push(pulled_rows[index])
    }
    for index in 0..<active_rows.length() {
      grid_rows.push(copy_pinned_row(active_rows[index], cols))
    }
    for _ in 0..<(grow_count - pull_count) {
      let row = make_pinned_row(
        @page.PageRowState::new(),
        [],
        None,
        cols,
        false,
        false,
        false,
      )
      grid_rows.push(row)
    }
  } else {
    for index in 0..<active_rows.length() {
      grid_rows.push(copy_pinned_row(active_rows[index], cols))
    }
  }

  self.trim_history() |> ignore

  let resized_grid = screen_grid_from_rows(
    rows,
    cols,
    grid_rows,
    self.style_table,
    self.hyperlink_table,
    self.grapheme_table,
  )
  let active_node = PageListNode::new({
    rows: resized_grid.rows,
    cols: resized_grid.cols,
    descs: resized_grid.descs,
    cells: resized_grid.cells,
    link_ids: resized_grid.link_ids,
  })
  self.active_node = active_node
  self.grid = resized_grid
  self.rows = resized_grid.rows
  self.cols = resized_grid.cols
  for row_idx in 0..<grid_rows.length() {
    self.move_pins_for_row(
      grid_rows[row_idx].node,
      grid_rows[row_idx].y,
      active_node,
      row_idx.to_uint16(),
    )
  }

  {
    grid: resized_grid,
    cursor: self.page_point_from_pin_rows(grid_rows, cols, cursor_pin),
    saved_cursor: self.page_point_from_pin_rows(grid_rows, cols, saved_pin),
  }
}

///|
fn PageList::resize_cols(
  self : PageList,
  grid : @grid.ScreenGridState,
  cols : @size.CellCountInt,
  cursor_pin : PageListPin?,
  saved_pin : PageListPin?,
) -> PageListResizeResult {
  let preserved_cursor = self.preserved_cursor(grid, cursor_pin)
  self.cols = cols

  let source_rows : Array[PageListRow] = []
  for row in self.history {
    source_rows.push(row)
  }
  for row_idx in 0..<grid.rows.to_int() {
    let row = snapshot_scrollback_row(grid, row_idx)
    source_rows.push({
      row: row.row,
      cells: row.cells,
      link_ids: row.link_ids,
      node: self.active_node,
      y: row_idx.to_uint16(),
    })
  }

  let cursor = PageListReflowCursor::new(cols)
  for row in source_rows {
    cursor.reflow_row(self, row)
  }
  let reflowed = cursor.finish(self)
  while cursor.total_rows < self.rows.to_int() {
    reflowed.push(
      make_pinned_row(
        @page.PageRowState::new(),
        [],
        None,
        cols,
        false,
        false,
        false,
      ),
    )
    cursor.total_rows += 1
  }
  let active_rows = self.rows.to_int()
  let bottom_start = max_int(0, reflowed.length() - active_rows)
  let active_start = match preserved_cursor {
    Some(preserved) =>
      match self.tracked_pin_index(preserved.tracked_pin) {
        Some(pin_index) => {
          let pin = self.tracked_pins[pin_index]
          let mut pin_row = -1
          for row_idx in 0..<reflowed.length() {
            if physical_equal(reflowed[row_idx].node, pin.node) &&
              reflowed[row_idx].y == pin.y {
              pin_row = row_idx
            }
          }
          if pin_row < 0 {
            bottom_start
          } else {
            let mut wrapped_after = 0
            let mut row_idx = bottom_start
            while row_idx <= pin_row {
              if reflowed[row_idx].row.wrap_continuation() {
                wrapped_after += 1
              }
              row_idx += 1
            }
            let added_wraps = max_int(0, wrapped_after - preserved.wrapped_rows)
            let remaining = max_int(0, preserved.remaining_rows - added_wraps)
            let desired = pin_row + remaining + 1 - active_rows
            if desired > bottom_start {
              let mut rows_to_append = desired - bottom_start
              while rows_to_append > 0 {
                reflowed.push(
                  make_pinned_row(
                    @page.PageRowState::new(),
                    [],
                    None,
                    cols,
                    false,
                    false,
                    false,
                  ),
                )
                rows_to_append -= 1
              }
              desired
            } else {
              scrollback_clamp_int(desired, 0, bottom_start)
            }
          }
        }
        None => bottom_start
      }
    None => bottom_start
  }
  let active_end = min_int(reflowed.length(), active_start + active_rows)

  let history_rows : Array[PageListRow] = []
  for index in 0..<active_start {
    history_rows.push(reflowed[index])
  }
  for index in active_end..<reflowed.length() {
    self.mark_pins_for_row_garbage(reflowed[index])
  }
  self.history = @deque.Deque::from_array(history_rows)
  // Reflow rebuilds the grid with a fresh pool, so evicted rows aren't recycled.
  self.trim_history() |> ignore

  let grid_rows : Array[PageListRow] = []
  for index in active_start..<active_end {
    grid_rows.push(reflowed[index])
  }

  let resized_grid = screen_grid_from_rows(
    self.rows,
    cols,
    grid_rows,
    self.style_table,
    self.hyperlink_table,
    self.grapheme_table,
  )
  let active_node = PageListNode::new({
    rows: resized_grid.rows,
    cols: resized_grid.cols,
    descs: resized_grid.descs,
    cells: resized_grid.cells,
    link_ids: resized_grid.link_ids,
  })
  self.active_node = active_node
  self.grid = resized_grid
  self.rows = resized_grid.rows
  self.cols = resized_grid.cols
  for row_idx in 0..<grid_rows.length() {
    self.move_pins_for_row(
      grid_rows[row_idx].node,
      grid_rows[row_idx].y,
      active_node,
      row_idx.to_uint16(),
    )
  }

  {
    grid: resized_grid,
    cursor: self.page_point_from_pin_rows(grid_rows, cols, cursor_pin),
    saved_cursor: self.page_point_from_pin_rows(grid_rows, cols, saved_pin),
  }
}

///|
fn PageListReflowCursor::new(cols : @size.CellCountInt) -> PageListReflowCursor {
  {
    cols,
    rows: [],
    node: PageListNode::new(PageListPage::new(1, cols)),
    x: 0,
    pending_wrap: false,
    new_rows: 0,
    total_rows: 1,
  }
}

///|
fn PageListReflowCursor::row(self : PageListReflowCursor) -> PageListRow {
  {
    row: self.node.page.descs[0],
    cells: self.node.page.cells[0],
    link_ids: self.node.page.link_ids[0],
    node: self.node,
    y: 0,
  }
}

///|
fn PageListReflowCursor::finish(
  self : PageListReflowCursor,
  list : PageList,
) -> Array[PageListRow] {
  let row = self.row()
  if !pinned_row_is_blank(row) || list.pinned_row_is_tracked(row) {
    row.recompute_cell_flags()
    self.rows.push(row)
  }
  self.total_rows = self.rows.length()
  self.rows
}

///|
fn PageListReflowCursor::reflow_row(
  self : PageListReflowCursor,
  list : PageList,
  source : PageListRow,
) -> Unit {
  let mut cols_len = source.cells.length()
  if !source.row.wrap() {
    // Keep trailing cells that carry a background color: they are `is_empty()`
    // (no glyph) now that bg lives in the style, but `has_styling()` is true.
    while cols_len > 0 &&
          source.cells[cols_len - 1].is_empty() &&
          !source.cells[cols_len - 1].has_styling() {
      cols_len -= 1
    }
    if cols_len == 0 && source.row.semantic_prompt() != None {
      cols_len = 1
    }
  }

  let pin_clamp_x = if self.new_rows > 0 { 0 } else { self.x }
  for index in 0..<list.tracked_pins.length() {
    let pin = list.tracked_pins[index]
    if !pin.garbage &&
      physical_equal(pin.node, source.node) &&
      pin.y == source.y {
      if pin.x >= cols_len {
        list.tracked_pins[index].x = min_int(
          pin.x,
          self.cols.to_int() - 1 - pin_clamp_x,
        )
      }
      cols_len = max_int(cols_len, list.tracked_pins[index].x + 1)
    }
  }

  if cols_len == 0 {
    if !source.row.wrap_continuation() {
      self.new_rows += 1
    }
    return
  }

  while self.new_rows > 0 {
    self.cursor_scroll_or_new_page()
    self.new_rows -= 1
  }

  self.copy_row_metadata(source.row)
  let mut x = 0
  while x < cols_len {
    if self.pending_wrap {
      self.node.page.descs[0] = self.node.page.descs[0].with_wrap(true)
      self.cursor_scroll_or_new_page()
      self.copy_row_metadata(source.row)
      let desc = self.node.page.descs[0].with_wrap_continuation(true)
      self.node.page.descs[0] = if desc.semantic_prompt() == Prompt {
        desc.with_semantic_prompt(PromptContinuation)
      } else {
        desc
      }
    }

    let target_node = self.node
    let target_x = self.x
    match self.write_cell(source.cells[x], link_at(source.link_ids, x)) {
      Success => {
        list.move_pins_for_cell(
          source.node,
          source.y,
          x,
          target_node,
          0,
          target_x,
        )
        x += 1
      }
      SkipNext => {
        list.move_pins_for_cell(
          source.node,
          source.y,
          x,
          target_node,
          0,
          target_x,
        )
        if x + 1 < cols_len {
          list.move_pins_for_cell(
            source.node,
            source.y,
            x + 1,
            self.node,
            0,
            self.x,
          )
        }
        x += 2
      }
      Repeat => ()
    }
  }

  if !source.row.wrap() {
    self.new_rows += 1
  }
}

///|
fn PageListReflowCursor::write_cell(
  self : PageListReflowCursor,
  cell : @page.PageCellState,
  link_id : @hyperlink.HyperlinkId,
) -> PageListReflowWriteResult {
  match cell.wide() {
    Narrow => {
      self.node.page.cells[0][self.x] = cell
      self.write_link(link_id)
      self.cursor_forward()
      Success
    }
    Wide =>
      if self.cols.to_int() > 1 {
        if self.x == self.cols.to_int() - 1 {
          // The wide char doesn't fit; place a spacer head (no link) and re-emit
          // the real cell — with its link — on the next row (Repeat keeps `x`).
          self.node.page.cells[0][self.x] = reflow_spacer_head_cell()
          self.cursor_forward()
          Repeat
        } else {
          self.node.page.cells[0][self.x] = cell
          self.write_link(link_id)
          self.cursor_forward()
          Success
        }
      } else {
        self.node.page.cells[0][self.x] = @page.PageCellState::new()
        self.cursor_forward()
        SkipNext
      }
    SpacerTail =>
      if self.cols.to_int() > 1 {
        self.node.page.cells[0][self.x] = cell
        self.write_link(link_id)
        self.cursor_forward()
        Success
      } else {
        Success
      }
    SpacerHead => Success
  }
}

///|
/// Store the source cell's hyperlink id at the current column of the row being
/// reflowed, allocating the destination row's link array on first use. A no-op
/// for the common link-free cell — the spacer/blank placeholders never call it.
fn PageListReflowCursor::write_link(
  self : PageListReflowCursor,
  link_id : @hyperlink.HyperlinkId,
) -> Unit {
  if link_id.is_none() {
    return
  }
  let links = match self.node.page.link_ids[0] {
    Some(links) => links
    None => {
      let links = FixedArray::make(
        self.cols.to_int(),
        @hyperlink.no_hyperlink_id,
      )
      self.node.page.link_ids[0] = Some(links)
      links
    }
  }
  links[self.x] = link_id
}

///|
fn PageListReflowCursor::cursor_forward(self : PageListReflowCursor) -> Unit {
  if self.x == self.cols.to_int() - 1 {
    self.pending_wrap = true
  } else {
    self.x += 1
  }
}

///|
fn PageListReflowCursor::cursor_scroll_or_new_page(
  self : PageListReflowCursor,
) -> Unit {
  let row = self.row()
  row.recompute_cell_flags()
  self.rows.push(row)
  self.node = PageListNode::new(PageListPage::new(1, self.cols))
  self.x = 0
  self.pending_wrap = false
  self.total_rows = self.rows.length() + 1
}

///|
fn PageListReflowCursor::copy_row_metadata(
  self : PageListReflowCursor,
  row : @page.PageRowState,
) -> Unit {
  // Known upstream bug: PageList.ReflowCursor.copyRowMetadata overwrites
  // semantic_prompt unconditionally. This keeps strict alignment, including
  // prompt-start loss when column-grow reflow merges Prompt and
  // PromptContinuation source rows into one destination row.
  self.node.page.descs[0] = self.node.page.descs[0].with_semantic_prompt(
    row.semantic_prompt(),
  )
}

///|
pub fn ScreenSavedCursorState::resize(
  self : ScreenSavedCursorState,
  point : PageListPoint?,
  cols : @size.CellCountInt,
) -> Unit {
  match self.saved {
    Some(saved) =>
      self.saved = Some({
        x: match point {
          Some(value) => value.x
          None => 0
        },
        y: match point {
          Some(value) => value.y
          None => 0
        },
        style: saved.style(),
        cursor_protected: saved.cursor_protected(),
        pending_wrap: match point {
          Some(value) => saved.pending_wrap() && value.x == cols - 1
          None => false
        },
        origin: saved.origin(),
        charset: saved.charset(),
      })
    None => ()
  }
}

///|
fn PageList::page_point_from_pin_rows(
  self : PageList,
  rows : Array[PageListRow],
  cols : @size.CellCountInt,
  pin : PageListPin?,
) -> PageListPoint? {
  match pin {
    Some(pin) =>
      match self.tracked_pin_index(pin) {
        Some(pin_index) => {
          let pin = self.tracked_pins[pin_index]
          if pin.garbage {
            return None
          }
          let x = scrollback_clamp_int(pin.x, 0, cols.to_int() - 1)
          if physical_equal(pin.node, self.active_node) {
            let y = pin.y.to_int()
            if y >= 0 && y < rows.length() {
              return Some({ x: x.to_uint16(), y: pin.y, })
            }
          }
          for row_idx in 0..<rows.length() {
            if physical_equal(rows[row_idx].node, pin.node) &&
              rows[row_idx].y == pin.y {
              return Some({ x: x.to_uint16(), y: row_idx.to_uint16(), })
            }
          }
          None
        }
        None => None
      }
    None => None
  }
}
