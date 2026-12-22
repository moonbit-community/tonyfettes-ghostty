///|
fn fill_terminal_screen_row(
  grid : ScreenGridState,
  row : Int32,
  chars : Array[Byte],
  style : CellStyle,
  hyperlink : CellHyperlink?,
) -> Unit {
  for index in 0..<chars.length() {
    grid.write_cell(
      row,
      index,
      chars[index].to_uint(),
      Narrow,
      style,
      false,
      Prompt,
      hyperlink,
    )
  }
  grid.recompute_row_flags(row)
}

///|
test "pagelist/private row source guards reject negative indices" {
  let grid = ScreenGridState::new(2, 3)
  fill_terminal_screen_row(grid, 0, [b'a', b'b', b'c'], CellStyle::new(), None)
  let scrollback = PageList::new(2, 3, 2)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)
  guard scrollback.screen_row_source(grid, -1) is None &&
    scrollback.history_row_source(-1) is None &&
    scrollback.history_row_source(0) is Some(History(_)) else {
    fail("expected screen/history source guards")
  }
}

///|
test "pagelist/lazy viewport pin tracks and cleans up tracked_pins" {
  let scrollback = PageList::new(2, 3, 2)
  let grid = scrollback.active_grid()
  guard scrollback.tracked_pins.is_empty() && scrollback.viewport_pin is None else {
    fail("expected fresh PageList to have no tracked pins")
  }

  fill_terminal_screen_row(grid, 0, [b'A', b'0', b'0'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 1, [b'B', b'1', b'1'], CellStyle::new(), None)
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
  fill_terminal_screen_row(grid, 1, [b'C', b'2', b'2'], CellStyle::new(), None)
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
  fill_terminal_screen_row(grid, 1, [b'D', b'3', b'3'], CellStyle::new(), None)

  scrollback.scroll_top()
  guard scrollback.tracked_pins.is_empty() && scrollback.viewport_pin is None else {
    fail("expected Top viewport not to register a viewport pin")
  }
  scrollback.scroll_bottom()
  guard scrollback.tracked_pins.is_empty() && scrollback.viewport_pin is None else {
    fail("expected Active viewport not to register a viewport pin")
  }

  // Scrolling into Pin viewport registers a single lazy viewport pin on 'B'.
  scrollback.scroll_delta(-1)
  guard scrollback.tracked_pins.length() == 1 &&
    scrollback.viewport_pin is Some(_) &&
    scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'B'.to_uint() else {
    fail("expected Pin viewport to register a viewport pin on row B")
  }

  // Capturing 'C' evicts 'A'; pinned row 'B' survives at history[0].
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
  fill_terminal_screen_row(grid, 1, [b'E', b'4', b'4'], CellStyle::new(), None)
  guard scrollback.tracked_pins.length() == 1 &&
    scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'B'.to_uint() else {
    fail("expected pinned row B to stay anchored while still in history")
  }

  // Capturing 'D' evicts 'B'; viewport falls back to Active and drops the pin.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
  guard scrollback.tracked_pins.is_empty() &&
    scrollback.viewport_pin is None &&
    scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'E'.to_uint() else {
    fail("expected eviction of pinned row to fall back to Active and drop pin")
  }

  // Returning from Pin to Top or Active also clears the viewport pin.
  scrollback.scroll_delta(-1)
  guard scrollback.tracked_pins.length() == 1 else {
    fail("expected Pin viewport to re-register pin")
  }
  scrollback.scroll_top()
  guard scrollback.tracked_pins.is_empty() &&
    scrollback.viewport_pin is None &&
    scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'C'.to_uint() else {
    fail("expected scroll_top to clear viewport pin")
  }
  scrollback.scroll_bottom()
  scrollback.scroll_delta(-1)
  guard scrollback.tracked_pins.length() == 1 else {
    fail("expected Pin viewport to re-register pin")
  }
  scrollback.scroll_bottom()
  guard scrollback.tracked_pins.is_empty() && scrollback.viewport_pin is None else {
    fail("expected scroll_bottom to clear viewport pin")
  }
}

///|
test "pagelist/steady-state capture recycles evicted row cells" {
  let scrollback = PageList::new(2, 3, 2)
  let grid = scrollback.active_grid()
  let cursor = TerminalCursorState::new(2, 3)
  let style = CellStyle::new()
  fill_terminal_screen_row(grid, 0, [b'A', b'0', b'0'], style, None)
  fill_terminal_screen_row(grid, 1, [b'B', b'1', b'1'], style, None)

  // Fill scrollback to max_rows = 2.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.scroll_up(cursor, style, 1)
  fill_terminal_screen_row(grid, 1, [b'C', b'2', b'2'], style, None)
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.scroll_up(cursor, style, 1)
  fill_terminal_screen_row(grid, 1, [b'D', b'3', b'3'], style, None)
  guard scrollback.scrollback_rows() == 2U && grid.cell_pool.is_empty() else {
    fail("expected full scrollback with empty cell pool before steady state")
  }

  // Steady-state capture at capacity evicts 'A', recycles its cell buffer into
  // grid.cell_pool, and retains ['B', 'C'] in history.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  guard scrollback.scrollback_rows() == 2U &&
    grid.cell_pool.length() == 1 &&
    scrollback
    .cell_at_point(grid, History(Coordinate::new(0, 0U)))
    .unwrap()
    .codepoint() ==
    b'B'.to_uint() &&
    scrollback
    .cell_at_point(grid, History(Coordinate::new(0, 1U)))
    .unwrap()
    .codepoint() ==
    b'C'.to_uint() else {
    fail("expected steady-state capture to recycle evicted cells and reuse row")
  }

  // Subsequent shift consumes the recycled buffer from grid.cell_pool.
  grid.scroll_up(cursor, style, 1)
  guard grid.cell_pool.is_empty() &&
    scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'D'.to_uint() else {
    fail("expected active shift to reuse recycled row buffer")
  }
  scrollback.scroll_top()
  guard scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'B'.to_uint() &&
    scrollback.cell(grid, 1, 0).unwrap().codepoint() == b'C'.to_uint() else {
    fail("expected top viewport to read retained history rows")
  }
}
