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
test "terminal screen state/scrollback snapshots and viewport movement" {
  // Use the page list's own active grid so the grid and scrollback share one set
  // of intern tables — as they always do in production. (A standalone grid would
  // mint a separate hyperlink table, and a row's id would not resolve once it
  // scrolled into this list's history, which resolves against the list's table.)
  let scrollback = PageList::new(2, 5, 1)
  let grid = scrollback.active_grid()
  let mut style = CellStyle::new()
  style = style.apply_attribute(Bold)
  let hyperlink = CellHyperlink::explicit("https://example.com", "id")
  fill_terminal_screen_row(
    grid,
    0,
    [b'h', b'e', b'l', b'l', b'o'],
    style,
    Some(hyperlink),
  )
  fill_terminal_screen_row(
    grid,
    1,
    [b'w', b'o', b'r', b'l', b'd'],
    CellStyle::new(),
    None,
  )
  guard scrollback.row(grid, 3) == None &&
    scrollback.cell(grid, 0, 9) == None &&
    scrollback.cell(grid, 3, 0) == None else {
    fail("expected out of bounds viewport access to stay safe")
  }

  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)
  scrollback.scroll_top()

  let row = scrollback.row(grid, 0).unwrap()
  let cell = scrollback.cell(grid, 0, 0).unwrap()
  guard row.styled() &&
    cell.codepoint() == b'h'.to_uint() &&
    cell.has_hyperlink() &&
    grid.style_table.get(cell.style_id()).bold() &&
    scrollback.cell_hyperlink(grid, 0, 0) == Some(hyperlink) else {
    fail("expected scrollback history snapshots")
  }

  scrollback.scroll_delta(999)
  guard scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'h'.to_uint() else {
    fail("expected clamp at top of scrollback")
  }
  scrollback.scroll_delta(-999)
  guard scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'h'.to_uint() else {
    fail("expected clamp at bottom of scrollback")
  }
}

///|
test "terminal screen state/reacquired grid keeps origin and reset replaces it" {
  let scrollback = PageList::new(3, 3, 3)
  let grid = scrollback.active_grid()
  let mut style = CellStyle::new()
  style = style.apply_attribute(Bold)
  let hyperlink = CellHyperlink::explicit(
    "https://example.com/origin", "origin",
  )
  grid.write_cell(
    0,
    0,
    b'A'.to_uint(),
    Narrow,
    style,
    false,
    Prompt,
    Some(hyperlink),
  )
  grid.recompute_row_flags(0)
  let grapheme_cursor = TerminalCursorState::new(3, 3)
  grapheme_cursor.x = 1
  grid.append_grapheme(grapheme_cursor, 0x301U)
  fill_terminal_screen_row(grid, 1, [b'B'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 2, [b'C'], CellStyle::new(), None)
  let history_pin = scrollback
    .pin(grid, Active(Coordinate::new(0, 0U)))
    .unwrap()
  let survivor_pin = scrollback
    .pin(grid, Active(Coordinate::new(0, 2U)))
    .unwrap()

  scrollback.capture_top_scroll_region_up(grid, 2, 1)
  let scroll_cursor = TerminalCursorState::new(3, 3)
  grid.scroll_up(scroll_cursor, CellStyle::new(), 1)
  let reacquired = scrollback.active_grid()
  guard physical_equal(grid, reacquired) &&
    reacquired.row_cells(0)[0].codepoint() == b'B'.to_uint() &&
    reacquired.row_cells(1)[0].codepoint() == b'C'.to_uint() &&
    reacquired.row_cells(2)[0].is_empty() else {
    fail("expected active_grid to preserve the wrapped logical grid object")
  }
  guard scrollback.point_from_pin(reacquired, history_pin, History) ==
    Some(Coordinate::new(0, 0U)) &&
    scrollback.point_from_pin(reacquired, survivor_pin, Active) ==
    Some(Coordinate::new(0, 1U)) else {
    fail("expected wrapped scroll to preserve history and active pin positions")
  }

  scrollback.scroll_top()
  let history_row = scrollback.row(reacquired, 0).unwrap()
  let history_cell = scrollback.cell(reacquired, 0, 0).unwrap()
  guard history_row.styled() &&
    history_row.grapheme() &&
    history_row.hyperlink() &&
    history_cell.has_grapheme() &&
    reacquired.style_table.get(history_cell.style_id()).bold() &&
    scrollback.cell_hyperlink(reacquired, 0, 0) == Some(hyperlink) else {
    fail("expected wrapped scrollback capture to preserve row metadata")
  }

  let old_style_table = reacquired.style_table
  reacquired.full_reset()
  scrollback.full_reset(reacquired.rows)
  let reset_grid = scrollback.active_grid()
  guard !physical_equal(reacquired, reset_grid) &&
    physical_equal(reset_grid, scrollback.active_grid()) &&
    !physical_equal(old_style_table, reset_grid.style_table) &&
    reset_grid.row_cells(0)[0].is_empty() else {
    fail("expected reset to install one persistent grid with fresh tables")
  }
}

///|
test "terminal screen state/viewport top survives future scrollback" {
  let grid = ScreenGridState::new(2, 3)
  fill_terminal_screen_row(grid, 0, [b'a', b'b', b'c'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 1, [b'd', b'e', b'f'], CellStyle::new(), None)

  let scrollback = PageList::new(2, 3, 2)
  scrollback.scroll_top()
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)

  guard scrollback.viewport_row_offset() == 0 else {
    fail("expected top viewport to remain pinned when scrollback appears")
  }
}

///|
test "terminal screen state/empty scrollback delta stays active" {
  let grid = ScreenGridState::new(2, 3)
  fill_terminal_screen_row(grid, 0, [b'a', b'b', b'c'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 1, [b'd', b'e', b'f'], CellStyle::new(), None)

  let scrollback = PageList::new(2, 3, 2)
  scrollback.scroll_delta(-1)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)

  guard scrollback.viewport_row_offset() == 1 else {
    fail("expected no-op delta scroll to keep viewport active")
  }
}

///|
test "terminal screen state/zero max scrollback trim and resets" {
  let grid = ScreenGridState::new(2, 3)
  fill_terminal_screen_row(grid, 0, [b'a', b'b', b'c'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 1, [b'd', b'e', b'f'], CellStyle::new(), None)

  let scrollback = PageList::new(2, 3, 0)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 0)
  scrollback.capture_full_screen_scroll_down(grid, 0)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)
  scrollback.trim_history() |> ignore
  guard scrollback.scrollback_rows() == 0U else {
    fail("expected zero max scrollback to drop history")
  }

  let limited = PageList::new(2, 3, 1)
  limited.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)
  limited.scroll_top()
  limited.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)
  guard limited.scrollback_rows() == 1U else {
    fail("expected history trimming")
  }
  limited.capture_full_screen_scroll_down(grid, 1)
  limited.full_reset(2)
  guard limited.scrollback_rows() == 0U &&
    limited.cell(grid, 0, 0).unwrap().codepoint() == b'a'.to_uint() else {
    fail("expected full reset to clear history and viewport state")
  }
}

///|
test "terminal screen state/point helpers cover source mappings" {
  let grid = ScreenGridState::new(2, 3)
  fill_terminal_screen_row(grid, 0, [b'a', b'b', b'c'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 1, [b'd', b'e', b'f'], CellStyle::new(), None)

  let scrollback = PageList::new(2, 3, 2)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)

  let history_cell = scrollback
    .cell_at_point(grid, History(Coordinate::new(0, 0U)))
    .unwrap()
  let out_of_col = scrollback.cell_at_point(
    grid,
    History(Coordinate::new(9, 0U)),
  )
  let out_of_row = scrollback.cell_at_point(
    grid,
    Screen(Coordinate::new(0, 9U)),
  )
  guard history_cell.codepoint() == b'a'.to_uint() &&
    out_of_col == None &&
    out_of_row == None else {
    fail("expected point cell lookup bounds and missing-row guards")
  }

  let history_as_screen = scrollback.point_from_point(
    grid,
    History(Coordinate::new(0, 0U)),
    Screen,
  )
  let screen_as_active = scrollback.point_from_point(
    grid,
    Screen(Coordinate::new(0, 2U)),
    Active,
  )
  let out_of_active = scrollback.point_from_point(
    grid,
    Active(Coordinate::new(0, 9U)),
    Screen,
  )
  guard history_as_screen == Some(Coordinate::new(0, 0U)) &&
    screen_as_active == Some(Coordinate::new(0, 1U)) &&
    out_of_active == None else {
    fail("expected point reconstruction guards and screen coordinates")
  }

  guard scrollback.screen_row_source(grid, -1) is None &&
    scrollback.history_row_source(-1) is None &&
    scrollback.history_row_source(0) is Some(History(_)) else {
    fail("expected screen/history source guards")
  }

  let history_as_viewport_bottom = scrollback.point_from_point(
    grid,
    History(Coordinate::new(0, 0U)),
    Viewport,
  )
  guard history_as_viewport_bottom == None else {
    fail("expected viewport lookup miss cases at viewport bottom")
  }
  scrollback.scroll_top()
  let history_as_viewport_top = scrollback.point_from_point(
    grid,
    History(Coordinate::new(0, 0U)),
    Viewport,
  )
  guard history_as_viewport_top == Some(Coordinate::new(0, 0U)) else {
    fail("expected viewport lookup hit after scrolling to top")
  }
}

///|
test "pagelist/steady-state capture recycles evicted row cells" {
  let scrollback = PageList::new(2, 3, 2)
  let grid = scrollback.active_grid()
  fill_terminal_screen_row(grid, 0, [b'A', b'0', b'0'], CellStyle::new(), None)
  fill_terminal_screen_row(grid, 1, [b'B', b'1', b'1'], CellStyle::new(), None)

  // Fill scrollback to max_rows = 2.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
  fill_terminal_screen_row(grid, 1, [b'C', b'2', b'2'], CellStyle::new(), None)
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
  fill_terminal_screen_row(grid, 1, [b'D', b'3', b'3'], CellStyle::new(), None)
  guard scrollback.scrollback_rows() == 2U && grid.cell_pool.is_empty() else {
    fail("expected full scrollback with empty cell pool before steady state")
  }

  // Steady-state capture at capacity evicts 'A', recycles its cell buffer into
  // grid.cell_pool, and retains ['B', 'C'] in history.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  guard scrollback.scrollback_rows() == 2U &&
    grid.cell_pool.length() == 1 &&
    scrollback.history[0].cells[0].codepoint() == b'B'.to_uint() &&
    scrollback.history[1].cells[0].codepoint() == b'C'.to_uint() else {
    fail("expected steady-state capture to recycle evicted cells and reuse row")
  }

  // Subsequent shift consumes the recycled buffer from grid.cell_pool.
  grid.shift_region_up(0, 1, 0, 2, 1, CellStyle::new())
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
