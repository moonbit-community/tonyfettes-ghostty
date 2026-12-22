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
fn ScreenGridState::cell_style(
  self : ScreenGridState,
  row : Int32,
  col : Int32,
) -> CellStyle {
  self.style_table.get(self.row_cells(row)[col].style_id())
}

///|
fn wb_cell_hyperlink(
  grid : ScreenGridState,
  row : Int32,
  col : Int32,
) -> CellHyperlink? {
  grid.cell_hyperlink(row.to_uint16(), col.to_uint16())
}

///|
fn expect_cell(
  grid : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> PageCellState {
  grid.row_cells(row.to_int())[col.to_int()]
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
test "screen grid/private wrap reset split boundaries and math helpers" {
  let mut style = CellStyle::new()
  style = style.apply_attribute(Color256Bg(5))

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

  let boundary_grid = ScreenGridState::new(2, 4)
  let mut boundary_style = CellStyle::new()
  boundary_style = boundary_style.apply_attribute(Color256Bg(6))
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
  boundary_grid.split_cell_boundary(0, 4, boundary_style)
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
  boundary_grid.split_cell_boundary(1, 0, boundary_style)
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
  boundary_grid.split_cell_boundary(1, 1, boundary_style)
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
  boundary_grid.row_will_be_shifted(0, 1, 2, boundary_style)
  guard boundary_grid.cell_style(0, 0).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(0, 1).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(0, 2).bg_color().palette_index() == Some(6) &&
    boundary_grid.cell_style(0, 3).bg_color().palette_index() == Some(6) else {
    fail("expected row-will-be-shifted to clear split wide boundaries")
  }

  boundary_grid.set_row_state(1, boundary_grid.row_state(1).with_wrap(false))
  boundary_grid.split_cell_boundary(1, 4, CellStyle::new())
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
                wb_cell_hyperlink(grid, row, 0) == Some(link) else {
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
                wb_cell_hyperlink(grid, row, 0) == Some(link) &&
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
                wb_cell_hyperlink(grid, row, 0) == None &&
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

  grid.shift_region_down(0, 2, 0, 1, 2, CellStyle::new())
  guard grid.row_origin == 1 &&
    expect_cell(grid, 0, 0).is_empty() &&
    expect_cell(grid, 1, 0).is_empty() &&
    expect_cell(grid, 2, 0).codepoint() == b'D'.to_uint() else {
    fail("expected multi-row scroll down to wrap the origin backward")
  }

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

  grid.write_cell(0, 3, 0U, SpacerHead, style, false, Output, None)
  guard grid.has_spacer_head else {
    fail("expected write_cell SpacerHead to set has_spacer_head")
  }
  grid.shift_region_up(1, 2, 0, 3, 1, style)
  guard grid.has_spacer_head && expect_cell(grid, 0, 3).wide() == SpacerHead else {
    fail("expected partial-height scroll to preserve outside SpacerHead")
  }

  grid.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  grid.shift_region_up(0, 2, 0, 3, 1, style)
  guard !grid.has_spacer_head && expect_cell(grid, 0, 3).is_empty() else {
    fail("expected whole-screen scroll up to clear SpacerHead and flag")
  }

  grid.write_cell(1, 3, 0U, SpacerHead, style, false, Output, None)
  guard grid.has_spacer_head else {
    fail("expected SpacerHead write before scroll down to set flag")
  }
  grid.shift_region_down(0, 2, 0, 3, 1, style)
  guard !grid.has_spacer_head && expect_cell(grid, 2, 3).is_empty() else {
    fail("expected whole-screen scroll down to clear SpacerHead and flag")
  }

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

  grid.set_row_state(1, grid.row_state(1).with_wrap(true))
  guard !grid.all_rows_dirty_unwrapped else {
    fail("expected wrap flag to invalidate all_rows_dirty_unwrapped")
  }
  grid.index(cursor, style)
  guard grid.all_rows_dirty_unwrapped && !expect_row(grid, 0).wrap() else {
    fail("expected scroll after wrap flag to clear wrap and re-establish flag")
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
  grid.row_cells(0)[0] = cell
  grid.recompute_row_flags(0)
  let row = expect_row(grid, 0)
  guard row.grapheme() && row.styled() && row.hyperlink() else {
    fail("expected recompute row flags to notice graphemes, styles, and links")
  }
}

///|
test "screen grid/empty shared row erase does not intern a background" {
  let styles = StyleTable::new()
  let grid = ScreenGridState::from_shared_storage(
    1,
    0,
    FixedArray::make(1, PageRowState::new().with_wrap(true)),
    FixedArray::make(1, FixedArray::make(0, PageCellState::new())),
    FixedArray::make(1, None),
    styles,
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
  let cursor = TerminalCursorState::new(1, 1)
  let count = styles.length()
  let colored = CellStyle::new().with_bg_color(StyleColor::palette(6))
  grid.erase_display(cursor, colored, Complete, Off, false)
  assert_eq(styles.length(), count)
  assert_eq(grid.row_cells(0).length(), 0)
  assert_eq(
    grid.row_state(0),
    PageRowState::new().with_styled(true).with_dirty(true),
  )
  grid.erase_display(cursor, CellStyle::new(), Complete, Off, false)
  assert_eq(styles.length(), count)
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
    let cursor = TerminalCursorState::new(1, width.to_uint16())
    grid.erase_display(cursor, background, Complete, Off, false)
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
    FixedArray::make(1, FixedArray::make(1, PageCellState::new())),
    FixedArray::make(1, None),
    StyleTable::new(),
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
  grid.erase_display(
    TerminalCursorState::new(1, 2),
    CellStyle::new().with_bg_color(StyleColor::palette(7)),
    Complete,
    Off,
    false,
  )
}

///|
test "panic screen grid/full row erase rejects empty backing for positive width" {
  let grid = ScreenGridState::from_shared_storage(
    1,
    1,
    FixedArray::make(1, PageRowState::new()),
    FixedArray::make(1, FixedArray::make(0, PageCellState::new())),
    FixedArray::make(1, None),
    StyleTable::new(),
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
  grid.erase_display(
    TerminalCursorState::new(1, 1),
    CellStyle::new(),
    Complete,
    Off,
    false,
  )
}
