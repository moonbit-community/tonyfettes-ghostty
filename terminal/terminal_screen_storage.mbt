///|
priv struct TerminalScreenStorage {
  mut grid : @screen.ScreenGridState
  cursor : @screen.TerminalCursorState
  saved_cursor : @screen.ScreenSavedCursorState
  scrollback : @screen.PageList
  kitty_graphics : KittyGraphicsState
  // Semantic-prompt state is per-screen: the alternate screen used by
  // fullscreen apps must not inherit the primary screen's OSC 133 zones,
  // and its rows must not be stamped with the primary's leftover prompt
  // state. Swapped alongside grid/cursor/scrollback in load/store.
  semantic : @screen.ScreenSemanticState
}

///|
fn TerminalScreenStorage::resize(
  self : TerminalScreenStorage,
  rows : @screen.CellCountInt,
  cols : @screen.CellCountInt,
) -> @screen.PageListResizeResult {
  let pending_wrap = self.cursor.pending_wrap()
  let saved_cursor = if self.saved_cursor.has_saved() {
    Some(self.saved_cursor.restore())
  } else {
    None
  }
  let result = self.scrollback.resize(
    self.grid,
    cols,
    rows,
    self.cursor,
    saved_cursor,
  )
  self.grid = result.grid
  self.cursor.resize(rows, cols)
  match result.cursor {
    Some(point) => {
      self.cursor.x = point.x
      self.cursor.y = point.y
      self.cursor.set_pending_wrap(
        pending_wrap && point.x == self.grid.cols - 1,
      )
    }
    None => {
      self.cursor.x = 0
      self.cursor.y = 0
      self.cursor.set_pending_wrap(false)
    }
  }
  self.saved_cursor.resize(result.saved_cursor, cols)
  result
}

///|
fn TerminalScreenStorage::new(
  rows : @screen.CellCountInt,
  cols : @screen.CellCountInt,
  max_scrollback : Int32,
) -> TerminalScreenStorage {
  let scrollback = @screen.PageList::new(rows, cols, max_scrollback)
  {
    grid: scrollback.active_grid(),
    cursor: @screen.TerminalCursorState::new(rows, cols),
    saved_cursor: @screen.ScreenSavedCursorState::new(),
    scrollback,
    kitty_graphics: KittyGraphicsState::new(),
    semantic: @screen.ScreenSemanticState::new(),
  }
}
