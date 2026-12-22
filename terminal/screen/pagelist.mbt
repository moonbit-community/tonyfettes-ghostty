///|
priv struct PageListRow {
  mut row : PageRowState
  mut cells : FixedArray[PageCellState]
  // The row's hyperlink ids keyed by column, or `None` when the row has no links
  // (the common case). Mirrors `ScreenGridState.link_ids`'s per-row entry; travels
  // with `cells` when the row moves between the active grid and history.
  mut link_ids : FixedArray[HyperlinkId]?
  // Generational row identity for tracked pins (never equal to `active_row_id`
  // on history rows; matches `active_row_id` on temporary active snapshots).
  mut id : UInt64
  y : CellCountInt
}

///|
priv enum PageListRowSource {
  History(Int32)
  Screen(Int32)
}

///|
#derive(Eq, Debug)
struct PageListPoint {
  x : CellCountInt
  y : CellCountInt
}

///|
pub fn PageListPoint::x(self : PageListPoint) -> CellCountInt {
  self.x
}

///|
pub fn PageListPoint::y(self : PageListPoint) -> CellCountInt {
  self.y
}

///|
struct PageListResizeResult {
  grid : ScreenGridState
  cursor : PageListPoint?
  saved_cursor : PageListPoint?
}

///|
pub fn PageListResizeResult::grid(
  self : PageListResizeResult,
) -> ScreenGridState {
  self.grid
}

///|
pub fn PageListResizeResult::cursor(
  self : PageListResizeResult,
) -> PageListPoint? {
  self.cursor
}

///|
pub fn PageListResizeResult::saved_cursor(
  self : PageListResizeResult,
) -> PageListPoint? {
  self.saved_cursor
}

///|
struct PageListPin {
  mut row_id : UInt64
  mut y : CellCountInt
  mut x : Int32
  mut garbage : Bool
}

///|
priv enum PageListViewport {
  Active
  Top
  Pin
}

///|
struct PageList {
  max_rows : Int32
  mut rows : CellCountInt
  mut cols : CellCountInt
  // Identity tag for the current active screen's rows in `tracked_pins`.
  // Replaced with a fresh id on resize so moving pins to the new active grid
  // never collides with pins still referring to the old active grid.
  mut active_row_id : UInt64
  mut next_row_id : UInt64
  // The active page's persistent logical view. It owns the parallel row arrays,
  // the private circular row origin, and the recycled-cell pool; returning this
  // same object from `active_grid` preserves them across callers.
  mut grid : ScreenGridState
  mut history : @deque.Deque[PageListRow]
  mut viewport : PageListViewport
  mut tracked_pins : Array[PageListPin]
  mut viewport_pin : PageListPin?
  mut viewport_pin_row_offset : Int32?
  // The single style intern table for this screen, shared by reference into every
  // grid view (`active_grid`, resize results) and used to resolve scrollback-row
  // styles. Owned here because the `PageList` owns both the active page and the
  // history; one table keeps a cell's `StyleId` valid as its row scrolls between
  // them. Primary and alternate screens have distinct `PageList`s and thus
  // distinct tables, which is fine — cells never migrate between them.
  // `mut` only so `full_reset` can swap in fresh empty tables once the screen is
  // wholly cleared (see there); steady-state printing never reassigns them.
  mut style_table : StyleTable
  // The hyperlink intern table, owned and shared exactly like `style_table`.
  mut hyperlink_table : HyperlinkTable
  // The grapheme intern table, owned and shared exactly like `style_table`.
  mut grapheme_table : GraphemeTable
}

///|
#inline
fn PageList::alloc_row_id(self : PageList) -> UInt64 {
  let id = self.next_row_id
  self.next_row_id = id + 1UL
  id
}

///|
pub fn PageList::new(
  rows : CellCountInt,
  cols : CellCountInt,
  max_rows : Int32,
) -> PageList {
  let style_table = StyleTable::new()
  let hyperlink_table = HyperlinkTable::new()
  let grapheme_table = GraphemeTable::new()
  let grid = ScreenGridState::new_with_table(
    rows, cols, style_table, hyperlink_table, grapheme_table,
  )
  {
    max_rows,
    rows: grid.rows,
    cols: grid.cols,
    active_row_id: 1UL,
    next_row_id: 2UL,
    grid,
    history: @deque.Deque::from_array(([] : Array[PageListRow])),
    viewport: Active,
    tracked_pins: [],
    viewport_pin: None,
    viewport_pin_row_offset: None,
    style_table,
    hyperlink_table,
    grapheme_table,
  }
}

///|
pub fn PageList::active_grid(self : PageList) -> ScreenGridState {
  // Return the same object, not a fresh base-zero view over the physical
  // arrays. Its private origin and recycled-cell pool are part of active-page
  // ownership and must survive reacquisition.
  self.grid
}

///|
pub fn PageList::scrollback_rows(self : PageList) -> UInt32 {
  self.history.length().reinterpret_as_uint()
}

///|
pub fn PageList::total_rows(
  self : PageList,
  visible_rows : CellCountInt,
) -> UInt32 {
  visible_rows.to_uint() + self.scrollback_rows()
}

///|
pub fn PageList::scrollbar(
  self : PageList,
  visible_rows : CellCountInt,
) -> TerminalScrollbar {
  if self.max_rows <= 0 {
    let rows = visible_rows.to_uint()
    return TerminalScrollbar::new(total=rows, offset=0U, length=rows)
  }

  TerminalScrollbar::new(
    total=self.total_rows(visible_rows),
    offset=self.viewport_row_offset().reinterpret_as_uint(),
    length=visible_rows.to_uint(),
  )
}

///|
pub fn PageList::row(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
) -> PageRowState? {
  match self.visible_row_source(grid.rows.to_int(), row.to_int()) {
    Some(History(index)) => Some(self.history[index].row)
    Some(Screen(index)) => Some(grid.row_state(index))
    None => None
  }
}

///|
pub fn PageList::cell(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> PageCellState? {
  let col_idx = col.to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return None
  }

  match self.visible_row_source(grid.rows.to_int(), row.to_int()) {
    Some(History(index)) => Some(self.history[index].cells[col_idx])
    Some(Screen(index)) => Some(grid.row_cells(index)[col_idx])
    None => None
  }
}

///|
pub fn PageList::screen_row(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
) -> PageRowState? {
  match self.screen_row_source(grid, row.to_int()) {
    Some(History(index)) => Some(self.history[index].row)
    Some(Screen(index)) => Some(grid.row_state(index))
    None => None
  }
}

///|
pub fn PageList::screen_cell(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> PageCellState? {
  let col_idx = col.to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return None
  }

  match self.screen_row_source(grid, row.to_int()) {
    Some(History(index)) => Some(self.history[index].cells[col_idx])
    Some(Screen(index)) => Some(grid.row_cells(index)[col_idx])
    None => None
  }
}

///|
/// Resolve the hyperlink id at a visible `(row, col)` from whichever source — the
/// active grid or a history row — backs it. The id lives in that source's
/// `link_ids` side array, not in the cell.
///
/// Gated on the cell's `has_hyperlink()` presence bit: the side array deliberately
/// keeps dead entries under cells whose presence bit was cleared (a link-free
/// overwrite, clear, or region copy never scrubs the old id), so resolving without
/// the gate would report a stale OSC 8 link for an unlinked cell. The bit is the
/// source of truth; the array is read only when it is set.
fn PageList::link_id_at_source(
  self : PageList,
  grid : ScreenGridState,
  source : PageListRowSource,
  col_idx : Int32,
) -> HyperlinkId {
  match source {
    History(index) => {
      let row = self.history[index]
      if !row.cells[col_idx].has_hyperlink() {
        return no_hyperlink_id
      }
      match row.link_ids {
        Some(links) => links[col_idx]
        None => no_hyperlink_id
      }
    }
    Screen(index) =>
      if grid.row_cells(index)[col_idx].has_hyperlink() {
        grid.link_id_at(index, col_idx)
      } else {
        no_hyperlink_id
      }
  }
}

///|
pub fn PageList::cell_hyperlink(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> CellHyperlink? {
  let col_idx = col.to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return None
  }
  match self.visible_row_source(grid.rows.to_int(), row.to_int()) {
    Some(source) =>
      self.hyperlink_table.get(self.link_id_at_source(grid, source, col_idx))
    None => None
  }
}

///|
/// The raw (gated) `HyperlinkId` at a visible `(row, col)` — the cheap u16 key the
/// render-snapshot diff compares to notice a hyperlink-only change (the packed
/// cell carries only a presence bit, so two cells under different URIs are equal).
/// Uses the same visible source as `cell` so it lines up with the render cell
/// snapshot. Returns `no_hyperlink_id` for an unlinked cell.
pub fn PageList::cell_hyperlink_id(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> HyperlinkId {
  let col_idx = col.to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return no_hyperlink_id
  }
  match self.visible_row_source(grid.rows.to_int(), row.to_int()) {
    Some(source) => self.link_id_at_source(grid, source, col_idx)
    None => no_hyperlink_id
  }
}

///|
pub fn PageList::screen_cell_hyperlink(
  self : PageList,
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> CellHyperlink? {
  let col_idx = col.to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return None
  }
  match self.screen_row_source(grid, row.to_int()) {
    Some(source) =>
      self.hyperlink_table.get(self.link_id_at_source(grid, source, col_idx))
    None => None
  }
}

///|
pub fn PageList::scroll_top(self : PageList) -> Unit {
  if self.max_rows <= 0 {
    self.viewport = Active
  } else {
    self.viewport = Top
  }
  self.clear_viewport_pin()
}

///|
pub fn PageList::scroll_bottom(self : PageList) -> Unit {
  self.viewport = Active
  self.clear_viewport_pin()
}

///|
pub fn PageList::scroll_delta(self : PageList, delta : Int32) -> Unit {
  if self.max_rows <= 0 {
    self.viewport = Active
    self.clear_viewport_pin()
    return
  }
  self.set_viewport_row_offset(self.viewport_row_offset() + delta)
}

///|
pub fn PageList::capture_top_scroll_region_up(
  self : PageList,
  grid : ScreenGridState,
  bottom_req : Int32,
  count_req : Int32,
) -> Unit {
  let row_count = grid.rows.to_int()
  let bottom = scrollback_clamp_int(bottom_req, 0, row_count - 1)
  let count = scrollback_clamp_int(count_req, 0, bottom + 1)
  if count == 0 {
    return
  }

  // Steady-state single-line scroll with no tracked pins (the overwhelming
  // common case for program output): avoid pin scans and, once scrollback is
  // full, recycle the evicted row wrapper and its cell buffer in place so the
  // capture performs zero heap allocations.
  if count == 1 && self.max_rows > 0 && self.tracked_pins.is_empty() {
    let physical = grid.physical_row(0)
    let desc = grid.descs[physical]
    let cells = grid.cells[physical]
    let link_ids = grid.link_ids[physical]
    let id = self.alloc_row_id()
    if self.history.length() >= self.max_rows {
      if self.history.pop_front() is Some(evicted) {
        grid.recycle_row_cells(evicted.cells)
        evicted.row = desc
        evicted.cells = cells
        evicted.link_ids = link_ids
        evicted.id = id
        self.history.push_back(evicted)
        if !(self.viewport is Active) {
          self.fixup_viewport(1)
        }
        return
      }
    }
    self.history.push_back({ row: desc, cells, link_ids, id, y: 0, })
    return
  }

  if self.max_rows > 0 {
    let has_pins = !self.tracked_pins.is_empty()
    let mut row_idx = 0
    while row_idx < count {
      let row = self.harvest_scrollback_row(grid, row_idx)
      if has_pins {
        self.move_pins_for_row(
          self.active_row_id,
          row_idx.to_uint16(),
          row.id,
          row.y,
        )
      }
      self.history.push_back(row)
      row_idx += 1
    }

    // Recycle the cells of rows evicted here as the blank rows the grid shift
    // (which runs immediately after this capture) scrolls in at the bottom.
    self.trim_history_into(Some(grid))
  } else {
    self.viewport = Active
    self.clear_viewport_pin()
  }

  if !self.tracked_pins.is_empty() {
    self.shift_active_pins_top_region_up(bottom, count)
  }
}

///|
pub fn PageList::capture_full_screen_scroll_down(
  self : PageList,
  grid : ScreenGridState,
  count_req : Int32,
) -> Unit {
  let count = scrollback_clamp_int(count_req, 0, grid.rows.to_int())
  if count == 0 {
    return
  }

  if !self.tracked_pins.is_empty() {
    self.shift_active_pins_down(count)
  }
}

///|
pub fn PageList::full_reset(self : PageList, _rows : CellCountInt) -> Unit {
  self.history.clear()
  self.viewport = Active
  self.clear_viewport_pin()
  for index in 0..<self.tracked_pins.length() {
    self.mark_pin_garbage(index)
  }
  // The history is now empty and the caller (`clear_active_screen`) has already
  // blanked the active grid, so no cell — in this list or its grid views — still
  // references an interned id. Reclaim the grow-only intern tables by minting
  // fresh empty ones; otherwise repeated full clears (e.g. DECSET 1049 alt-screen
  // churn that prints many distinct styles/links/grapheme runs) keep consuming
  // 16-bit ids for content that no longer exists and eventually exhaust them,
  // degrading later cells to default/no-link/dropped-marks on an empty screen.
  // We mint *new* tables rather than clearing in place on purpose: the swap flips
  // their identity, which `RenderState` keys on (`physical_equal`) to force a
  // repaint after the reset — an in-place clear that reused the same low ids for
  // new content would otherwise read as unchanged.
  self.style_table = StyleTable::new()
  self.hyperlink_table = HyperlinkTable::new()
  self.grapheme_table = GraphemeTable::new()
  // The caller blanked and normalized the old grid before entering this method.
  // Install one persistent replacement over those same active-page arrays so
  // future `active_grid()` calls observe the fresh table identities.
  self.grid = ScreenGridState::from_shared_storage(
    self.grid.rows,
    self.cols,
    self.grid.descs,
    self.grid.cells,
    self.grid.link_ids,
    self.style_table,
    self.hyperlink_table,
    self.grapheme_table,
  )
}

///|
pub fn PageList::clear_history(self : PageList) -> Unit {
  if !self.tracked_pins.is_empty() {
    for row in self.history {
      self.mark_pins_for_row_garbage(row)
    }
  }
  self.history.clear()
  self.viewport = Active
  self.clear_viewport_pin()
}

///|
fn PageList::trim_history(self : PageList) -> Unit {
  self.trim_history_into(None)
}

///|
/// Evict excess rows from the front of history, recycling their cell arrays
/// directly into `recycle_grid` when provided (avoiding an intermediate array
/// allocation on every full-scrollback linefeed).
fn PageList::trim_history_into(
  self : PageList,
  recycle_grid : ScreenGridState?,
) -> Unit {
  if self.max_rows <= 0 {
    if !self.tracked_pins.is_empty() {
      for row in self.history {
        self.mark_pins_for_row_garbage(row)
      }
    }
    self.history.clear()
    self.viewport = Active
    self.clear_viewport_pin()
    return
  }

  let excess = self.history.length() - self.max_rows
  if excess <= 0 {
    return
  }

  // Materialize a Pin viewport's offset before the front rows are dropped, so
  // fixup_viewport can shift it by `excess` (indices move down by that much).
  if self.viewport is Pin {
    let _ = self.viewport_row_offset()
  }
  let has_pins = !self.tracked_pins.is_empty()
  // Evict the oldest rows from the front of the ring buffer: O(excess) (== 1
  // per line feed once full), not an O(history) array rebuild.
  for _ in 0..<excess {
    match self.history.pop_front() {
      Some(row) => {
        if has_pins {
          self.mark_pins_for_row_garbage(row)
        }
        if recycle_grid is Some(grid) {
          grid.recycle_row_cells(row.cells)
        }
      }
      None => break
    }
  }
  self.fixup_viewport(excess)
}

///|
#derive(Eq, Debug)
pub(all) enum TerminalScreen {
  Primary
  Alternate
}

///|
struct Pin {
  screen : TerminalScreen
  pin : PageListPin
}

///|
pub fn Pin::new(screen~ : TerminalScreen, pin~ : PageListPin) -> Pin {
  { screen, pin, }
}

///|
pub fn Pin::screen(self : Pin) -> TerminalScreen {
  self.screen
}

///|
pub fn Pin::pin(self : Pin) -> PageListPin {
  self.pin
}
