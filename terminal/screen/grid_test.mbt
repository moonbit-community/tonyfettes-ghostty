///|
fn grid_expect_row(
  grid : @screen.ScreenGridState,
  row : @screen.CellCountInt,
) -> @screen.PageRowState {
  grid.row(row).unwrap()
}

///|
fn grid_cell_style(
  grid : @screen.ScreenGridState,
  row : Int32,
  col : Int32,
) -> @screen.CellStyle {
  grid.style_table.get(grid.row_cells(row)[col].style_id())
}

///|
fn grid_cell_hyperlink(
  grid : @screen.ScreenGridState,
  row : Int32,
  col : Int32,
) -> @screen.CellHyperlink? {
  if grid.row_cells(row)[col].has_hyperlink() {
    grid.hyperlink_table.get(grid.link_id_at(row, col))
  } else {
    None
  }
}

///|
fn grid_cell(
  grid : @screen.ScreenGridState,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState? {
  let row_idx = row.to_int()
  let col_idx = col.to_int()
  if row_idx < 0 ||
    row_idx >= grid.rows.to_int() ||
    col_idx < 0 ||
    col_idx >= grid.cols.to_int() {
    None
  } else {
    Some(grid.row_cells(row_idx)[col_idx])
  }
}

///|
fn grid_expect_cell(
  grid : @screen.ScreenGridState,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState {
  grid_cell(grid, row, col).unwrap()
}

///|
fn grid_set_cell(
  grid : @screen.ScreenGridState,
  row : Int32,
  col : Int32,
  cell : @screen.PageCellState,
) -> Unit {
  grid.row_cells(row)[col] = cell
}

///|
fn grid_fill_ascii(
  grid : @screen.ScreenGridState,
  row : Int32,
  chars : Array[Byte],
) -> Unit {
  for i in 0..<chars.length() {
    grid.write_cell(
      row,
      i,
      chars[i].to_uint(),
      Narrow,
      @screen.CellStyle::new(),
      false,
      Output,
      None,
    )
  }
  grid.recompute_row_flags(row)
}

///|
fn grid_print_narrow(
  grid : @screen.ScreenGridState,
  cursor : @screen.TerminalCursorState,
  codepoint : UInt32,
  style : @screen.CellStyle,
  hyperlink : @screen.CellHyperlink?,
) -> Unit {
  let saved_x = cursor.x
  let saved_y = cursor.y
  let saved_pw = cursor.pending_wrap
  grid.print(
    cursor,
    codepoint,
    1,
    style,
    false,
    Output,
    None,
    hyperlink,
    true,
    false,
  )
  cursor.x = saved_x
  cursor.y = saved_y
  cursor.pending_wrap = saved_pw
}

///|
test "screen grid/new clamps zero dimensions and accessors" {
  let grid = @screen.ScreenGridState::new(0, 0)
  guard grid.rows == 1 && grid.cols == 1 else {
    fail("expected zero dimensions to clamp to one")
  }

  let row = grid_expect_row(grid, 0)
  guard !row.wrap() && row.semantic_prompt() == None else {
    fail("expected default row")
  }

  let cell = grid_expect_cell(grid, 0, 0)
  guard cell.codepoint() == 0U && cell.wide() == Narrow && cell.is_empty() else {
    fail("expected default cell")
  }

  guard grid.row(1) == None && grid_cell(grid, 0, 1) == None else {
    fail("expected out of bounds access to return none")
  }
}

///|
test "screen grid/print stores metadata and repeat clamps zero count" {
  let grid = @screen.ScreenGridState::new(2, 5)
  let cursor = @screen.TerminalCursorState::new(2, 5)
  let mut style = @screen.CellStyle::new()
  style = style.apply_attribute(Bold)
  style = style.apply_attribute(Color256Bg(7))
  let hyperlink = @screen.CellHyperlink::explicit("https://example.com", "link")

  grid.print(
    cursor,
    b'A'.to_uint(),
    1,
    style,
    true,
    Prompt,
    Prompt,
    Some(hyperlink),
    true,
    false,
  )

  let cell = grid_expect_cell(grid, 0, 0)
  guard cell.codepoint() == b'A'.to_uint() &&
    grid_cell_style(grid, 0, 0).bold() &&
    cell.is_protected() &&
    grid_cell_hyperlink(grid, 0, 0) == Some(hyperlink) &&
    cell.semantic_content() == Prompt else {
    fail("expected printed cell metadata")
  }

  let row = grid_expect_row(grid, 0)
  guard row.semantic_prompt() == Prompt &&
    row.styled() &&
    row.hyperlink() &&
    row.dirty() else {
    fail("expected printed row metadata")
  }

  grid.print_repeat(
    cursor,
    b'B'.to_uint(),
    1,
    style,
    false,
    Output,
    None,
    None,
    true,
    false,
    0,
  )

  guard grid_expect_cell(grid, 0, 1).codepoint() == b'B'.to_uint() &&
    cursor.x() == 2 &&
    cursor.y() == 0 else {
    fail("expected repeat with zero count to print once")
  }
}

///|
test "screen grid/print wide wrap and one-column fallback" {
  let grid = @screen.ScreenGridState::new(2, 4)
  let cursor = @screen.TerminalCursorState::new(2, 4)
  cursor.x = 3

  grid.print(
    cursor,
    0x4E2DU,
    2,
    @screen.CellStyle::new(),
    false,
    Prompt,
    Prompt,
    None,
    true,
    false,
  )

  guard grid_expect_row(grid, 0).wrap() &&
    grid_expect_row(grid, 1).wrap_continuation() else {
    fail("expected wide print to mark wrap and continuation")
  }
  guard grid_expect_cell(grid, 0, 3).wide() == SpacerHead &&
    grid_expect_cell(grid, 1, 0).wide() == Wide &&
    grid_expect_cell(grid, 1, 1).wide() == SpacerTail &&
    cursor.x() == 2 &&
    cursor.y() == 1 else {
    fail("expected wrapped wide cell layout")
  }

  let skinny = @screen.ScreenGridState::new(1, 1)
  let skinny_cursor = @screen.TerminalCursorState::new(1, 1)
  skinny.print(
    skinny_cursor,
    0x4E2DU,
    2,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )

  guard grid_expect_cell(skinny, 0, 0).wide() == Narrow &&
    grid_expect_cell(skinny, 0, 0).codepoint() == 0U &&
    skinny_cursor.pending_wrap() else {
    fail("expected one-column fallback to write a narrow spacer")
  }
}

///|
test "screen grid/print edge branches and insert mode" {
  let no_width_grid = @screen.ScreenGridState::new(1, 3)
  let no_width_cursor = @screen.TerminalCursorState::new(1, 3)
  no_width_grid.print(
    no_width_cursor,
    b'X'.to_uint(),
    0,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard grid_expect_cell(no_width_grid, 0, 0).is_empty() else {
    fail("expected width<=0 print to no-op")
  }

  let right_limit_grid = @screen.ScreenGridState::new(1, 4)
  let right_limit_cursor = @screen.TerminalCursorState::new(1, 4)
  right_limit_cursor.right_margin = 1
  right_limit_cursor.x = 3
  right_limit_grid.print(
    right_limit_cursor,
    b'R'.to_uint(),
    1,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard grid_expect_cell(right_limit_grid, 0, 3).codepoint() == b'R'.to_uint() &&
    right_limit_cursor.pending_wrap() else {
    fail("expected cursor outside margin to use full-width right limit")
  }

  let wrap_grid = @screen.ScreenGridState::new(2, 3)
  let wrap_cursor = @screen.TerminalCursorState::new(2, 3)
  wrap_cursor.x = 2
  wrap_cursor.pending_wrap = true
  wrap_grid.print(
    wrap_cursor,
    b'W'.to_uint(),
    1,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard wrap_cursor.y() == 1 &&
    wrap_cursor.x() == 1 &&
    grid_expect_cell(wrap_grid, 1, 0).codepoint() == b'W'.to_uint() else {
    fail("expected pending wrap to move to the next row before printing")
  }

  let insert_grid = @screen.ScreenGridState::new(1, 4)
  let insert_cursor = @screen.TerminalCursorState::new(1, 4)
  grid_fill_ascii(insert_grid, 0, [b'A', b'B', b'C', b'D'])
  insert_cursor.x = 1
  insert_grid.print(
    insert_cursor,
    b'X'.to_uint(),
    1,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    true,
  )
  guard grid_expect_cell(insert_grid, 0, 1).codepoint() == b'X'.to_uint() &&
    grid_expect_cell(insert_grid, 0, 2).codepoint() == b'B'.to_uint() &&
    grid_expect_cell(insert_grid, 0, 3).codepoint() == b'C'.to_uint() else {
    fail("expected insert-mode print to shift existing cells")
  }

  let no_wrap_grid = @screen.ScreenGridState::new(1, 4)
  let no_wrap_cursor = @screen.TerminalCursorState::new(1, 4)
  no_wrap_cursor.x = 3
  no_wrap_grid.print(
    no_wrap_cursor,
    0x4E2DU,
    2,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    false,
    false,
  )
  guard grid_expect_cell(no_wrap_grid, 0, 3).is_empty() else {
    fail("expected wide print at edge to no-op without wraparound")
  }

  let partial_grid = @screen.ScreenGridState::new(2, 4)
  let partial_cursor = @screen.TerminalCursorState::new(2, 4)
  partial_cursor.right_margin = 1
  partial_cursor.x = 1
  partial_grid.print(
    partial_cursor,
    0x4E2DU,
    2,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard grid_expect_cell(partial_grid, 0, 1).wide() == Narrow &&
    grid_expect_cell(partial_grid, 0, 1).codepoint() == 0U &&
    grid_expect_cell(partial_grid, 1, 0).wide() == Wide else {
    fail(
      "expected partial-margin wrap to use a narrow clear instead of spacer head",
    )
  }

  let default_width_grid = @screen.ScreenGridState::new(1, 2)
  let default_width_cursor = @screen.TerminalCursorState::new(1, 2)
  default_width_grid.print(
    default_width_cursor,
    b'Q'.to_uint(),
    3,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard grid_expect_cell(default_width_grid, 0, 0).is_empty() else {
    fail("expected unsupported widths to no-op")
  }
}

///|
test "screen grid/insert delete and erase chars preserve backgrounds and protection" {
  let grid = @screen.ScreenGridState::new(2, 5)
  let cursor = @screen.TerminalCursorState::new(2, 5)
  let mut bg_style = @screen.CellStyle::new()
  bg_style = bg_style.apply_attribute(Color256Bg(3))

  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  cursor.x = 1
  grid.insert_blanks(cursor, bg_style, 1)
  guard grid_expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() &&
    grid_cell_style(grid, 0, 1).bg_color().palette_index() == Some(3) &&
    grid_expect_cell(grid, 0, 2).codepoint() == b'B'.to_uint() &&
    grid_expect_cell(grid, 0, 4).codepoint() == b'D'.to_uint() &&
    !cursor.pending_wrap() else {
    fail("expected insert blanks to shift cells and preserve background")
  }

  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  grid.replace_row(
    0,
    grid.row_state(0).with_wrap(true),
    grid.row_cells(0),
    grid.row_link_ids(0),
  )
  grid.replace_row(
    1,
    grid.row_state(1).with_wrap_continuation(true),
    grid.row_cells(1),
    grid.row_link_ids(1),
  )
  cursor.x = 1
  grid.delete_chars(cursor, @screen.CellStyle::new(), 2)
  guard grid_expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() &&
    grid_expect_cell(grid, 0, 1).codepoint() == b'D'.to_uint() &&
    grid_expect_cell(grid, 0, 2).codepoint() == b'E'.to_uint() &&
    grid_expect_cell(grid, 0, 3).is_empty() &&
    !grid_expect_row(grid, 0).wrap() &&
    !grid_expect_row(grid, 1).wrap_continuation() else {
    fail("expected delete chars to shift left and reset wrap markers")
  }

  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  grid_set_cell(grid, 0, 1, grid_expect_cell(grid, 0, 1).with_protected(true))
  cursor.x = 1
  grid.erase_chars(cursor, bg_style, Iso, 2)
  guard grid_expect_cell(grid, 0, 1).codepoint() == b'B'.to_uint() &&
    grid_cell_style(grid, 0, 2).bg_color().palette_index() == Some(3) else {
    fail("expected erase chars to respect iso protection")
  }
}

///|
test "screen grid/char editing edge branches" {
  let grid = @screen.ScreenGridState::new(1, 5)
  let cursor = @screen.TerminalCursorState::new(1, 5)
  let mut style = @screen.CellStyle::new()
  style = style.apply_attribute(Color256Bg(5))

  cursor.pending_wrap = true
  grid.insert_blanks(cursor, style, 0)
  guard cursor.pending_wrap() == false else {
    fail("expected insert blanks zero count to still clear pending wrap")
  }

  cursor.left_margin = 1
  cursor.right_margin = 3
  cursor.x = 0
  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  grid.insert_blanks(cursor, style, 1)
  guard grid_expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected insert blanks outside margins to no-op")
  }

  grid.write_cell(
    0,
    0,
    b'W'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(
    0,
    1,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(
    0,
    3,
    b'Z'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(
    0,
    4,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  cursor.x = 1
  cursor.left_margin = 0
  cursor.right_margin = 3
  grid.insert_blanks(cursor, style, 1)
  guard grid_cell_style(grid, 0, 0).bg_color().palette_index() == Some(5) &&
    grid_cell_style(grid, 0, 1).bg_color().palette_index() == Some(5) &&
    grid_cell_style(grid, 0, 4).bg_color().palette_index() == Some(5) else {
    fail(
      "expected insert blanks to clear spacer-tail and right-edge wide boundaries",
    )
  }

  let end_grid = @screen.ScreenGridState::new(1, 5)
  let end_cursor = @screen.TerminalCursorState::new(1, 5)
  grid_fill_ascii(end_grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  end_grid.write_cell(
    0,
    3,
    b'Q'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  end_grid.write_cell(
    0,
    4,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  end_cursor.x = 1
  end_grid.insert_blanks(end_cursor, style, 1)
  guard grid_cell_style(end_grid, 0, 4).bg_color().palette_index() == Some(5) else {
    fail("expected insert blanks to clear a wide cell at the shift end")
  }

  grid.delete_chars(cursor, style, 0)
  guard grid_cell_style(grid, 0, 0).bg_color().palette_index() == Some(5) else {
    fail("expected delete chars zero count to no-op")
  }
  cursor.x = 4
  cursor.left_margin = 0
  cursor.right_margin = 3
  grid.delete_chars(cursor, style, 1)
  guard grid_cell_style(grid, 0, 4).bg_color().palette_index() == Some(5) else {
    fail("expected delete chars outside margins to no-op")
  }

  let erase_grid = @screen.ScreenGridState::new(1, 4)
  let erase_cursor = @screen.TerminalCursorState::new(1, 4)
  grid_fill_ascii(erase_grid, 0, [b'A', b'B', b'C', b'D'])
  erase_grid.write_cell(
    0,
    1,
    b'W'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  erase_cursor.x = 1
  erase_grid.erase_chars(erase_cursor, style, Off, 0)
  guard grid_cell_style(erase_grid, 0, 1).bg_color().palette_index() == Some(5) &&
    grid_cell_style(erase_grid, 0, 2).bg_color().palette_index() == Some(5) else {
    fail("expected erase chars to extend over wide tails")
  }
}

///|
test "screen grid/erase line and display modes" {
  let right_grid = @screen.ScreenGridState::new(2, 4)
  let right_cursor = @screen.TerminalCursorState::new(2, 4)
  let mut bg_style = @screen.CellStyle::new()
  bg_style = bg_style.apply_attribute(Color256Bg(4))
  right_grid.write_cell(
    0,
    0,
    b'W'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  right_grid.write_cell(
    0,
    1,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  right_grid.write_cell(
    0,
    2,
    b'X'.to_uint(),
    Narrow,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  right_grid.recompute_row_flags(0)
  right_cursor.x = 1
  right_grid.erase_line(right_cursor, bg_style, Right, Off, false)
  guard grid_cell_style(right_grid, 0, 0).bg_color().palette_index() == Some(4) &&
    grid_cell_style(right_grid, 0, 1).bg_color().palette_index() == Some(4) &&
    grid_cell_style(right_grid, 0, 2).bg_color().palette_index() == Some(4) else {
    fail("expected erase line right to clear from spacer tail boundary")
  }

  let left_grid = @screen.ScreenGridState::new(1, 4)
  let left_cursor = @screen.TerminalCursorState::new(1, 4)
  grid_fill_ascii(left_grid, 0, [b'A', b'B', b'C', b'D'])
  left_grid.write_cell(
    0,
    1,
    b'W'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  left_grid.write_cell(
    0,
    2,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  left_cursor.x = 1
  left_grid.erase_line(left_cursor, @screen.CellStyle::new(), Left, Off, false)
  guard grid_expect_cell(left_grid, 0, 0).is_empty() &&
    grid_expect_cell(left_grid, 0, 1).is_empty() &&
    grid_expect_cell(left_grid, 0, 2).is_empty() &&
    grid_expect_cell(left_grid, 0, 3).codepoint() == b'D'.to_uint() else {
    fail("expected erase line left to clear wide tails")
  }

  let complete_grid = @screen.ScreenGridState::new(2, 3)
  let complete_cursor = @screen.TerminalCursorState::new(2, 3)
  grid_fill_ascii(complete_grid, 0, [b'A', b'B', b'C'])
  grid_fill_ascii(complete_grid, 1, [b'D', b'E', b'F'])
  complete_grid.set_row_semantic_prompt(1, Prompt)
  complete_grid.erase_display(
    complete_cursor,
    @screen.CellStyle::new(),
    Complete,
    Off,
    false,
  )
  guard grid_expect_cell(complete_grid, 0, 0).is_empty() &&
    grid_expect_cell(complete_grid, 1, 2).is_empty() &&
    grid_expect_row(complete_grid, 1).semantic_prompt() == None else {
    fail("expected erase display complete to reset full rows")
  }

  let above_grid = @screen.ScreenGridState::new(3, 3)
  let above_cursor = @screen.TerminalCursorState::new(3, 3)
  grid_fill_ascii(above_grid, 0, [b'A', b'B', b'C'])
  grid_fill_ascii(above_grid, 1, [b'D', b'E', b'F'])
  grid_fill_ascii(above_grid, 2, [b'G', b'H', b'I'])
  grid_set_cell(
    above_grid,
    0,
    0,
    grid_expect_cell(above_grid, 0, 0).with_protected(true),
  )
  above_cursor.y = 1
  above_cursor.x = 1
  above_grid.erase_display(above_cursor, bg_style, Above, Iso, false)
  guard grid_expect_cell(above_grid, 0, 0).codepoint() == b'A'.to_uint() &&
    grid_cell_style(above_grid, 0, 1).bg_color().palette_index() == Some(4) &&
    grid_cell_style(above_grid, 1, 0).bg_color().palette_index() == Some(4) else {
    fail("expected erase display above to respect protection")
  }

  let scroll_grid = @screen.ScreenGridState::new(1, 3)
  let scroll_cursor = @screen.TerminalCursorState::new(1, 3)
  grid_fill_ascii(scroll_grid, 0, [b'X', b'Y', b'Z'])
  scroll_grid.erase_display(
    scroll_cursor,
    @screen.CellStyle::new(),
    ScrollComplete,
    Off,
    false,
  )
  guard grid_expect_cell(scroll_grid, 0, 0).is_empty() else {
    fail("expected scroll complete to fall back to complete clear")
  }

  let line_complete_grid = @screen.ScreenGridState::new(1, 3)
  let line_complete_cursor = @screen.TerminalCursorState::new(1, 3)
  grid_fill_ascii(line_complete_grid, 0, [b'Q', b'R', b'S'])
  line_complete_grid.erase_line(
    line_complete_cursor,
    @screen.CellStyle::new(),
    Complete,
    Off,
    false,
  )
  guard grid_expect_cell(line_complete_grid, 0, 0).is_empty() &&
    grid_expect_cell(line_complete_grid, 0, 2).is_empty() else {
    fail("expected erase line complete to clear the whole line")
  }

  let below_grid = @screen.ScreenGridState::new(2, 3)
  let below_cursor = @screen.TerminalCursorState::new(2, 3)
  grid_fill_ascii(below_grid, 0, [b'A', b'B', b'C'])
  grid_fill_ascii(below_grid, 1, [b'D', b'E', b'F'])
  below_cursor.x = 1
  below_grid.erase_display(below_cursor, bg_style, Below, Off, false)
  guard grid_cell_style(below_grid, 0, 1).bg_color().palette_index() == Some(4) &&
    grid_cell_style(below_grid, 1, 0).bg_color().palette_index() == Some(4) else {
    fail("expected erase display below to clear current-right and rows below")
  }
}

///|
test "screen grid/line shifts scroll and partial regions" {
  let grid = @screen.ScreenGridState::new(4, 4)
  let cursor = @screen.TerminalCursorState::new(4, 4)
  grid_fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  grid_fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  grid_fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  grid_fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])

  cursor.y = 1
  grid.insert_lines(cursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(grid, 1, 0).is_empty() &&
    grid_expect_cell(grid, 2, 0).codepoint() == b'B'.to_uint() &&
    grid_expect_cell(grid, 3, 0).codepoint() == b'C'.to_uint() &&
    cursor.x() == 0 else {
    fail("expected insert lines to shift rows down")
  }

  grid_fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  grid_fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  grid_fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  grid_fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])
  cursor.y = 1
  grid.delete_lines(cursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(grid, 1, 0).codepoint() == b'C'.to_uint() &&
    grid_expect_cell(grid, 2, 0).codepoint() == b'D'.to_uint() &&
    grid_expect_cell(grid, 3, 0).is_empty() else {
    fail("expected delete lines to shift rows up")
  }

  grid_fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  grid_fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  grid_fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  grid_fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])
  cursor.x = 2
  cursor.y = 2
  cursor.pending_wrap = true
  grid.scroll_down(cursor, @screen.CellStyle::new(), 1)
  guard cursor.x() == 2 &&
    cursor.y() == 2 &&
    cursor.pending_wrap() &&
    grid_expect_cell(grid, 0, 0).is_empty() &&
    grid_expect_cell(grid, 1, 0).codepoint() == b'A'.to_uint() else {
    fail("expected scroll down to preserve cursor and insert at top margin")
  }

  grid_fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  grid_fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  grid_fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  grid_fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])
  cursor.x = 3
  cursor.y = 3
  cursor.pending_wrap = true
  grid.scroll_up(cursor, @screen.CellStyle::new(), 1)
  guard cursor.x() == 3 &&
    cursor.y() == 3 &&
    cursor.pending_wrap() &&
    grid_expect_cell(grid, 0, 0).codepoint() == b'B'.to_uint() &&
    grid_expect_cell(grid, 3, 0).is_empty() else {
    fail("expected scroll up to preserve cursor and delete from top margin")
  }

  let partial = @screen.ScreenGridState::new(3, 4)
  let pcursor = @screen.TerminalCursorState::new(3, 4)
  grid_fill_ascii(partial, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(partial, 1, [b'E', b'F', b'G', b'H'])
  grid_fill_ascii(partial, 2, [b'I', b'J', b'K', b'L'])

  partial.insert_lines(pcursor, @screen.CellStyle::new(), 0)
  partial.delete_lines(pcursor, @screen.CellStyle::new(), 0)
  guard grid_expect_cell(partial, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected zero-count line edits to no-op")
  }

  pcursor.x = 3
  pcursor.left_margin = 0
  pcursor.right_margin = 2
  pcursor.y = 0
  partial.insert_lines(pcursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(partial, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected insert lines outside region to no-op")
  }
  partial.delete_lines(pcursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(partial, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected delete lines outside region to no-op")
  }

  grid_fill_ascii(partial, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(partial, 1, [b'E', b'F', b'G', b'H'])
  grid_fill_ascii(partial, 2, [b'I', b'J', b'K', b'L'])
  pcursor.top_margin = 1
  pcursor.bottom_margin = 2
  pcursor.left_margin = 1
  pcursor.right_margin = 2
  partial.scroll_down(pcursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(partial, 1, 1).is_empty() &&
    grid_expect_cell(partial, 2, 1).codepoint() == b'F'.to_uint() else {
    fail("expected partial scroll down to use region copies")
  }

  grid_fill_ascii(partial, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(partial, 1, [b'E', b'F', b'G', b'H'])
  grid_fill_ascii(partial, 2, [b'I', b'J', b'K', b'L'])
  pcursor.top_margin = 0
  pcursor.bottom_margin = 2
  pcursor.left_margin = 1
  pcursor.right_margin = 2
  partial.scroll_up(pcursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(partial, 0, 1).codepoint() == b'F'.to_uint() &&
    grid_expect_cell(partial, 2, 1).is_empty() else {
    fail("expected partial scroll up to use region copies")
  }

  let bottom_grid = @screen.ScreenGridState::new(2, 3)
  let bottom_cursor = @screen.TerminalCursorState::new(2, 3)
  grid_fill_ascii(bottom_grid, 0, [b'A', b'B', b'C'])
  grid_fill_ascii(bottom_grid, 1, [b'D', b'E', b'F'])
  bottom_cursor.y = 1
  bottom_grid.index(bottom_cursor, @screen.CellStyle::new())
  guard grid_expect_cell(bottom_grid, 0, 0).codepoint() == b'D'.to_uint() &&
    grid_expect_cell(bottom_grid, 1, 0).is_empty() else {
    fail("expected index at bottom margin to scroll up")
  }
}

///|
test "screen grid/full-width scroll down moves survivors and blanks the top" {
  let grid = @screen.ScreenGridState::new(3, 4)
  let cursor = @screen.TerminalCursorState::new(3, 4)
  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  grid_fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.scroll_down(cursor, @screen.CellStyle::new(), 1)
  guard grid_expect_cell(grid, 0, 0).is_empty() &&
    grid_expect_cell(grid, 1, 0).codepoint() == b'A'.to_uint() &&
    grid_expect_cell(grid, 2, 0).codepoint() == b'E'.to_uint() else {
    fail("expected full-width scroll down to blank the top and slide survivors")
  }

  // count == region height blanks every row.
  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  grid_fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.scroll_down(cursor, @screen.CellStyle::new(), 3)
  guard grid_expect_cell(grid, 0, 0).is_empty() &&
    grid_expect_cell(grid, 1, 0).is_empty() &&
    grid_expect_cell(grid, 2, 0).is_empty() else {
    fail("expected a full-height scroll down to blank every row")
  }
}

///|
test "screen grid/full-width scrolls clear orphaned trailing spacer heads" {
  let style = @screen.CellStyle::new()
  let down = @screen.ScreenGridState::new(3, 4)
  let down_cursor = @screen.TerminalCursorState::new(3, 4)
  grid_fill_ascii(down, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(down, 1, [b'E', b'F', b'G', b'H'])
  down.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  down.scroll_down(down_cursor, style, 1)
  guard grid_expect_cell(down, 2, 0).codepoint() == b'E'.to_uint() &&
    grid_expect_cell(down, 2, 3).is_empty() else {
    fail("expected scroll down to clear a detached trailing spacer head")
  }

  let up = @screen.ScreenGridState::new(3, 4)
  let up_cursor = @screen.TerminalCursorState::new(3, 4)
  grid_fill_ascii(up, 1, [b'E', b'F', b'G', b'H'])
  grid_fill_ascii(up, 2, [b'I', b'J', b'K', b'L'])
  up.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  up.scroll_up(up_cursor, style, 1)
  guard grid_expect_cell(up, 0, 0).codepoint() == b'E'.to_uint() &&
    grid_expect_cell(up, 0, 3).is_empty() else {
    fail("expected scroll up to clear a detached trailing spacer head")
  }
}

///|
test "screen grid/recompute row flags sees grapheme styling and hyperlinks" {
  let grid = @screen.ScreenGridState::new(1, 3)
  let mut style = @screen.CellStyle::new()
  style = style.apply_attribute(Bold)
  let cell = grid_expect_cell(grid, 0, 0)
    .with_codepoint(b'G'.to_uint(), true)
    .with_style_id(grid.style_table.intern(style))
    .with_hyperlink_present(true)
  grid_set_cell(grid, 0, 0, cell)
  grid.recompute_row_flags(0)
  let row = grid_expect_row(grid, 0)
  guard row.grapheme() && row.styled() && row.hyperlink() else {
    fail("expected recompute row flags to notice graphemes, styles, and links")
  }
}

///|
test "screen grid/cell_hyperlink gates on the presence bit after an unlinked overwrite" {
  let grid = @screen.ScreenGridState::new(1, 3)
  let link = @screen.CellHyperlink::implicit("https://example.com", 1)
  grid.write_cell(
    0,
    0,
    b'A'.to_uint(),
    Narrow,
    @screen.CellStyle::new(),
    false,
    Output,
    Some(link),
  )
  guard grid_cell_hyperlink(grid, 0, 0) == Some(link) else {
    fail("expected the linked cell to resolve its hyperlink")
  }
  grid.write_cell(
    0,
    0,
    b'B'.to_uint(),
    Narrow,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  guard !grid_expect_cell(grid, 0, 0).has_hyperlink() &&
    grid_cell_hyperlink(grid, 0, 0) == None else {
    fail("expected an unlinked overwrite to drop the stale hyperlink")
  }
}

///|
test "screen grid/print cell clears prior wide and spacer forms" {
  let grid = @screen.ScreenGridState::new(2, 4)
  let cursor = @screen.TerminalCursorState::new(2, 4)
  let mut style = @screen.CellStyle::new()
  style = style.apply_attribute(Color256Bg(8))

  grid.write_cell(
    0,
    3,
    0U,
    SpacerHead,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  cursor.y = 1
  cursor.x = 1
  grid.write_cell(
    1,
    1,
    b'W'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(
    1,
    2,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid_print_narrow(grid, cursor, b'N'.to_uint(), style, None)
  guard grid_expect_cell(grid, 1, 1).codepoint() == b'N'.to_uint() &&
    grid_cell_style(grid, 1, 2).bg_color().palette_index() == Some(8) &&
    grid_cell_style(grid, 0, 3).bg_color().palette_index() == Some(8) else {
    fail(
      "expected print cell to clear prior wide cells and previous spacer heads",
    )
  }

  grid.write_cell(
    0,
    3,
    0U,
    SpacerHead,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(
    1,
    0,
    b'W'.to_uint(),
    Wide,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(
    1,
    1,
    0U,
    SpacerTail,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  cursor.x = 1
  grid_print_narrow(grid, cursor, b'S'.to_uint(), style, None)
  guard grid_cell_style(grid, 1, 0).bg_color().palette_index() == Some(8) &&
    grid_expect_cell(grid, 1, 1).codepoint() == b'S'.to_uint() &&
    grid_cell_style(grid, 0, 3).bg_color().palette_index() == Some(8) else {
    fail(
      "expected print cell to clear prior spacer tails and previous spacer heads",
    )
  }

  grid.write_cell(
    1,
    1,
    0U,
    SpacerHead,
    @screen.CellStyle::new(),
    false,
    Output,
    None,
  )
  grid_print_narrow(grid, cursor, b'H'.to_uint(), style, None)
  guard grid_expect_cell(grid, 1, 1).codepoint() == b'H'.to_uint() else {
    fail("expected print cell to overwrite prior spacer heads")
  }
}

///|
test "screen grid/print overwrite rescans lost row metadata" {
  let grid = @screen.ScreenGridState::new(1, 3)
  let cursor = @screen.TerminalCursorState::new(1, 3)
  let plain = @screen.CellStyle::new()
  let bold = plain.apply_attribute(Bold)
  let link = @screen.CellHyperlink::implicit("https://example.com", 1)

  grid_print_narrow(grid, cursor, b'A'.to_uint(), bold, None)
  cursor.x = 1
  grid_print_narrow(grid, cursor, b'B'.to_uint(), bold, None)
  cursor.x = 0
  grid_print_narrow(grid, cursor, b'C'.to_uint(), plain, None)
  guard grid_expect_row(grid, 0).styled() else {
    fail("expected the other styled cell to keep the row styled")
  }
  cursor.x = 1
  grid_print_narrow(grid, cursor, b'D'.to_uint(), plain, None)
  guard !grid_expect_row(grid, 0).styled() else {
    fail("expected overwriting the last styled cell to clear the row flag")
  }

  cursor.x = 0
  grid_print_narrow(grid, cursor, b'E'.to_uint(), plain, Some(link))
  cursor.x = 1
  grid_print_narrow(grid, cursor, b'F'.to_uint(), plain, Some(link))
  cursor.x = 0
  grid_print_narrow(grid, cursor, b'G'.to_uint(), plain, None)
  guard grid_expect_row(grid, 0).hyperlink() &&
    grid_cell_hyperlink(grid, 0, 0) == None &&
    grid_cell_hyperlink(grid, 0, 1) == Some(link) else {
    fail("expected the other linked cell to retain the row link flag")
  }
  cursor.x = 1
  grid_print_narrow(grid, cursor, b'H'.to_uint(), plain, None)
  guard !grid_expect_row(grid, 0).hyperlink() else {
    fail("expected overwriting the final link to clear the row flag")
  }

  cursor.x = 1
  grid.append_grapheme(cursor, 0x301U)
  cursor.x = 2
  grid.append_grapheme(cursor, 0x301U)
  cursor.x = 0
  grid_print_narrow(grid, cursor, b'I'.to_uint(), plain, None)
  guard grid_expect_row(grid, 0).grapheme() &&
    !grid_expect_cell(grid, 0, 0).has_grapheme() &&
    grid_expect_cell(grid, 0, 1).has_grapheme() else {
    fail("expected the other grapheme cell to keep the row flag")
  }
  cursor.x = 1
  grid_print_narrow(grid, cursor, b'J'.to_uint(), plain, None)
  guard !grid_expect_row(grid, 0).grapheme() && grid_expect_row(grid, 0).dirty() else {
    fail(
      "expected the final grapheme overwrite to clear its flag and stay dirty",
    )
  }
}

///|
test "screen grid/decaln and full reset" {
  let grid = @screen.ScreenGridState::new(2, 3)
  let mut fill_style = @screen.CellStyle::new()
  fill_style = fill_style.apply_attribute(Color8Fg(Red))
  fill_style = fill_style.apply_attribute(Color256Bg(2))

  grid.decaln(fill_style)
  guard grid_expect_cell(grid, 0, 0).codepoint() == b'E'.to_uint() &&
    grid_expect_cell(grid, 1, 2).codepoint() == b'E'.to_uint() &&
    grid_cell_style(grid, 0, 0).fg_color().palette_index() ==
    Some(@color.Name::Red.code()) &&
    grid_cell_style(grid, 0, 0).bg_color().palette_index() == Some(2) &&
    grid_expect_row(grid, 0).dirty() &&
    grid_expect_row(grid, 1).dirty() else {
    fail("expected decaln fill")
  }

  grid.full_reset()
  guard grid_expect_cell(grid, 0, 0).is_empty() &&
    grid_expect_cell(grid, 1, 2).is_empty() &&
    !grid_expect_row(grid, 0).dirty() &&
    !grid_expect_row(grid, 1).dirty() else {
    fail("expected full reset to clear screen state")
  }
}

///|
test "screen grid/colored erase keeps full-row flags in sync with cells" {
  let bg_only = @screen.CellStyle::new().with_bg_color(
    @screen.StyleColor::palette(4),
  )
  let style = bg_only.apply_attribute(Bold).apply_attribute(Color256Fg(3))

  // Full-row clear via erase_display(Above) on row 1 clears row 0 completely
  // while leaving row 2 untouched.
  let grid = @screen.ScreenGridState::new(3, 4)
  let cursor = @screen.TerminalCursorState::new(3, 4)
  grid_fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  grid_fill_ascii(grid, 1, [b'M', b'N', b'O', b'P'])
  grid_fill_ascii(grid, 2, [b'W', b'X', b'Y', b'Z'])
  grid.replace_row(
    0,
    grid
    .row_state(0)
    .with_wrap(true)
    .with_wrap_continuation(true)
    .with_semantic_prompt(Prompt),
    grid.row_cells(0),
    grid.row_link_ids(0),
  )
  let neighbor = grid.row_cells(2).copy()
  let neighbor_desc = grid.row_state(2)
  cursor.y = 1
  cursor.x = 0
  grid.erase_display(cursor, style, Above, Off, false)
  for col in 0..<4 {
    let cell = grid_expect_cell(grid, 0, col.to_uint16())
    guard cell.codepoint() == 0U &&
      cell.has_styling() &&
      !cell.is_protected() &&
      !cell.has_hyperlink() &&
      !cell.has_grapheme() &&
      grid_cell_style(grid, 0, col) == bg_only else {
      fail("expected every cleared cell to retain only the erase background")
    }
    assert_eq(grid.row_cells(2)[col], neighbor[col])
  }
  assert_eq(grid.row_state(2), neighbor_desc)
  assert_eq(
    grid_expect_row(grid, 0),
    @screen.PageRowState::new().with_styled(true).with_dirty(true),
  )
  guard grid_expect_row(grid, 0).managed_memory() else {
    fail("clear_full_row left row flags out of sync with colored blanks")
  }

  // Full-width scroll whose scrolled-in rows use a colored erase background.
  let scrolled = @screen.ScreenGridState::new(2, 4)
  let scrolled_cursor = @screen.TerminalCursorState::new(2, 4)
  scrolled.scroll_up(scrolled_cursor, style, 2)
  guard grid_expect_cell(scrolled, 0, 0).has_styling() &&
    grid_expect_cell(scrolled, 1, 0).has_styling() else {
    fail("expected scrolled-in colored blank to report has_styling")
  }
  guard grid_expect_row(scrolled, 0).styled() &&
    grid_expect_row(scrolled, 0).managed_memory() &&
    grid_expect_row(scrolled, 1).styled() &&
    grid_expect_row(scrolled, 1).managed_memory() else {
    fail("full-width scroll left row flags out of sync with colored blanks")
  }
}

///|
test "screen grid/decaln keeps styled flag in sync with styled fill" {
  let style = @screen.CellStyle::new().with_bg_color(
    @screen.StyleColor::palette(4),
  )
  let grid = @screen.ScreenGridState::new(2, 4)
  grid.decaln(style)
  guard grid_expect_cell(grid, 0, 0).has_styling() else {
    fail("expected styled DECALN cell to report has_styling")
  }
  guard grid_expect_row(grid, 0).styled() &&
    grid_expect_row(grid, 0).managed_memory() else {
    fail("decaln left row flags out of sync with its styled cells")
  }
}

///|
test "screen grid/empty shared row erase does not intern a background" {
  let styles = @screen.StyleTable::new()
  let grid = @screen.ScreenGridState::from_shared_storage(
    1,
    0,
    FixedArray::make(1, @screen.PageRowState::new().with_wrap(true)),
    FixedArray::make(1, FixedArray::make(0, @screen.PageCellState::new())),
    FixedArray::make(1, None),
    styles,
    @screen.HyperlinkTable::new(),
    @screen.GraphemeTable::new(),
  )
  let cursor = @screen.TerminalCursorState::new(1, 1)
  let count = styles.len()
  let colored = @screen.CellStyle::new().with_bg_color(
    @screen.StyleColor::palette(6),
  )
  grid.erase_display(cursor, colored, Complete, Off, false)
  assert_eq(styles.len(), count)
  assert_eq(grid.row_cells(0).length(), 0)
  assert_eq(
    grid.row_state(0),
    @screen.PageRowState::new().with_styled(true).with_dirty(true),
  )
  grid.erase_display(cursor, @screen.CellStyle::new(), Complete, Off, false)
  assert_eq(styles.len(), count)
  assert_eq(grid.row_state(0), @screen.PageRowState::new().with_dirty(true))
}

///|
test "screen grid/full row erase preserves extra backing cells" {
  let sentinel = @screen.PageCellState::init(b'S'.to_uint())
  let background = @screen.CellStyle::new().with_bg_color(
    @screen.StyleColor::palette(5),
  )
  for width in [1, 7, 8, 9, 15, 16, 17, 80, 81, 65535] {
    let backing = FixedArray::make(width + 2, sentinel)
    let styles = @screen.StyleTable::new()
    let grid = @screen.ScreenGridState::from_shared_storage(
      1,
      width.to_uint16(),
      FixedArray::make(1, @screen.PageRowState::new().with_wrap(true)),
      FixedArray::make(1, backing),
      FixedArray::make(1, None),
      styles,
      @screen.HyperlinkTable::new(),
      @screen.GraphemeTable::new(),
    )
    let cursor = @screen.TerminalCursorState::new(1, width.to_uint16())
    grid.erase_display(cursor, background, Complete, Off, false)
    for col in 0..<width {
      assert_eq(backing[col].codepoint(), 0U)
      assert_eq(styles.get(backing[col].style_id()), background)
    }
    assert_eq(backing[width], sentinel)
    assert_eq(backing[width + 1], sentinel)
    assert_eq(
      grid.row_state(0),
      @screen.PageRowState::new().with_styled(true).with_dirty(true),
    )
  }
}

///|
test "panic screen grid/full row erase rejects a short backing buffer" {
  let grid = @screen.ScreenGridState::from_shared_storage(
    1,
    2,
    FixedArray::make(1, @screen.PageRowState::new()),
    FixedArray::make(1, FixedArray::make(1, @screen.PageCellState::new())),
    FixedArray::make(1, None),
    @screen.StyleTable::new(),
    @screen.HyperlinkTable::new(),
    @screen.GraphemeTable::new(),
  )
  grid.erase_display(
    @screen.TerminalCursorState::new(1, 2),
    @screen.CellStyle::new().with_bg_color(@screen.StyleColor::palette(7)),
    Complete,
    Off,
    false,
  )
}

///|
test "panic screen grid/full row erase rejects empty backing for positive width" {
  let grid = @screen.ScreenGridState::from_shared_storage(
    1,
    1,
    FixedArray::make(1, @screen.PageRowState::new()),
    FixedArray::make(1, FixedArray::make(0, @screen.PageCellState::new())),
    FixedArray::make(1, None),
    @screen.StyleTable::new(),
    @screen.HyperlinkTable::new(),
    @screen.GraphemeTable::new(),
  )
  grid.erase_display(
    @screen.TerminalCursorState::new(1, 1),
    @screen.CellStyle::new(),
    Complete,
    Off,
    false,
  )
}
