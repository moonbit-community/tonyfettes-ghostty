///|
fn expect_row(grid : ScreenGridState, row : CellCountInt) -> PageRowState {
  grid.row(row).unwrap()
}

///|
fn ScreenGridState::print_cell(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
  wide : PageCellWide,
  style : CellStyle,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  hyperlink : CellHyperlink?,
) -> Unit {
  let link_id = if hyperlink is Some(_) {
    self.hyperlink_table.intern(hyperlink)
  } else {
    no_hyperlink_id
  }
  let has_link = !link_id.is_none()
  let style_id = self.intern_style_fast(style)
  let has_styled = !style_id.is_default()
  self.print_cell_with_ids(
    cursor,
    codepoint,
    wide,
    style,
    style_id,
    has_styled,
    protected_flag,
    semantic_content,
    None,
    link_id,
    has_link,
  )
}

///|
// Resolve the style of the cell at (row, col) through the shared table — the
// grid-method counterpart to the old `cell.style()`, since the cell now holds
// only a `StyleId`.
fn ScreenGridState::cell_style(
  self : ScreenGridState,
  row : Int32,
  col : Int32,
) -> CellStyle {
  self.style_table.get(self.row_cells(row)[col].style_id())
}

///|
// Resolve the hyperlink of the cell at (row, col): presence is the cell's flag
// bit (the source of truth); the id lives in the grid's per-row `link_ids` side
// array, which is read only when the bit is set (dead entries linger under cells
// that were unlinked without scrubbing the array).
fn ScreenGridState::cell_hyperlink(
  self : ScreenGridState,
  row : Int32,
  col : Int32,
) -> CellHyperlink? {
  if self.row_cells(row)[col].has_hyperlink() {
    self.hyperlink_table.get(self.link_id_at(row, col))
  } else {
    None
  }
}

///|
fn ScreenGridState::cell(
  self : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> PageCellState? {
  let row_idx = row.to_int()
  let col_idx = col.to_int()
  if row_idx < 0 ||
    row_idx >= self.rows.to_int() ||
    col_idx < 0 ||
    col_idx >= self.cols.to_int() {
    None
  } else {
    Some(self.row_cells(row_idx)[col_idx])
  }
}

///|
fn expect_cell(
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> PageCellState {
  grid.cell(row, col).unwrap()
}

///|
// Cells are immutable values, so a test that wants to tweak one writes the new
// value back into the grid slot directly.
fn set_test_cell(
  grid : ScreenGridState,
  row : Int32,
  col : Int32,
  cell : PageCellState,
) -> Unit {
  grid.row_cells(row)[col] = cell
}

///|
fn fill_ascii(grid : ScreenGridState, row : Int32, chars : Array[Byte]) -> Unit {
  for i in 0..<chars.length() {
    grid.write_cell(
      row,
      i,
      chars[i].to_uint(),
      Narrow,
      CellStyle::new(),
      false,
      Output,
      None,
    )
  }
  grid.recompute_row_flags(row)
}

///|
test "screen grid/new clamps zero dimensions and accessors" {
  let grid = ScreenGridState::new(0, 0)
  guard grid.rows == 1 && grid.cols == 1 else {
    fail("expected zero dimensions to clamp to one")
  }

  let row = expect_row(grid, 0)
  guard !row.wrap() && row.semantic_prompt() == None else {
    fail("expected default row")
  }

  let cell = expect_cell(grid, 0, 0)
  guard cell.codepoint() == 0U && cell.wide() == Narrow && cell.is_empty() else {
    fail("expected default cell")
  }

  guard grid.row(1) == None && grid.cell(0, 1) == None else {
    fail("expected out of bounds access to return none")
  }
}

///|
test "screen grid/print stores metadata and repeat clamps zero count" {
  let grid = ScreenGridState::new(2, 5)
  let cursor = TerminalCursorState::new(2, 5)
  let mut style = CellStyle::new()
  style = style.apply_attribute(Bold)
  style = style.apply_attribute(Color256Bg(7))
  let hyperlink = CellHyperlink::explicit("https://example.com", "link")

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

  let cell = expect_cell(grid, 0, 0)
  guard cell.codepoint() == b'A'.to_uint() &&
    grid.cell_style(0, 0).bold() &&
    cell.is_protected() &&
    grid.cell_hyperlink(0, 0) == Some(hyperlink) &&
    cell.semantic_content() == Prompt else {
    fail("expected printed cell metadata")
  }

  let row = expect_row(grid, 0)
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

  guard expect_cell(grid, 0, 1).codepoint() == b'B'.to_uint() &&
    cursor.x() == 2 &&
    cursor.y() == 0 else {
    fail("expected repeat with zero count to print once")
  }
}

///|
test "screen grid/print wide wrap and one-column fallback" {
  let grid = ScreenGridState::new(2, 4)
  let cursor = TerminalCursorState::new(2, 4)
  cursor.x = 3

  grid.print(
    cursor,
    0x4E2DU,
    2,
    CellStyle::new(),
    false,
    Prompt,
    Prompt,
    None,
    true,
    false,
  )

  guard expect_row(grid, 0).wrap() && expect_row(grid, 1).wrap_continuation() else {
    fail("expected wide print to mark wrap and continuation")
  }
  guard expect_cell(grid, 0, 3).wide() == SpacerHead &&
    expect_cell(grid, 1, 0).wide() == Wide &&
    expect_cell(grid, 1, 1).wide() == SpacerTail &&
    cursor.x() == 2 &&
    cursor.y() == 1 else {
    fail("expected wrapped wide cell layout")
  }

  let skinny = ScreenGridState::new(1, 1)
  let skinny_cursor = TerminalCursorState::new(1, 1)
  skinny.print(
    skinny_cursor,
    0x4E2DU,
    2,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )

  guard expect_cell(skinny, 0, 0).wide() == Narrow &&
    expect_cell(skinny, 0, 0).codepoint() == 0U &&
    skinny_cursor.pending_wrap() else {
    fail("expected one-column fallback to write a narrow spacer")
  }
}

///|
test "screen grid/print edge branches and insert mode" {
  let no_width_grid = ScreenGridState::new(1, 3)
  let no_width_cursor = TerminalCursorState::new(1, 3)
  no_width_grid.print(
    no_width_cursor,
    b'X'.to_uint(),
    0,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard expect_cell(no_width_grid, 0, 0).is_empty() else {
    fail("expected width<=0 print to no-op")
  }

  let right_limit_grid = ScreenGridState::new(1, 4)
  let right_limit_cursor = TerminalCursorState::new(1, 4)
  right_limit_cursor.right_margin = 1
  right_limit_cursor.x = 3
  right_limit_grid.print(
    right_limit_cursor,
    b'R'.to_uint(),
    1,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard expect_cell(right_limit_grid, 0, 3).codepoint() == b'R'.to_uint() &&
    right_limit_cursor.pending_wrap() else {
    fail("expected cursor outside margin to use full-width right limit")
  }

  let wrap_grid = ScreenGridState::new(2, 3)
  let wrap_cursor = TerminalCursorState::new(2, 3)
  wrap_cursor.x = 2
  wrap_cursor.pending_wrap = true
  wrap_grid.print(
    wrap_cursor,
    b'W'.to_uint(),
    1,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard wrap_cursor.y() == 1 &&
    wrap_cursor.x() == 1 &&
    expect_cell(wrap_grid, 1, 0).codepoint() == b'W'.to_uint() else {
    fail("expected pending wrap to move to the next row before printing")
  }

  let insert_grid = ScreenGridState::new(1, 4)
  let insert_cursor = TerminalCursorState::new(1, 4)
  fill_ascii(insert_grid, 0, [b'A', b'B', b'C', b'D'])
  insert_cursor.x = 1
  insert_grid.print(
    insert_cursor,
    b'X'.to_uint(),
    1,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    true,
  )
  guard expect_cell(insert_grid, 0, 1).codepoint() == b'X'.to_uint() &&
    expect_cell(insert_grid, 0, 2).codepoint() == b'B'.to_uint() &&
    expect_cell(insert_grid, 0, 3).codepoint() == b'C'.to_uint() else {
    fail("expected insert-mode print to shift existing cells")
  }

  let no_wrap_grid = ScreenGridState::new(1, 4)
  let no_wrap_cursor = TerminalCursorState::new(1, 4)
  no_wrap_cursor.x = 3
  no_wrap_grid.print(
    no_wrap_cursor,
    0x4E2DU,
    2,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    false,
    false,
  )
  guard expect_cell(no_wrap_grid, 0, 3).is_empty() else {
    fail("expected wide print at edge to no-op without wraparound")
  }

  let partial_grid = ScreenGridState::new(2, 4)
  let partial_cursor = TerminalCursorState::new(2, 4)
  partial_cursor.right_margin = 1
  partial_cursor.x = 1
  partial_grid.print(
    partial_cursor,
    0x4E2DU,
    2,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard expect_cell(partial_grid, 0, 1).wide() == Narrow &&
    expect_cell(partial_grid, 0, 1).codepoint() == 0U &&
    expect_cell(partial_grid, 1, 0).wide() == Wide else {
    fail(
      "expected partial-margin wrap to use a narrow clear instead of spacer head",
    )
  }

  let default_width_grid = ScreenGridState::new(1, 2)
  let default_width_cursor = TerminalCursorState::new(1, 2)
  default_width_grid.print(
    default_width_cursor,
    b'Q'.to_uint(),
    3,
    CellStyle::new(),
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  guard expect_cell(default_width_grid, 0, 0).is_empty() else {
    fail("expected unsupported widths to no-op")
  }
}

///|
test "screen grid/insert delete and erase chars preserve backgrounds and protection" {
  let grid = ScreenGridState::new(2, 5)
  let cursor = TerminalCursorState::new(2, 5)
  let mut bg_style = CellStyle::new()
  bg_style = bg_style.apply_attribute(Color256Bg(3))

  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  cursor.x = 1
  grid.insert_blanks(cursor, bg_style, 1)
  guard expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() &&
    grid.cell_style(0, 1).bg_color().palette_index() == Some(3) &&
    expect_cell(grid, 0, 2).codepoint() == b'B'.to_uint() &&
    expect_cell(grid, 0, 4).codepoint() == b'D'.to_uint() &&
    !cursor.pending_wrap() else {
    fail("expected insert blanks to shift cells and preserve background")
  }

  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  grid.set_row_state(0, grid.row_state(0).with_wrap(true))
  grid.set_row_state(1, grid.row_state(1).with_wrap_continuation(true))
  cursor.x = 1
  grid.delete_chars(cursor, CellStyle::new(), 2)
  guard expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() &&
    expect_cell(grid, 0, 1).codepoint() == b'D'.to_uint() &&
    expect_cell(grid, 0, 2).codepoint() == b'E'.to_uint() &&
    expect_cell(grid, 0, 3).is_empty() &&
    !expect_row(grid, 0).wrap() &&
    !expect_row(grid, 1).wrap_continuation() else {
    fail("expected delete chars to shift left and reset wrap markers")
  }

  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  set_test_cell(grid, 0, 1, expect_cell(grid, 0, 1).with_protected(true))
  cursor.x = 1
  grid.erase_chars(cursor, bg_style, Iso, 2)
  guard expect_cell(grid, 0, 1).codepoint() == b'B'.to_uint() &&
    grid.cell_style(0, 2).bg_color().palette_index() == Some(3) else {
    fail("expected erase chars to respect iso protection")
  }
}

///|
test "screen grid/char editing edge branches and helper math" {
  let grid = ScreenGridState::new(1, 5)
  let cursor = TerminalCursorState::new(1, 5)
  let mut style = CellStyle::new()
  style = style.apply_attribute(Color256Bg(5))

  cursor.pending_wrap = true
  grid.insert_blanks(cursor, style, 0)
  guard cursor.pending_wrap() == false else {
    fail("expected insert blanks zero count to still clear pending wrap")
  }

  cursor.left_margin = 1
  cursor.right_margin = 3
  cursor.x = 0
  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  grid.insert_blanks(cursor, style, 1)
  guard expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected insert blanks outside margins to no-op")
  }

  grid.write_cell(
    0,
    0,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(0, 1, 0U, SpacerTail, CellStyle::new(), false, Output, None)
  grid.write_cell(
    0,
    3,
    b'Z'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(0, 4, 0U, SpacerTail, CellStyle::new(), false, Output, None)
  cursor.x = 1
  cursor.left_margin = 0
  cursor.right_margin = 3
  grid.insert_blanks(cursor, style, 1)
  guard grid.cell_style(0, 0).bg_color().palette_index() == Some(5) &&
    grid.cell_style(0, 1).bg_color().palette_index() == Some(5) &&
    grid.cell_style(0, 4).bg_color().palette_index() == Some(5) else {
    fail(
      "expected insert blanks to clear spacer-tail and right-edge wide boundaries",
    )
  }

  let end_grid = ScreenGridState::new(1, 5)
  let end_cursor = TerminalCursorState::new(1, 5)
  fill_ascii(end_grid, 0, [b'A', b'B', b'C', b'D', b'E'])
  end_grid.write_cell(
    0,
    3,
    b'Q'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  end_grid.write_cell(
    0,
    4,
    0U,
    SpacerTail,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  end_cursor.x = 1
  end_grid.insert_blanks(end_cursor, style, 1)
  guard end_grid.cell_style(0, 4).bg_color().palette_index() == Some(5) else {
    fail("expected insert blanks to clear a wide cell at the shift end")
  }

  grid.delete_chars(cursor, style, 0)
  guard grid.cell_style(0, 0).bg_color().palette_index() == Some(5) else {
    fail("expected delete chars zero count to no-op")
  }
  cursor.x = 4
  cursor.left_margin = 0
  cursor.right_margin = 3
  grid.delete_chars(cursor, style, 1)
  guard grid.cell_style(0, 4).bg_color().palette_index() == Some(5) else {
    fail("expected delete chars outside margins to no-op")
  }

  let erase_grid = ScreenGridState::new(1, 4)
  let erase_cursor = TerminalCursorState::new(1, 4)
  fill_ascii(erase_grid, 0, [b'A', b'B', b'C', b'D'])
  erase_grid.write_cell(
    0,
    1,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  erase_cursor.x = 1
  erase_grid.erase_chars(erase_cursor, style, Off, 0)
  guard erase_grid.cell_style(0, 1).bg_color().palette_index() == Some(5) &&
    erase_grid.cell_style(0, 2).bg_color().palette_index() == Some(5) else {
    fail("expected erase chars to extend over wide tails")
  }

  let wrap_grid = ScreenGridState::new(1, 4)
  let wrap_cursor = TerminalCursorState::new(1, 4)
  wrap_grid.set_row_state(0, wrap_grid.row_state(0).with_wrap(true))
  wrap_grid.write_cell(
    0,
    3,
    0U,
    SpacerHead,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  wrap_grid.cursor_reset_wrap(wrap_cursor, style)
  guard wrap_grid.cell_style(0, 3).bg_color().palette_index() == Some(5) &&
    !expect_row(wrap_grid, 0).wrap() else {
    fail("expected cursor reset wrap to clear spacer heads")
  }

  guard repeat_count(2) == 2 &&
    max_int(0, 1) == 1 &&
    clamp_int(-1, 0, 3) == 0 &&
    clamp_int(9, 0, 3) == 3 else {
    fail("expected helper math branches")
  }

  let mut rgb_style = CellStyle::new()
  rgb_style = rgb_style.apply_attribute(DirectColorBg(@color.RGB::new(1, 2, 3)))
  let styles = StyleTable::new()
  let bc = blank_cell(rgb_style, styles)
  guard styles.get(bc.style_id()).bg_color().rgb_value() ==
    Some(@color.RGB::new(1, 2, 3)) else {
    fail("expected rgb blank cell")
  }
}

///|
test "screen grid/erase line and display modes" {
  let right_grid = ScreenGridState::new(2, 4)
  let right_cursor = TerminalCursorState::new(2, 4)
  let mut bg_style = CellStyle::new()
  bg_style = bg_style.apply_attribute(Color256Bg(4))
  right_grid.write_cell(
    0,
    0,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  right_grid.write_cell(
    0,
    1,
    0U,
    SpacerTail,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  right_grid.write_cell(
    0,
    2,
    b'X'.to_uint(),
    Narrow,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  right_grid.recompute_row_flags(0)
  right_cursor.x = 1
  right_grid.erase_line(right_cursor, bg_style, Right, Off, false)
  guard right_grid.cell_style(0, 0).bg_color().palette_index() == Some(4) &&
    right_grid.cell_style(0, 1).bg_color().palette_index() == Some(4) &&
    right_grid.cell_style(0, 2).bg_color().palette_index() == Some(4) else {
    fail("expected erase line right to clear from spacer tail boundary")
  }

  let left_grid = ScreenGridState::new(1, 4)
  let left_cursor = TerminalCursorState::new(1, 4)
  fill_ascii(left_grid, 0, [b'A', b'B', b'C', b'D'])
  left_grid.write_cell(
    0,
    1,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  left_grid.write_cell(
    0,
    2,
    0U,
    SpacerTail,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  left_cursor.x = 1
  left_grid.erase_line(left_cursor, CellStyle::new(), Left, Off, false)
  guard expect_cell(left_grid, 0, 0).is_empty() &&
    expect_cell(left_grid, 0, 1).is_empty() &&
    expect_cell(left_grid, 0, 2).is_empty() &&
    expect_cell(left_grid, 0, 3).codepoint() == b'D'.to_uint() else {
    fail("expected erase line left to clear wide tails")
  }

  let complete_grid = ScreenGridState::new(2, 3)
  let complete_cursor = TerminalCursorState::new(2, 3)
  fill_ascii(complete_grid, 0, [b'A', b'B', b'C'])
  fill_ascii(complete_grid, 1, [b'D', b'E', b'F'])
  complete_grid.set_row_state(
    1,
    complete_grid.row_state(1).with_semantic_prompt(Prompt),
  )
  complete_grid.erase_display(
    complete_cursor,
    CellStyle::new(),
    Complete,
    Off,
    false,
  )
  guard expect_cell(complete_grid, 0, 0).is_empty() &&
    expect_cell(complete_grid, 1, 2).is_empty() &&
    expect_row(complete_grid, 1).semantic_prompt() == None else {
    fail("expected erase display complete to reset full rows")
  }

  let above_grid = ScreenGridState::new(3, 3)
  let above_cursor = TerminalCursorState::new(3, 3)
  fill_ascii(above_grid, 0, [b'A', b'B', b'C'])
  fill_ascii(above_grid, 1, [b'D', b'E', b'F'])
  fill_ascii(above_grid, 2, [b'G', b'H', b'I'])
  set_test_cell(
    above_grid,
    0,
    0,
    expect_cell(above_grid, 0, 0).with_protected(true),
  )
  above_cursor.y = 1
  above_cursor.x = 1
  above_grid.erase_display(above_cursor, bg_style, Above, Iso, false)
  guard expect_cell(above_grid, 0, 0).codepoint() == b'A'.to_uint() &&
    above_grid.cell_style(0, 1).bg_color().palette_index() == Some(4) &&
    above_grid.cell_style(1, 0).bg_color().palette_index() == Some(4) else {
    fail("expected erase display above to respect protection")
  }

  let scroll_grid = ScreenGridState::new(1, 3)
  let scroll_cursor = TerminalCursorState::new(1, 3)
  fill_ascii(scroll_grid, 0, [b'X', b'Y', b'Z'])
  scroll_grid.erase_display(
    scroll_cursor,
    CellStyle::new(),
    ScrollComplete,
    Off,
    false,
  )
  guard expect_cell(scroll_grid, 0, 0).is_empty() else {
    fail("expected scroll complete to fall back to complete clear")
  }

  let line_complete_grid = ScreenGridState::new(1, 3)
  let line_complete_cursor = TerminalCursorState::new(1, 3)
  fill_ascii(line_complete_grid, 0, [b'Q', b'R', b'S'])
  line_complete_grid.erase_line(
    line_complete_cursor,
    CellStyle::new(),
    Complete,
    Off,
    false,
  )
  guard expect_cell(line_complete_grid, 0, 0).is_empty() &&
    expect_cell(line_complete_grid, 0, 2).is_empty() else {
    fail("expected erase line complete to clear the whole line")
  }

  let below_grid = ScreenGridState::new(2, 3)
  let below_cursor = TerminalCursorState::new(2, 3)
  fill_ascii(below_grid, 0, [b'A', b'B', b'C'])
  fill_ascii(below_grid, 1, [b'D', b'E', b'F'])
  below_cursor.x = 1
  below_grid.erase_display(below_cursor, bg_style, Below, Off, false)
  guard below_grid.cell_style(0, 1).bg_color().palette_index() == Some(4) &&
    below_grid.cell_style(1, 0).bg_color().palette_index() == Some(4) else {
    fail("expected erase display below to clear current-right and rows below")
  }
}

///|
test "screen grid/line shifts scroll and helper boundaries" {
  let grid = ScreenGridState::new(4, 4)
  let cursor = TerminalCursorState::new(4, 4)
  fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])

  cursor.y = 1
  grid.insert_lines(cursor, CellStyle::new(), 1)
  guard expect_cell(grid, 1, 0).is_empty() &&
    expect_cell(grid, 2, 0).codepoint() == b'B'.to_uint() &&
    expect_cell(grid, 3, 0).codepoint() == b'C'.to_uint() &&
    cursor.x() == 0 else {
    fail("expected insert lines to shift rows down")
  }

  fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])
  cursor.y = 1
  grid.delete_lines(cursor, CellStyle::new(), 1)
  guard expect_cell(grid, 1, 0).codepoint() == b'C'.to_uint() &&
    expect_cell(grid, 2, 0).codepoint() == b'D'.to_uint() &&
    expect_cell(grid, 3, 0).is_empty() else {
    fail("expected delete lines to shift rows up")
  }

  fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])
  cursor.x = 2
  cursor.y = 2
  cursor.pending_wrap = true
  grid.scroll_down(cursor, CellStyle::new(), 1)
  guard cursor.x() == 2 &&
    cursor.y() == 2 &&
    cursor.pending_wrap() &&
    expect_cell(grid, 0, 0).is_empty() &&
    expect_cell(grid, 1, 0).codepoint() == b'A'.to_uint() else {
    fail("expected scroll down to preserve cursor and insert at top margin")
  }

  fill_ascii(grid, 0, [b'A', b'0', b'0', b'0'])
  fill_ascii(grid, 1, [b'B', b'1', b'1', b'1'])
  fill_ascii(grid, 2, [b'C', b'2', b'2', b'2'])
  fill_ascii(grid, 3, [b'D', b'3', b'3', b'3'])
  cursor.x = 3
  cursor.y = 3
  cursor.pending_wrap = true
  grid.scroll_up(cursor, CellStyle::new(), 1)
  guard cursor.x() == 3 &&
    cursor.y() == 3 &&
    cursor.pending_wrap() &&
    expect_cell(grid, 0, 0).codepoint() == b'B'.to_uint() &&
    expect_cell(grid, 3, 0).is_empty() else {
    fail("expected scroll up to preserve cursor and delete from top margin")
  }

  let boundary_grid = ScreenGridState::new(2, 4)
  let mut style = CellStyle::new()
  style = style.apply_attribute(Color256Bg(6))
  boundary_grid.write_cell(
    0,
    3,
    0U,
    SpacerHead,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.set_row_state(0, boundary_grid.row_state(0).with_wrap(true))
  boundary_grid.split_cell_boundary(0, 4, style)
  guard boundary_grid.cell_style(0, 3).bg_color().palette_index() == Some(6) else {
    fail("expected split boundary at row end to clear spacer head")
  }

  boundary_grid.write_cell(
    0,
    3,
    0U,
    SpacerHead,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.write_cell(
    1,
    0,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.set_row_state(
    1,
    boundary_grid.row_state(1).with_wrap_continuation(true),
  )
  boundary_grid.split_cell_boundary(1, 0, style)
  guard boundary_grid.cell_style(0, 3).bg_color().palette_index() == Some(6) else {
    fail("expected split boundary at row start to clear previous spacer head")
  }

  boundary_grid.write_cell(
    1,
    0,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.write_cell(
    1,
    1,
    0U,
    SpacerTail,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.split_cell_boundary(1, 1, style)
  guard boundary_grid.cell_style(1, 0).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(1, 1).bg_color().palette_index() == Some(6) else {
    fail("expected split boundary in row middle to clear wide pair")
  }

  boundary_grid.write_cell(
    0,
    0,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.write_cell(
    0,
    1,
    0U,
    SpacerTail,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.write_cell(
    0,
    2,
    b'Z'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.write_cell(
    0,
    3,
    0U,
    SpacerHead,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  boundary_grid.row_will_be_shifted(0, 1, 2, style)
  guard boundary_grid.cell_style(0, 0).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(0, 1).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(0, 2).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(0, 3).bg_color().palette_index() == Some(6) else {
    fail("expected row-will-be-shifted to clear split wide boundaries")
  }
}

///|
test "screen grid/shift helpers partial regions and split early return" {
  let grid = ScreenGridState::new(3, 4)
  let cursor = TerminalCursorState::new(3, 4)
  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])

  grid.insert_lines(cursor, CellStyle::new(), 0)
  grid.delete_lines(cursor, CellStyle::new(), 0)
  guard expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected zero-count line edits to no-op")
  }

  cursor.x = 3
  cursor.left_margin = 0
  cursor.right_margin = 2
  cursor.y = 0
  grid.insert_lines(cursor, CellStyle::new(), 1)
  guard expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected insert lines outside region to no-op")
  }
  grid.delete_lines(cursor, CellStyle::new(), 1)
  guard expect_cell(grid, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected delete lines outside region to no-op")
  }

  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.shift_region_down(1, 2, 1, 2, 1, CellStyle::new())
  guard expect_cell(grid, 1, 1).is_empty() &&
    expect_cell(grid, 2, 1).codepoint() == b'F'.to_uint() else {
    fail("expected partial shift down to use region copies")
  }

  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.shift_region_up(0, 2, 1, 2, 1, CellStyle::new())
  guard expect_cell(grid, 0, 1).codepoint() == b'F'.to_uint() &&
    expect_cell(grid, 2, 1).is_empty() else {
    fail("expected partial shift up to use region copies")
  }

  let bottom_grid = ScreenGridState::new(2, 3)
  let bottom_cursor = TerminalCursorState::new(2, 3)
  fill_ascii(bottom_grid, 0, [b'A', b'B', b'C'])
  fill_ascii(bottom_grid, 1, [b'D', b'E', b'F'])
  bottom_cursor.y = 1
  bottom_grid.index(bottom_cursor, CellStyle::new())
  guard expect_cell(bottom_grid, 0, 0).codepoint() == b'D'.to_uint() &&
    expect_cell(bottom_grid, 1, 0).is_empty() else {
    fail("expected index at bottom margin to scroll up")
  }

  bottom_grid.set_row_state(1, bottom_grid.row_state(1).with_wrap(false))
  bottom_grid.split_cell_boundary(1, 3, CellStyle::new())
  guard expect_cell(bottom_grid, 1, 0).is_empty() else {
    fail(
      "expected split boundary at row end without wrap to leave data unchanged",
    )
  }
}

///|
test "screen grid/full-width scroll down moves survivors and blanks the top" {
  // Exercises the full-screen circular-origin path: top `count` rows are
  // blanked and survivors move down without blitting the parallel row arrays.
  // Distinct from the partial-width region-copy path tested above.
  let grid = ScreenGridState::new(3, 4)
  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.shift_region_down(0, 2, 0, 3, 1, CellStyle::new())
  guard expect_cell(grid, 0, 0).is_empty() &&
    expect_cell(grid, 1, 0).codepoint() == b'A'.to_uint() &&
    expect_cell(grid, 2, 0).codepoint() == b'E'.to_uint() else {
    fail("expected full-width shift down to blank the top and slide survivors")
  }

  // count == region height blanks every row.
  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.shift_region_down(0, 2, 0, 3, 3, CellStyle::new())
  guard expect_cell(grid, 0, 0).is_empty() &&
    expect_cell(grid, 1, 0).is_empty() &&
    expect_cell(grid, 2, 0).is_empty() else {
    fail("expected a full-height scroll down to blank every row")
  }
}

///|
test "screen grid/full-width scrolls clear orphaned trailing spacer heads" {
  let style = CellStyle::new()
  let down = ScreenGridState::new(3, 4)
  fill_ascii(down, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(down, 1, [b'E', b'F', b'G', b'H'])
  down.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  down.shift_region_down(0, 2, 0, 3, 1, style)
  guard expect_cell(down, 2, 0).codepoint() == b'E'.to_uint() &&
    expect_cell(down, 2, 3).is_empty() else {
    fail("expected scroll down to clear a detached trailing spacer head")
  }

  let up = ScreenGridState::new(3, 4)
  fill_ascii(up, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(up, 2, [b'I', b'J', b'K', b'L'])
  up.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  up.shift_region_up(0, 2, 0, 3, 1, style)
  guard expect_cell(up, 0, 0).codepoint() == b'E'.to_uint() &&
    expect_cell(up, 0, 3).is_empty() else {
    fail("expected scroll up to clear a detached trailing spacer head")
  }
}

///|
test "screen grid/full-width scroll dirty flags follow moved and blank rows" {
  let plain = CellStyle::new()
  let bold = plain.apply_attribute(Bold)
  let erase = plain.apply_attribute(Color256Bg(4))
  let link = CellHyperlink::implicit("https://example.com", 1)
  for up in [false, true] {
    for partial in [false, true] {
      let top = if partial { 1 } else { 0 }
      let bottom = if partial { 3 } else { 4 }
      for count in [1, 2, bottom - top + 1] {
        for origin in [0, 4] {
          let grid = ScreenGridState::new(5, 4)
          let cursor = TerminalCursorState::new(5, 4)
          grid.row_origin = origin
          for row in 0..<5 {
            cursor.y = row.to_uint16()
            cursor.x = 0
            grid.print_cell(
              cursor,
              b'A'.to_uint() + row.reinterpret_as_uint(),
              Narrow,
              bold,
              false,
              Prompt,
              Some(link),
            )
            cursor.x = 1
            grid.append_grapheme(cursor, 0x301U)
            grid.write_cell(row, 3, 0U, SpacerHead, plain, false, Output, None)
            grid.set_row_state(
              row,
              grid
              .row_state(row)
              .with_wrap(true)
              .with_wrap_continuation(true)
              .with_semantic_prompt(Prompt)
              .with_dirty(false),
            )
          }
          // Exercise both pooled and newly allocated blank buffers for count>1.
          grid.recycle_row_cells(make_row_cells(4))
          if up {
            grid.shift_region_up(top, bottom, 0, 3, count, erase)
          } else {
            grid.shift_region_down(top, bottom, 0, 3, count, erase)
          }
          for row in 0..<5 {
            let desc = expect_row(grid, row.to_uint16())
            let cell = expect_cell(grid, row.to_uint16(), 0)
            let trailing = expect_cell(grid, row.to_uint16(), 3)
            let outside = row < top || row > bottom
            if outside {
              guard !desc.dirty() &&
                desc.wrap() &&
                desc.wrap_continuation() &&
                desc.styled() &&
                desc.hyperlink() &&
                desc.grapheme() &&
                desc.semantic_prompt() == Prompt &&
                cell.codepoint() == b'A'.to_uint() + row.reinterpret_as_uint() &&
                trailing.wide() == SpacerHead &&
                grid.cell_hyperlink(row, 0) == Some(link) else {
                fail("expected rows outside the region to remain unchanged")
              }
              continue
            }
            guard desc.dirty() && !desc.wrap() && !desc.wrap_continuation() else {
              fail("expected every moved or blank row dirty with wraps cleared")
            }
            let source = if up { row + count } else { row - count }
            if source >= top && source <= bottom {
              guard cell.codepoint() ==
                b'A'.to_uint() + source.reinterpret_as_uint() &&
                cell.has_grapheme() &&
                desc.grapheme() &&
                desc.styled() &&
                desc.hyperlink() &&
                desc.semantic_prompt() == Prompt &&
                grid.cell_hyperlink(row, 0) == Some(link) &&
                trailing.is_empty() else {
                fail(
                  "expected moved rows to retain metadata after spacer cleanup",
                )
              }
            } else {
              guard cell.is_empty() &&
                trailing.is_empty() &&
                desc.styled() &&
                !desc.grapheme() &&
                !desc.hyperlink() &&
                desc.semantic_prompt() == None &&
                grid.cell_hyperlink(row, 0) == None &&
                grid.cell_style(row, 0).bg_color().palette_index() == Some(4) else {
                fail("expected dirty colored blanks without displaced metadata")
              }
            }
          }
        }
      }
    }
  }
}

///|
test "screen grid/circular origin wraps and partial-height moves stay logical" {
  let grid = ScreenGridState::new(3, 2)
  fill_ascii(grid, 0, [b'A', b'a'])
  fill_ascii(grid, 1, [b'B', b'b'])
  fill_ascii(grid, 2, [b'C', b'c'])

  // Three full-screen moves wrap the physical origin back to zero while the
  // logical contents continue to move in screen order.
  grid.shift_region_up(0, 2, 0, 1, 1, CellStyle::new())
  fill_ascii(grid, 2, [b'D', b'd'])
  grid.shift_region_up(0, 2, 0, 1, 1, CellStyle::new())
  fill_ascii(grid, 2, [b'E', b'e'])
  grid.shift_region_up(0, 2, 0, 1, 1, CellStyle::new())
  guard grid.row_origin == 0 &&
    expect_cell(grid, 0, 0).codepoint() == b'D'.to_uint() &&
    expect_cell(grid, 1, 0).codepoint() == b'E'.to_uint() &&
    expect_cell(grid, 2, 0).is_empty() else {
    fail("expected full-screen origin wrap to preserve logical row order")
  }

  // A multi-row downward move wraps in the other direction.
  grid.shift_region_down(0, 2, 0, 1, 2, CellStyle::new())
  guard grid.row_origin == 1 &&
    expect_cell(grid, 0, 0).is_empty() &&
    expect_cell(grid, 1, 0).is_empty() &&
    expect_cell(grid, 2, 0).codepoint() == b'D'.to_uint() else {
    fail("expected multi-row scroll down to wrap the origin backward")
  }

  // With a non-zero origin, a partial-height full-width move must leave the
  // first logical row untouched instead of rotating the whole screen.
  fill_ascii(grid, 0, [b'P', b'p'])
  fill_ascii(grid, 1, [b'Q', b'q'])
  fill_ascii(grid, 2, [b'R', b'r'])
  grid.shift_region_up(1, 2, 0, 1, 1, CellStyle::new())
  guard grid.row_origin == 1 &&
    expect_cell(grid, 0, 0).codepoint() == b'P'.to_uint() &&
    expect_cell(grid, 1, 0).codepoint() == b'R'.to_uint() &&
    expect_cell(grid, 2, 0).is_empty() else {
    fail("expected partial-height move to use logical rows at wrapped origin")
  }
}

///|
test "screen grid/recompute row flags sees grapheme styling and hyperlinks" {
  let grid = ScreenGridState::new(1, 3)
  let mut style = CellStyle::new()
  style = style.apply_attribute(Bold)
  let cell = expect_cell(grid, 0, 0)
    .with_codepoint(b'G'.to_uint(), true)
    .with_style_id(grid.style_table.intern(style))
    .with_hyperlink_present(true)
  set_test_cell(grid, 0, 0, cell)
  grid.recompute_row_flags(0)
  let row = expect_row(grid, 0)
  guard row.grapheme() && row.styled() && row.hyperlink() else {
    fail("expected recompute row flags to notice graphemes, styles, and links")
  }
}

///|
test "screen grid/cell_hyperlink gates on the presence bit after an unlinked overwrite" {
  let grid = ScreenGridState::new(1, 3)
  let link = CellHyperlink::implicit("https://example.com", 1)
  // Write a hyperlinked cell, then overwrite it with link-free text at the same
  // column. The side array keeps the stale id (the unlinked write never scrubs
  // it), so resolution must gate on the cell's now-cleared presence bit.
  grid.write_cell(
    0,
    0,
    b'A'.to_uint(),
    Narrow,
    CellStyle::new(),
    false,
    Output,
    Some(link),
  )
  guard grid.cell_hyperlink(0, 0) == Some(link) else {
    fail("expected the linked cell to resolve its hyperlink")
  }
  grid.write_cell(
    0,
    0,
    b'B'.to_uint(),
    Narrow,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  guard !expect_cell(grid, 0, 0).has_hyperlink() &&
    grid.cell_hyperlink(0, 0) == None else {
    fail("expected an unlinked overwrite to drop the stale hyperlink")
  }
}

///|
test "screen grid/print cell clears prior wide and spacer forms" {
  let grid = ScreenGridState::new(2, 4)
  let cursor = TerminalCursorState::new(2, 4)
  let mut style = CellStyle::new()
  style = style.apply_attribute(Color256Bg(8))

  grid.write_cell(0, 3, 0U, SpacerHead, CellStyle::new(), false, Output, None)
  cursor.y = 1
  cursor.x = 1
  grid.write_cell(
    1,
    1,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(1, 2, 0U, SpacerTail, CellStyle::new(), false, Output, None)
  grid.print_cell(cursor, b'N'.to_uint(), Narrow, style, false, Output, None)
  guard expect_cell(grid, 1, 1).codepoint() == b'N'.to_uint() &&
    grid.cell_style(1, 2).bg_color().palette_index() == Some(8) &&
    grid.cell_style(0, 3).bg_color().palette_index() == Some(8) else {
    fail(
      "expected print cell to clear prior wide cells and previous spacer heads",
    )
  }

  grid.write_cell(0, 3, 0U, SpacerHead, CellStyle::new(), false, Output, None)
  grid.write_cell(
    1,
    0,
    b'W'.to_uint(),
    Wide,
    CellStyle::new(),
    false,
    Output,
    None,
  )
  grid.write_cell(1, 1, 0U, SpacerTail, CellStyle::new(), false, Output, None)
  cursor.x = 1
  grid.print_cell(cursor, b'S'.to_uint(), Narrow, style, false, Output, None)
  guard grid.cell_style(1, 0).bg_color().palette_index() == Some(8) &&
    expect_cell(grid, 1, 1).codepoint() == b'S'.to_uint() &&
    grid.cell_style(0, 3).bg_color().palette_index() == Some(8) else {
    fail(
      "expected print cell to clear prior spacer tails and previous spacer heads",
    )
  }

  grid.write_cell(1, 1, 0U, SpacerHead, CellStyle::new(), false, Output, None)
  grid.print_cell(cursor, b'H'.to_uint(), Narrow, style, false, Output, None)
  guard expect_cell(grid, 1, 1).codepoint() == b'H'.to_uint() else {
    fail("expected print cell to overwrite prior spacer heads")
  }
}

///|
test "screen grid/print overwrite rescans lost row metadata" {
  let grid = ScreenGridState::new(1, 3)
  let cursor = TerminalCursorState::new(1, 3)
  let plain = CellStyle::new()
  let bold = plain.apply_attribute(Bold)
  let link = CellHyperlink::implicit("https://example.com", 1)

  // Removing one contributor must retain the flag from another cell; removing
  // the final contributor must clear it. Exercise each rescan trigger alone.
  grid.print_cell(cursor, b'A'.to_uint(), Narrow, bold, false, Output, None)
  cursor.x = 1
  grid.print_cell(cursor, b'B'.to_uint(), Narrow, bold, false, Output, None)
  cursor.x = 0
  grid.print_cell(cursor, b'C'.to_uint(), Narrow, plain, false, Output, None)
  guard expect_row(grid, 0).styled() else {
    fail("expected the other styled cell to keep the row styled")
  }
  cursor.x = 1
  grid.print_cell(cursor, b'D'.to_uint(), Narrow, plain, false, Output, None)
  guard !expect_row(grid, 0).styled() else {
    fail("expected overwriting the last styled cell to clear the row flag")
  }

  cursor.x = 0
  grid.print_cell(
    cursor,
    b'E'.to_uint(),
    Narrow,
    plain,
    false,
    Output,
    Some(link),
  )
  cursor.x = 1
  grid.print_cell(
    cursor,
    b'F'.to_uint(),
    Narrow,
    plain,
    false,
    Output,
    Some(link),
  )
  cursor.x = 0
  grid.print_cell(cursor, b'G'.to_uint(), Narrow, plain, false, Output, None)
  guard expect_row(grid, 0).hyperlink() &&
    grid.cell_hyperlink(0, 0) == None &&
    grid.cell_hyperlink(0, 1) == Some(link) else {
    fail("expected the other linked cell to retain the row link flag")
  }
  cursor.x = 1
  grid.print_cell(cursor, b'H'.to_uint(), Narrow, plain, false, Output, None)
  guard !expect_row(grid, 0).hyperlink() else {
    fail("expected overwriting the final link to clear the row flag")
  }

  // The preceding two plain cells become independent grapheme contributors.
  cursor.x = 1
  grid.append_grapheme(cursor, 0x301U)
  cursor.x = 2
  grid.append_grapheme(cursor, 0x301U)
  cursor.x = 0
  grid.print_cell(cursor, b'I'.to_uint(), Narrow, plain, false, Output, None)
  guard expect_row(grid, 0).grapheme() &&
    !expect_cell(grid, 0, 0).has_grapheme() &&
    expect_cell(grid, 0, 1).has_grapheme() else {
    fail("expected the other grapheme cell to keep the row flag")
  }
  cursor.x = 1
  grid.print_cell(cursor, b'J'.to_uint(), Narrow, plain, false, Output, None)
  guard !expect_row(grid, 0).grapheme() && expect_row(grid, 0).dirty() else {
    fail(
      "expected the final grapheme overwrite to clear its flag and stay dirty",
    )
  }
}

///|
test "screen grid/decaln and full reset" {
  let grid = ScreenGridState::new(2, 3)
  let mut fill_style = CellStyle::new()
  fill_style = fill_style.apply_attribute(Color8Fg(Red))
  fill_style = fill_style.apply_attribute(Color256Bg(2))

  grid.decaln(fill_style)
  guard expect_cell(grid, 0, 0).codepoint() == b'E'.to_uint() &&
    expect_cell(grid, 1, 2).codepoint() == b'E'.to_uint() &&
    grid.cell_style(0, 0).fg_color().palette_index() ==
    Some(@color.Name::Red.code()) &&
    grid.cell_style(0, 0).bg_color().palette_index() == Some(2) &&
    expect_row(grid, 0).dirty() &&
    expect_row(grid, 1).dirty() else {
    fail("expected decaln fill")
  }

  grid.full_reset()
  guard expect_cell(grid, 0, 0).is_empty() &&
    expect_cell(grid, 1, 2).is_empty() &&
    !expect_row(grid, 0).dirty() &&
    !expect_row(grid, 1).dirty() else {
    fail("expected full reset to clear screen state")
  }
}

///|
// Regression: a colored erase (e.g. `ESC[48;5;4m` then `ESC[2J`, or a scroll
// with a colored erase background) fills a full row with bg-styled blanks. The
// full-row clear and full-width scroll paths must keep the row descriptor's
// `styled()`/`managed_memory()` in sync with those cells' `has_styling()`,
// the invariant `recompute_row_flags` maintains.
test "screen grid/colored erase keeps full-row flags in sync with cells" {
  let bg_only = CellStyle::new().with_bg_color(StyleColor::palette(4))
  let style = bg_only.apply_attribute(Bold).apply_attribute(Color256Fg(3))

  // Full-row clear (colored ESC[2J on a row).
  let grid = ScreenGridState::new(2, 4)
  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'W', b'X', b'Y', b'Z'])
  grid.set_row_state(
    0,
    grid
    .row_state(0)
    .with_wrap(true)
    .with_wrap_continuation(true)
    .with_semantic_prompt(Prompt),
  )
  let neighbor = grid.row_cells(1).copy()
  let neighbor_desc = grid.row_state(1)
  grid.clear_full_row(0, style, false)
  for col in 0..<4 {
    let cell = expect_cell(grid, 0, col.to_uint16())
    guard cell.codepoint() == 0U &&
      cell.has_styling() &&
      !cell.is_protected() &&
      !cell.has_hyperlink() &&
      !cell.has_grapheme() &&
      grid.cell_style(0, col) == bg_only else {
      fail("expected every cleared cell to retain only the erase background")
    }
    assert_eq(grid.row_cells(1)[col], neighbor[col])
  }
  assert_eq(grid.row_state(1), neighbor_desc)
  assert_eq(
    expect_row(grid, 0),
    PageRowState::new().with_styled(true).with_dirty(true),
  )
  guard expect_row(grid, 0).managed_memory() else {
    fail("clear_full_row left row flags out of sync with colored blanks")
  }

  // Full-width scroll whose scrolled-in rows use a colored erase background.
  let scrolled = ScreenGridState::new(2, 4)
  scrolled.shift_region_up(0, 1, 0, 3, 2, style)
  guard expect_cell(scrolled, 0, 0).has_styling() &&
    expect_cell(scrolled, 1, 0).has_styling() else {
    fail("expected scrolled-in colored blank to report has_styling")
  }
  guard expect_row(scrolled, 0).styled() &&
    expect_row(scrolled, 0).managed_memory() &&
    expect_row(scrolled, 1).styled() &&
    expect_row(scrolled, 1).managed_memory() else {
    fail("full-width scroll left row flags out of sync with colored blanks")
  }
}

///|
test "screen grid/decaln keeps styled flag in sync with styled fill" {
  // DECALN under a non-default SGR fills every cell with `style` via write_cell,
  // which does not maintain row flags. The row's `styled` flag must still track
  // the styled cells — the scrollback harvest path trusts the live flag rather
  // than rescanning, so a stale `styled == false` would desync a DECALN row
  // captured into history.
  let style = CellStyle::new().with_bg_color(StyleColor::palette(4))
  let grid = ScreenGridState::new(2, 4)
  grid.decaln(style)
  guard expect_cell(grid, 0, 0).has_styling() else {
    fail("expected styled DECALN cell to report has_styling")
  }
  guard expect_row(grid, 0).styled() && expect_row(grid, 0).managed_memory() else {
    fail("decaln left row flags out of sync with its styled cells")
  }
}

///|
test "screen grid/empty shared row erase does not intern a background" {
  let styles = StyleTable::new()
  let grid = ScreenGridState::from_shared_storage(
    1,
    0,
    FixedArray::make(1, PageRowState::new().with_wrap(true)),
    FixedArray::make(1, FixedArray::make(0, default_page_cell_state)),
    FixedArray::make(1, None),
    styles,
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
  let count = styles.len()
  let colored = CellStyle::new().with_bg_color(StyleColor::palette(6))
  grid.clear_full_row(0, colored, false)
  assert_eq(styles.len(), count)
  assert_eq(grid.row_cells(0).length(), 0)
  assert_eq(
    grid.row_state(0),
    PageRowState::new().with_styled(true).with_dirty(true),
  )
  grid.clear_full_row(0, CellStyle::new(), false)
  assert_eq(styles.len(), count)
  assert_eq(grid.row_state(0), PageRowState::new().with_dirty(true))
}

///|
test "screen grid/full row erase preserves extra backing cells" {
  let sentinel = PageCellState::init(b'S'.to_uint())
  let background = CellStyle::new().with_bg_color(StyleColor::palette(5))
  for width in [1, 7, 8, 9, 15, 16, 17, 80, 81, 65535] {
    let backing = FixedArray::make(width + 2, sentinel)
    let styles = StyleTable::new()
    let grid = ScreenGridState::from_shared_storage(
      1,
      width.to_uint16(),
      FixedArray::make(1, PageRowState::new().with_wrap(true)),
      FixedArray::make(1, backing),
      FixedArray::make(1, None),
      styles,
      HyperlinkTable::new(),
      GraphemeTable::new(),
    )
    grid.clear_full_row(0, background, false)
    for col in 0..<width {
      assert_eq(backing[col].codepoint(), 0U)
      assert_eq(styles.get(backing[col].style_id()), background)
    }
    assert_eq(backing[width], sentinel)
    assert_eq(backing[width + 1], sentinel)
    assert_eq(
      grid.row_state(0),
      PageRowState::new().with_styled(true).with_dirty(true),
    )
  }
}

///|
test "panic screen grid/full row erase rejects a short backing buffer" {
  let grid = ScreenGridState::from_shared_storage(
    1,
    2,
    FixedArray::make(1, PageRowState::new()),
    FixedArray::make(1, FixedArray::make(1, default_page_cell_state)),
    FixedArray::make(1, None),
    StyleTable::new(),
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
  grid.clear_full_row(
    0,
    CellStyle::new().with_bg_color(StyleColor::palette(7)),
    false,
  )
}

///|
test "panic screen grid/full row erase rejects empty backing for positive width" {
  let grid = ScreenGridState::from_shared_storage(
    1,
    1,
    FixedArray::make(1, PageRowState::new()),
    FixedArray::make(1, FixedArray::make(0, default_page_cell_state)),
    FixedArray::make(1, None),
    StyleTable::new(),
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
  grid.clear_full_row(0, CellStyle::new(), false)
}

///|
test "screen grid/has_spacer_head tracks writes and clears on whole-screen scroll" {
  let style = CellStyle::new()
  let grid = ScreenGridState::new(3, 4)
  guard !grid.has_spacer_head else {
    fail("expected fresh grid to have no spacer head")
  }

  fill_ascii(grid, 0, [b'A', b'B', b'C', b'D'])
  fill_ascii(grid, 1, [b'E', b'F', b'G', b'H'])
  fill_ascii(grid, 2, [b'I', b'J', b'K', b'L'])
  grid.shift_region_up(0, 2, 0, 3, 1, style)
  guard !grid.has_spacer_head else {
    fail("expected narrow-only scroll to keep has_spacer_head false")
  }

  // Partial-height scroll keeps has_spacer_head conservative because rows
  // outside the scroll region may still hold a SpacerHead.
  grid.write_cell(0, 3, 0U, SpacerHead, style, false, Output, None)
  guard grid.has_spacer_head else {
    fail("expected write_cell SpacerHead to set has_spacer_head")
  }
  grid.shift_region_up(1, 2, 0, 3, 1, style)
  guard grid.has_spacer_head && expect_cell(grid, 0, 3).wide() == SpacerHead else {
    fail("expected partial-height scroll to preserve outside SpacerHead")
  }

  // Whole-screen scroll up clears trailing SpacerHeads and resets the flag.
  grid.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  grid.shift_region_up(0, 2, 0, 3, 1, style)
  guard !grid.has_spacer_head && expect_cell(grid, 0, 3).is_empty() else {
    fail("expected whole-screen scroll up to clear SpacerHead and flag")
  }

  // Whole-screen scroll down clears trailing SpacerHeads and resets the flag.
  grid.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  guard grid.has_spacer_head else {
    fail("expected SpacerHead write before scroll down to set flag")
  }
  grid.shift_region_down(0, 2, 0, 3, 1, style)
  guard !grid.has_spacer_head && expect_cell(grid, 2, 3).is_empty() else {
    fail("expected whole-screen scroll down to clear SpacerHead and flag")
  }

  // Full reset also clears has_spacer_head.
  grid.write_cell(0, 3, 0U, SpacerHead, style, false, Output, None)
  grid.full_reset()
  guard !grid.has_spacer_head else {
    fail("expected full_reset to clear has_spacer_head")
  }
}

///|
test "screen grid/all_rows_dirty_unwrapped fast index tracks clean and wrap invalidation" {
  let style = CellStyle::new()
  let grid = ScreenGridState::new(3, 4)
  let cursor = TerminalCursorState::new(3, 4)
  guard !grid.all_rows_dirty_unwrapped else {
    fail("expected fresh grid to start with all_rows_dirty_unwrapped false")
  }

  // First whole-screen scroll sets all_rows_dirty_unwrapped = true.
  cursor.y = 2
  cursor.x = 0
  grid.print(
    cursor,
    b'A'.to_uint(),
    1,
    style,
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  grid.index(cursor, style)
  guard grid.all_rows_dirty_unwrapped && grid.row_origin == 1 else {
    fail(
      "expected first whole-screen index to establish all_rows_dirty_unwrapped",
    )
  }

  // Subsequent print + whole-screen index hits the O(1) fast path and wraps origin.
  cursor.x = 0
  grid.print(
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
  )
  grid.index(cursor, style)
  cursor.x = 0
  grid.print(
    cursor,
    b'C'.to_uint(),
    1,
    style,
    false,
    Output,
    None,
    None,
    true,
    false,
  )
  grid.index(cursor, style)
  guard grid.all_rows_dirty_unwrapped &&
    grid.row_origin == 0 &&
    expect_cell(grid, 0, 0).codepoint() == b'B'.to_uint() &&
    expect_cell(grid, 1, 0).codepoint() == b'C'.to_uint() &&
    expect_cell(grid, 2, 0).is_empty() &&
    expect_row(grid, 0).dirty() &&
    expect_row(grid, 1).dirty() &&
    expect_row(grid, 2).dirty() else {
    fail(
      "expected steady-state whole-screen index to rotate rows and keep all dirty",
    )
  }

  // Marking a row clean invalidates all_rows_dirty_unwrapped; next scroll re-marks it dirty.
  grid.set_row_state(1, grid.row_state(1).with_dirty(false))
  guard !grid.all_rows_dirty_unwrapped else {
    fail("expected clean row to invalidate all_rows_dirty_unwrapped")
  }
  grid.index(cursor, style)
  guard grid.all_rows_dirty_unwrapped &&
    expect_row(grid, 0).dirty() &&
    expect_row(grid, 1).dirty() &&
    expect_row(grid, 2).dirty() else {
    fail("expected scroll after clean row to restore dirty on all rows")
  }

  // Setting a wrap flag also invalidates all_rows_dirty_unwrapped; next scroll clears it.
  grid.set_row_state(1, grid.row_state(1).with_wrap(true))
  guard !grid.all_rows_dirty_unwrapped else {
    fail("expected wrap flag to invalidate all_rows_dirty_unwrapped")
  }
  grid.index(cursor, style)
  guard grid.all_rows_dirty_unwrapped && !expect_row(grid, 0).wrap() else {
    fail("expected scroll after wrap flag to clear wrap and re-establish flag")
  }
}
