///|
priv struct PageListPage {
  rows : @size.CellCountInt
  cols : @size.CellCountInt
  // Parallel per-row arrays, mirroring `ScreenGridState`: `descs[i]`/`cells[i]`
  // are row `i`'s descriptor and cell buffer. The active page shares these
  // arrays with the grid by reference (see `active_grid`).
  descs : FixedArray[@page.PageRowState]
  cells : FixedArray[FixedArray[@page.PageCellState]]
  // Per-row hyperlink ids, parallel to `cells` (see `ScreenGridState.link_ids`).
  // Shared with the active grid by reference, exactly like `cells`.
  link_ids : FixedArray[FixedArray[@hyperlink.HyperlinkId]?]
}

///|
priv struct PageListNode {
  page : PageListPage
}

///|
priv struct PageListRow {
  mut row : @page.PageRowState
  cells : FixedArray[@page.PageCellState]
  // The row's hyperlink ids keyed by column, or `None` when the row has no links
  // (the common case). Mirrors `ScreenGridState.link_ids`'s per-row entry; travels
  // with `cells` when the row moves between the active grid and history.
  link_ids : FixedArray[@hyperlink.HyperlinkId]?
  node : PageListNode
  y : @size.CellCountInt
}

///|
priv enum PageListRowSource {
  History(Int32)
  Screen(Int32)
}

///|
pub(all) struct PageListPoint {
  x : @size.CellCountInt
  y : @size.CellCountInt
}

///|
pub(all) struct PageListResizeResult {
  grid : @grid.ScreenGridState
  cursor : PageListPoint?
  saved_cursor : PageListPoint?
}

///|
struct PageListPin {
  mut node : PageListNode
  mut y : @size.CellCountInt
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
  mut rows : @size.CellCountInt
  mut cols : @size.CellCountInt
  mut active_node : PageListNode
  // The active page's persistent logical view. It shares `active_node`'s
  // parallel arrays and owns the private circular row origin; returning this
  // same object from `active_grid` preserves that origin and the recycled-cell
  // pool across callers.
  mut grid : @grid.ScreenGridState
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
  mut style_table : @style.StyleTable
  // The hyperlink intern table, owned and shared exactly like `style_table`.
  mut hyperlink_table : @hyperlink.HyperlinkTable
  // The grapheme intern table, owned and shared exactly like `style_table`.
  mut grapheme_table : @page.GraphemeTable
}

///|
fn PageListPage::new(
  rows : @size.CellCountInt,
  cols : @size.CellCountInt,
) -> PageListPage {
  let actual_rows = @grid.screen_dimension(rows)
  let actual_cols = @grid.screen_dimension(cols)
  let descs : FixedArray[@page.PageRowState] = FixedArray::makei(
    actual_rows.to_int(),
    _ => @page.PageRowState::new(),
  )
  let cells : FixedArray[FixedArray[@page.PageCellState]] = FixedArray::makei(
    actual_rows.to_int(),
    _ => @grid.make_row_cells(actual_cols.to_int()),
  )
  {
    rows: actual_rows,
    cols: actual_cols,
    descs,
    cells,
    link_ids: FixedArray::make(actual_rows.to_int(), None),
  }
}

///|
fn PageListNode::new(page : PageListPage) -> PageListNode {
  { page, }
}

///|
pub fn PageList::new(
  rows : @size.CellCountInt,
  cols : @size.CellCountInt,
  max_rows : Int32,
) -> PageList {
  let active_node = PageListNode::new(PageListPage::new(rows, cols))
  let style_table = @style.StyleTable::new()
  let hyperlink_table = @hyperlink.HyperlinkTable::new()
  let grapheme_table = @page.GraphemeTable::new()
  let grid = @grid.ScreenGridState::from_shared_storage(
    active_node.page.rows,
    active_node.page.cols,
    active_node.page.descs,
    active_node.page.cells,
    active_node.page.link_ids,
    style_table,
    hyperlink_table,
    grapheme_table,
  )
  let state = {
    max_rows,
    rows: active_node.page.rows,
    cols: active_node.page.cols,
    active_node,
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
  state.viewport_pin = Some(state.track_pin(active_node, 0, 0))
  state
}

///|
pub fn PageList::active_grid(self : PageList) -> @grid.ScreenGridState {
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
  visible_rows : @size.CellCountInt,
) -> UInt32 {
  visible_rows.to_uint() + self.scrollback_rows()
}

///|
pub fn PageList::scrollbar(
  self : PageList,
  visible_rows : @size.CellCountInt,
) -> TerminalScrollbar {
  if self.max_rows <= 0 {
    let rows = visible_rows.to_uint()
    return TerminalScrollbar::new(rows, 0U, rows)
  }

  TerminalScrollbar::new(
    self.total_rows(visible_rows),
    self.viewport_row_offset().reinterpret_as_uint(),
    visible_rows.to_uint(),
  )
}

///|
pub fn PageList::row(
  self : PageList,
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
) -> @page.PageRowState? {
  match self.visible_row_source(grid.rows.to_int(), row.to_int()) {
    Some(History(index)) => Some(self.history[index].row)
    Some(Screen(index)) => Some(grid.row_state(index))
    None => None
  }
}

///|
pub fn PageList::cell(
  self : PageList,
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
  col : @size.CellCountInt,
) -> @page.PageCellState? {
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
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
) -> @page.PageRowState? {
  match self.screen_row_source(grid, row.to_int()) {
    Some(History(index)) => Some(self.history[index].row)
    Some(Screen(index)) => Some(grid.row_state(index))
    None => None
  }
}

///|
pub fn PageList::screen_cell(
  self : PageList,
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
  col : @size.CellCountInt,
) -> @page.PageCellState? {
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
  grid : @grid.ScreenGridState,
  source : PageListRowSource,
  col_idx : Int32,
) -> @hyperlink.HyperlinkId {
  match source {
    History(index) => {
      let row = self.history[index]
      if !row.cells[col_idx].has_hyperlink() {
        return @hyperlink.no_hyperlink_id
      }
      match row.link_ids {
        Some(links) => links[col_idx]
        None => @hyperlink.no_hyperlink_id
      }
    }
    Screen(index) =>
      if grid.row_cells(index)[col_idx].has_hyperlink() {
        grid.link_id_at(index, col_idx)
      } else {
        @hyperlink.no_hyperlink_id
      }
  }
}

///|
pub fn PageList::cell_hyperlink(
  self : PageList,
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
  col : @size.CellCountInt,
) -> @hyperlink.CellHyperlink? {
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
/// The raw (gated) `@hyperlink.HyperlinkId` at a visible `(row, col)` — the cheap u16 key the
/// render-snapshot diff compares to notice a hyperlink-only change (the packed
/// cell carries only a presence bit, so two cells under different URIs are equal).
/// Uses the same visible source as `cell` so it lines up with the render cell
/// snapshot. Returns `@hyperlink.no_hyperlink_id` for an unlinked cell.
pub fn PageList::cell_hyperlink_id(
  self : PageList,
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
  col : @size.CellCountInt,
) -> @hyperlink.HyperlinkId {
  let col_idx = col.to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return @hyperlink.no_hyperlink_id
  }
  match self.visible_row_source(grid.rows.to_int(), row.to_int()) {
    Some(source) => self.link_id_at_source(grid, source, col_idx)
    None => @hyperlink.no_hyperlink_id
  }
}

///|
pub fn PageList::screen_cell_hyperlink(
  self : PageList,
  grid : @grid.ScreenGridState,
  row : @size.CellCountInt,
  col : @size.CellCountInt,
) -> @hyperlink.CellHyperlink? {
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
  self.viewport_pin_row_offset = None
}

///|
pub fn PageList::scroll_bottom(self : PageList) -> Unit {
  self.viewport = Active
  self.viewport_pin_row_offset = None
}

///|
pub fn PageList::scroll_delta(self : PageList, delta : Int32) -> Unit {
  if self.max_rows <= 0 {
    self.viewport = Active
    self.viewport_pin_row_offset = None
    return
  }
  self.set_viewport_row_offset(self.viewport_row_offset() + delta)
}

///|
pub fn PageList::capture_top_scroll_region_up(
  self : PageList,
  grid : @grid.ScreenGridState,
  bottom_req : Int32,
  count_req : Int32,
) -> Unit {
  let row_count = grid.rows.to_int()
  let bottom = scrollback_clamp_int(bottom_req, 0, row_count - 1)
  let count = scrollback_clamp_int(count_req, 0, bottom + 1)
  if count == 0 {
    return
  }

  if self.max_rows > 0 {
    let mut row_idx = 0
    while row_idx < count {
      let row = harvest_scrollback_row(grid, row_idx)
      self.move_pins_for_row(
        self.active_node,
        row_idx.to_uint16(),
        row.node,
        row.y,
      )
      self.history.push_back(row)
      row_idx += 1
    }

    // Recycle the cells of rows evicted here as the blank rows the grid shift
    // (which runs immediately after this capture) scrolls in at the bottom — at
    // a full buffer this makes the line feed allocation-free.
    for evicted in self.trim_history() {
      grid.recycle_row_cells(evicted.cells)
    }
  } else {
    self.viewport = Active
    self.viewport_pin_row_offset = None
  }

  self.shift_active_pins_top_region_up(bottom, count)
}

///|
pub fn PageList::capture_full_screen_scroll_down(
  self : PageList,
  grid : @grid.ScreenGridState,
  count_req : Int32,
) -> Unit {
  let count = scrollback_clamp_int(count_req, 0, grid.rows.to_int())
  if count == 0 {
    return
  }

  self.shift_active_pins_down(count)
}

///|
pub fn PageList::full_reset(
  self : PageList,
  _rows : @size.CellCountInt,
) -> Unit {
  self.history.clear()
  self.viewport = Active
  self.viewport_pin_row_offset = None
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
  self.style_table = @style.StyleTable::new()
  self.hyperlink_table = @hyperlink.HyperlinkTable::new()
  self.grapheme_table = @page.GraphemeTable::new()
  // The caller blanked and normalized the old grid before entering this method.
  // Install one persistent replacement over those same active-page arrays so
  // future `active_grid()` calls observe the fresh table identities.
  self.grid = @grid.ScreenGridState::from_shared_storage(
    self.active_node.page.rows,
    self.cols,
    self.active_node.page.descs,
    self.active_node.page.cells,
    self.active_node.page.link_ids,
    self.style_table,
    self.hyperlink_table,
    self.grapheme_table,
  )
}

///|
pub fn PageList::clear_history(self : PageList) -> Unit {
  for row in self.history {
    self.mark_pins_for_row_garbage(row)
  }
  self.history.clear()
  self.viewport = Active
  self.viewport_pin_row_offset = None
}

///|
/// Returns the rows evicted from the front of history (empty if none), so the
/// caller can recycle their cell arrays. The rows are already dropped from
/// history and their pins marked garbage on return.
fn PageList::trim_history(self : PageList) -> Array[PageListRow] {
  if self.max_rows <= 0 {
    for row in self.history {
      self.mark_pins_for_row_garbage(row)
    }
    self.history.clear()
    self.viewport = Active
    self.viewport_pin_row_offset = None
    return []
  }

  let excess = self.history.length() - self.max_rows
  if excess <= 0 {
    return []
  }

  // Materialize a Pin viewport's offset before the front rows are dropped, so
  // fixup_viewport can shift it by `excess` (indices move down by that much).
  match self.viewport {
    Pin => {
      let _ = self.viewport_row_offset()
    }
    _ => ()
  }
  // Evict the oldest rows from the front of the ring buffer: O(excess) (== 1
  // per line feed once full), not an O(history) array rebuild.
  let removed : Array[PageListRow] = []
  for _ in 0..<excess {
    match self.history.pop_front() {
      Some(row) => removed.push(row)
      None => break
    }
  }
  self.fixup_viewport(excess)
  self.mark_pins_for_rows_garbage(removed)
  removed
}

///|
#derive(Eq, Debug)
pub(all) enum TerminalScreen {
  Primary
  Alternate
}

///|
pub(all) struct Pin {
  screen : TerminalScreen
  pin : PageListPin
}
