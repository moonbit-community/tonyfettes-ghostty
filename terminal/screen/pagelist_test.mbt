///|
test "terminal screen state/reuses an evicted history row for the next blank" {
  let scrollback = @screen.PageList::new(2, 2, 1)
  let grid = scrollback.active_grid()
  let style = @screen.CellStyle::new()
  let cursor = @screen.TerminalCursorState::new(2, 2)
  grid.write_cell(0, 0, b'A'.to_uint(), Narrow, style, false, Output, None)
  grid.write_cell(1, 0, b'B'.to_uint(), Narrow, style, false, Output, None)

  // The first scroll fills the one-row history without evicting anything.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.scroll_up(cursor, style, 1)
  grid.write_cell(1, 0, b'C'.to_uint(), Narrow, style, false, Output, None)

  // The second capture evicts A and offers its cell buffer to the grid. The
  // following shift must reuse that buffer as a blank row without aliasing B
  // in history or C on the active screen.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.scroll_up(cursor, style, 1)
  guard grid.row_cells(0)[0].codepoint() == b'C'.to_uint() &&
    grid.row_cells(1)[0].is_empty() else {
    fail("expected recycled storage to become a distinct active blank row")
  }

  scrollback.scroll_top()
  guard scrollback.cell(grid, 0, 0).unwrap().codepoint() == b'B'.to_uint() else {
    fail("expected the retained history row to survive pooled blank reuse")
  }
}

///|
fn fill_pagelist_row(
  grid : @screen.ScreenGridState,
  row : Int32,
  chars : Array[Byte],
  style : @screen.CellStyle,
  hyperlink : @screen.CellHyperlink?,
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
  let scrollback = @screen.PageList::new(2, 5, 1)
  let grid = scrollback.active_grid()
  let mut style = @screen.CellStyle::new()
  style = style.apply_attribute(Bold)
  let hyperlink = @screen.CellHyperlink::explicit("https://example.com", "id")
  fill_pagelist_row(
    grid,
    0,
    [b'h', b'e', b'l', b'l', b'o'],
    style,
    Some(hyperlink),
  )
  fill_pagelist_row(
    grid,
    1,
    [b'w', b'o', b'r', b'l', b'd'],
    @screen.CellStyle::new(),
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
  let scrollback = @screen.PageList::new(3, 3, 3)
  let grid = scrollback.active_grid()
  let mut style = @screen.CellStyle::new()
  style = style.apply_attribute(Bold)
  let hyperlink = @screen.CellHyperlink::explicit(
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
  let grapheme_cursor = @screen.TerminalCursorState::new(3, 3)
  grapheme_cursor.x = 1
  grid.append_grapheme(grapheme_cursor, 0x301U)
  fill_pagelist_row(grid, 1, [b'B'], @screen.CellStyle::new(), None)
  fill_pagelist_row(grid, 2, [b'C'], @screen.CellStyle::new(), None)
  let history_pin = scrollback
    .pin(grid, Active(@screen.Coordinate::new(0, 0U)))
    .unwrap()
  let survivor_pin = scrollback
    .pin(grid, Active(@screen.Coordinate::new(0, 2U)))
    .unwrap()

  scrollback.capture_top_scroll_region_up(grid, 2, 1)
  let scroll_cursor = @screen.TerminalCursorState::new(3, 3)
  grid.scroll_up(scroll_cursor, @screen.CellStyle::new(), 1)
  let reacquired = scrollback.active_grid()
  guard physical_equal(grid, reacquired) &&
    reacquired.row_cells(0)[0].codepoint() == b'B'.to_uint() &&
    reacquired.row_cells(1)[0].codepoint() == b'C'.to_uint() &&
    reacquired.row_cells(2)[0].is_empty() else {
    fail("expected active_grid to preserve the wrapped logical grid object")
  }
  guard scrollback.point_from_pin(reacquired, history_pin, History) ==
    Some(@screen.Coordinate::new(0, 0U)) &&
    scrollback.point_from_pin(reacquired, survivor_pin, Active) ==
    Some(@screen.Coordinate::new(0, 1U)) else {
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
  let grid = @screen.ScreenGridState::new(2, 3)
  fill_pagelist_row(grid, 0, [b'a', b'b', b'c'], @screen.CellStyle::new(), None)
  fill_pagelist_row(grid, 1, [b'd', b'e', b'f'], @screen.CellStyle::new(), None)

  let scrollback = @screen.PageList::new(2, 3, 2)
  scrollback.scroll_top()
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)

  guard scrollback.viewport_row_offset() == 0 else {
    fail("expected top viewport to remain pinned when scrollback appears")
  }
}

///|
test "terminal screen state/empty scrollback delta stays active" {
  let grid = @screen.ScreenGridState::new(2, 3)
  fill_pagelist_row(grid, 0, [b'a', b'b', b'c'], @screen.CellStyle::new(), None)
  fill_pagelist_row(grid, 1, [b'd', b'e', b'f'], @screen.CellStyle::new(), None)

  let scrollback = @screen.PageList::new(2, 3, 2)
  scrollback.scroll_delta(-1)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)

  guard scrollback.viewport_row_offset() == 1 else {
    fail("expected no-op delta scroll to keep viewport active")
  }
}

///|
test "terminal screen state/zero max scrollback trim and resets" {
  let grid = @screen.ScreenGridState::new(2, 3)
  fill_pagelist_row(grid, 0, [b'a', b'b', b'c'], @screen.CellStyle::new(), None)
  fill_pagelist_row(grid, 1, [b'd', b'e', b'f'], @screen.CellStyle::new(), None)

  let scrollback = @screen.PageList::new(2, 3, 0)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 0)
  scrollback.capture_full_screen_scroll_down(grid, 0)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)
  guard scrollback.scrollback_rows() == 0U else {
    fail("expected zero max scrollback to drop history")
  }

  let limited = @screen.PageList::new(2, 3, 1)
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
  let grid = @screen.ScreenGridState::new(2, 3)
  fill_pagelist_row(grid, 0, [b'a', b'b', b'c'], @screen.CellStyle::new(), None)
  fill_pagelist_row(grid, 1, [b'd', b'e', b'f'], @screen.CellStyle::new(), None)

  let scrollback = @screen.PageList::new(2, 3, 2)
  scrollback.capture_top_scroll_region_up(grid, grid.rows.to_int() - 1, 1)

  let history_cell = scrollback
    .cell_at_point(grid, History(@screen.Coordinate::new(0, 0U)))
    .unwrap()
  let out_of_col = scrollback.cell_at_point(
    grid,
    History(@screen.Coordinate::new(9, 0U)),
  )
  let out_of_row = scrollback.cell_at_point(
    grid,
    Screen(@screen.Coordinate::new(0, 9U)),
  )
  guard history_cell.codepoint() == b'a'.to_uint() &&
    out_of_col == None &&
    out_of_row == None else {
    fail("expected point cell lookup bounds and missing-row guards")
  }

  let history_as_screen = scrollback.point_from_point(
    grid,
    History(@screen.Coordinate::new(0, 0U)),
    Screen,
  )
  let screen_as_active = scrollback.point_from_point(
    grid,
    Screen(@screen.Coordinate::new(0, 2U)),
    Active,
  )
  let out_of_active = scrollback.point_from_point(
    grid,
    Active(@screen.Coordinate::new(0, 9U)),
    Screen,
  )
  guard history_as_screen == Some(@screen.Coordinate::new(0, 0U)) &&
    screen_as_active == Some(@screen.Coordinate::new(0, 1U)) &&
    out_of_active == None else {
    fail("expected point reconstruction guards and screen coordinates")
  }

  let history_as_viewport_bottom = scrollback.point_from_point(
    grid,
    History(@screen.Coordinate::new(0, 0U)),
    Viewport,
  )
  guard history_as_viewport_bottom == None else {
    fail("expected viewport lookup miss cases at viewport bottom")
  }
  scrollback.scroll_top()
  let history_as_viewport_top = scrollback.point_from_point(
    grid,
    History(@screen.Coordinate::new(0, 0U)),
    Viewport,
  )
  guard history_as_viewport_top == Some(@screen.Coordinate::new(0, 0U)) else {
    fail("expected viewport lookup hit after scrolling to top")
  }
}

///|
test "pagelist/steady-state capture recycles evicted row cells" {
  let scrollback = @screen.PageList::new(2, 3, 2)
  let grid = scrollback.active_grid()
  let cursor = @screen.TerminalCursorState::new(2, 3)
  let style = @screen.CellStyle::new()
  fill_pagelist_row(grid, 0, [b'A', b'0', b'0'], style, None)
  fill_pagelist_row(grid, 1, [b'B', b'1', b'1'], style, None)

  // Fill scrollback to max_rows = 2.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.scroll_up(cursor, style, 1)
  fill_pagelist_row(grid, 1, [b'C', b'2', b'2'], style, None)
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  grid.scroll_up(cursor, style, 1)
  fill_pagelist_row(grid, 1, [b'D', b'3', b'3'], style, None)
  guard scrollback.scrollback_rows() == 2U && grid.cell_pool.is_empty() else {
    fail("expected full scrollback with empty cell pool before steady state")
  }

  // Steady-state capture at capacity evicts 'A', recycles its cell buffer into
  // grid.cell_pool, and retains ['B', 'C'] in history.
  scrollback.capture_top_scroll_region_up(grid, 1, 1)
  guard scrollback.scrollback_rows() == 2U &&
    grid.cell_pool.length() == 1 &&
    scrollback
    .cell_at_point(grid, History(@screen.Coordinate::new(0, 0U)))
    .unwrap()
    .codepoint() ==
    b'B'.to_uint() &&
    scrollback
    .cell_at_point(grid, History(@screen.Coordinate::new(0, 1U)))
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
