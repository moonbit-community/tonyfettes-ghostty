///|
fn snapshot_scrollback_row(
  grid : @grid.ScreenGridState,
  row_idx : Int32,
) -> PageListRow {
  // Gather the row's cells by reference; make_pinned_row performs the single
  // deep copy into the history row (previously this pre-copied them too, so
  // every captured row was deep-copied twice).
  let width = grid.cols.to_int()
  let cells : FixedArray[@page.PageCellState] = FixedArray::make(
    width,
    @page.PageCellState::new(),
  )
  let source_cells = grid.row_cells(row_idx)
  for col_idx in 0..<width {
    cells[col_idx] = source_cells[col_idx]
  }
  let desc = grid.row_state(row_idx)
  make_pinned_row(
    desc,
    cells,
    grid.row_link_ids(row_idx),
    grid.cols,
    desc.wrap(),
    desc.wrap_continuation(),
    false,
  )
}

///|
/// Move a soon-to-be-scrolled-off grid row into a history row, taking its cells
/// by reference instead of deep-copying them (unlike `snapshot_scrollback_row`).
///
/// Safe only because every caller (`capture_top_scroll_region_up`) is
/// immediately followed by the grid shift that rotates the harvested physical
/// slots to the logical bottom and replaces them with blank row buffers. Capture
/// is guarded to top_margin==0 full-width and harvests exactly the `count` top
/// rows that the shift then vacates, so once that shift completes nothing in the
/// active grid aliases these cells. Render snapshots deep-copy and pins track by
/// node identity, so neither aliases them either.
fn harvest_scrollback_row(
  grid : @grid.ScreenGridState,
  row_idx : Int32,
) -> PageListRow {
  let desc = grid.row_state(row_idx)
  make_pinned_row_owned(
    desc,
    grid.row_cells(row_idx),
    grid.row_link_ids(row_idx),
    grid.cols,
    desc.wrap(),
    desc.wrap_continuation(),
  )
}

///|
fn PageList::trim_trailing_blank_rows(
  self : PageList,
  rows : Array[PageListRow],
  max : Int32,
) -> Int32 {
  let mut trimmed = 0
  let mut index = rows.length()
  while index > 0 && trimmed < max {
    let row = rows[index - 1]
    // Match upstream PageList.zig::trimTrailingBlankRows: blank-row trimming
    // is text-based, so background/style-only bottom rows are disposable.
    if pinned_row_has_text_any(row) || self.pinned_row_is_tracked(row) {
      return trimmed
    }
    trimmed += 1
    index -= 1
  }
  trimmed
}

///|
fn PageList::pinned_row_is_tracked(self : PageList, row : PageListRow) -> Bool {
  for pin in self.tracked_pins {
    if !pin.garbage && physical_equal(pin.node, row.node) && pin.y == row.y {
      return true
    }
  }
  false
}

///|
fn pinned_row_is_blank(row : PageListRow) -> Bool {
  if row.row.wrap() ||
    row.row.wrap_continuation() ||
    row.row.semantic_prompt() != None ||
    row.row.kitty_virtual_placeholder() {
    return false
  }
  for index in 0..<row.cells.length() {
    if reflow_cell_has_content(row.cells[index]) {
      return false
    }
  }
  true
}

///|
fn pinned_row_has_text_any(row : PageListRow) -> Bool {
  for cell in row.cells {
    if cell.has_text() {
      return true
    }
  }
  false
}

///|
fn copy_pinned_row(
  source : PageListRow,
  cols : @size.CellCountInt,
) -> PageListRow {
  let copied = make_pinned_row(
    source.row,
    source.cells,
    source.link_ids,
    cols,
    source.row.wrap(),
    source.row.wrap_continuation(),
    false,
  )
  {
    row: copied.row,
    cells: copied.cells,
    link_ids: copied.link_ids,
    node: source.node,
    y: source.y,
  }
}

///|
fn make_pinned_row(
  row_template : @page.PageRowState,
  source_cells : FixedArray[@page.PageCellState],
  source_link_ids : FixedArray[@hyperlink.HyperlinkId]?,
  cols : @size.CellCountInt,
  wrap : Bool,
  wrap_continuation : Bool,
  update_prompt_continuation : Bool,
) -> PageListRow {
  let width = cols.to_int()
  let cells : FixedArray[@page.PageCellState] = FixedArray::make(
    width,
    @page.PageCellState::new(),
  )
  let copy_len = min_int(width, source_cells.length())
  for col in 0..<copy_len {
    cells[col] = source_cells[col]
  }
  // Carry the source row's hyperlink ids into a fresh width-sized array, keeping
  // them column-aligned with the (possibly truncated) cells. A link-free source
  // stays `None` — no allocation for the common row.
  let link_ids = make_pinned_link_ids(source_link_ids, width, copy_len)
  let mut row = row_template
    .with_wrap(wrap)
    .with_wrap_continuation(wrap_continuation)
  if update_prompt_continuation &&
    wrap_continuation &&
    row.semantic_prompt() == Prompt {
    row = row.with_semantic_prompt(PromptContinuation)
  }
  row = apply_cell_flags_to_row(row, cells)
  let node = PageListNode::new({
    rows: 1,
    cols,
    descs: [row],
    cells: [cells],
    link_ids: [link_ids],
  })
  { row, cells, link_ids, node, y: 0, }
}

///|
/// Copy a source row's hyperlink ids into a fresh `width`-wide array (aligned by
/// column, truncated/zero-padded to `width`), or `None` when the source has no
/// link array — the common link-free row, which then needs no allocation.
fn make_pinned_link_ids(
  source_link_ids : FixedArray[@hyperlink.HyperlinkId]?,
  width : Int32,
  copy_len : Int32,
) -> FixedArray[@hyperlink.HyperlinkId]? {
  match source_link_ids {
    None => None
    Some(source) => {
      let links = FixedArray::make(width, @hyperlink.no_hyperlink_id)
      let len = min_int(copy_len, source.length())
      for col in 0..<len {
        links[col] = source[col]
      }
      Some(links)
    }
  }
}

///|
/// Like `make_pinned_row`, but takes ownership of `cells` by reference instead
/// of deep-copying each cell. `cells` must already be exactly `cols` wide. Used
/// only by the scroll-off capture hot path, where the source row is about to be
/// overwritten by the grid shift — see `harvest_scrollback_row`. Eliminates the
/// per-cell copy (and its style/array allocation) that dominated scroll cost.
fn make_pinned_row_owned(
  row_template : @page.PageRowState,
  cells : FixedArray[@page.PageCellState],
  link_ids : FixedArray[@hyperlink.HyperlinkId]?,
  cols : @size.CellCountInt,
  wrap : Bool,
  wrap_continuation : Bool,
) -> PageListRow {
  // No `apply_cell_flags_to_row` rescan here: this owned/harvest path receives
  // the *same* live grid row's descriptor and its exact cells (via
  // `harvest_scrollback_row`), and the grid maintains `grapheme`/`styled`/
  // `hyperlink` incrementally on every write/erase, so the template descriptor
  // already carries the correct flags. (`make_pinned_row` keeps the rescan: its
  // cells are rebuilt/reflowed and need not match the template.) Verified by
  // asserting live == rescanned across the suite and the styled/grapheme scroll
  // benchmarks before removing.
  let row = row_template
    .with_wrap(wrap)
    .with_wrap_continuation(wrap_continuation)
  // The link array is taken by reference alongside the cells (it was harvested
  // from the same live grid row).
  let node = PageListNode::new({
    rows: 1,
    cols,
    descs: [row],
    cells: [cells],
    link_ids: [link_ids],
  })
  { row, cells, link_ids, node, y: 0, }
}

///|
fn reflow_spacer_head_cell() -> @page.PageCellState {
  @page.PageCellState::new(wide=SpacerHead)
}

///|
/// Read the hyperlink id at `col` from an optional per-row link array, returning
/// `@hyperlink.no_hyperlink_id` when the row has none or the column is out of range.
fn link_at(
  link_ids : FixedArray[@hyperlink.HyperlinkId]?,
  col : Int32,
) -> @hyperlink.HyperlinkId {
  match link_ids {
    Some(links) =>
      if col >= 0 && col < links.length() {
        links[col]
      } else {
        @hyperlink.no_hyperlink_id
      }
    None => @hyperlink.no_hyperlink_id
  }
}

///|
fn apply_cell_flags_to_row(
  row : @page.PageRowState,
  cells : FixedArray[@page.PageCellState],
) -> @page.PageRowState {
  let mut grapheme = false
  let mut styled = false
  let mut hyperlink = false
  for index in 0..<cells.length() {
    let cell = cells[index]
    if cell.has_grapheme() {
      grapheme = true
    }
    if cell.has_styling() {
      styled = true
    }
    if cell.has_hyperlink() {
      hyperlink = true
    }
  }
  row.with_grapheme(grapheme).with_styled(styled).with_hyperlink(hyperlink)
}

///|
/// Recompute the cell-derived flags of a pinned row and write the new descriptor
/// back to both `row` and the row's backing page line. `@page.PageRowState` is a value
/// type, so the two no longer share storage — keeping them in sync preserves the
/// aliased behaviour the previous mutable descriptor had.
fn PageListRow::recompute_cell_flags(self : PageListRow) -> Unit {
  let desc = apply_cell_flags_to_row(self.row, self.cells)
  self.row = desc
  self.node.page.descs[0] = desc
}

///|
fn reflow_cell_has_content(cell : @page.PageCellState) -> Bool {
  !cell.is_empty() ||
  cell.has_styling() ||
  cell.is_protected() ||
  cell.has_hyperlink() ||
  cell.semantic_content() != Output
}

///|
fn screen_grid_from_rows(
  rows : @size.CellCountInt,
  cols : @size.CellCountInt,
  pinned_rows : Array[PageListRow],
  style_table : @style.StyleTable,
  hyperlink_table : @hyperlink.HyperlinkTable,
  grapheme_table : @page.GraphemeTable,
) -> @grid.ScreenGridState {
  // Share the screen's tables: the pinned rows carry ids minted from them, so the
  // rebuilt grid must resolve against the same tables.
  let grid = @grid.ScreenGridState::new_with_table(
    rows, cols, style_table, hyperlink_table, grapheme_table,
  )
  let row_count = min_int(rows.to_int(), pinned_rows.length())
  for row_idx in 0..<row_count {
    let cells = grid.row_cells(row_idx)
    for col_idx in 0..<cols.to_int() {
      cells[col_idx] = pinned_rows[row_idx].cells[col_idx]
    }
    // Carry the row's hyperlink ids by reference; the pinned row owns a fresh
    // width-matched array (or `None`), so the grid can take it directly.
    grid.replace_row(
      row_idx,
      pinned_rows[row_idx].row,
      cells,
      pinned_rows[row_idx].link_ids,
    )
  }
  grid
}

///|
fn scrollback_clamp_int(value : Int32, min_ : Int32, max_ : Int32) -> Int32 {
  if value < min_ {
    min_
  } else if value > max_ {
    max_
  } else {
    value
  }
}

///|
fn min_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_int(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}
