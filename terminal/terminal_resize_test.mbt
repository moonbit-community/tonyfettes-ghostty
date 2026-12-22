///|
fn new_terminal(
  cols : @screen.CellCountInt,
  rows : @screen.CellCountInt,
) -> @terminal.Terminal raise {
  let term = @terminal.Terminal::new()
  term.resize(cols, rows, 0U, 0U)
  term
}

///|
fn plain_format(term : @terminal.Terminal) -> Bytes {
  @terminal.Formatter::new(
    term,
    @terminal.FormatterOptions::new(Plain, trim=true),
  ).format()
}

///|
fn cell_codepoint(
  term : @terminal.Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> UInt32 {
  term.screen_cell_snapshot(row, col).unwrap().codepoint()
}

///|
fn cell_wide(
  term : @terminal.Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellWide {
  term.screen_cell_snapshot(row, col).unwrap().wide()
}

///|
test "resize preserves active contents" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abc")
  assert_eq(plain_format(term), b"abc")
  term.resize(10, 3, 0U, 0U)
  assert_eq(plain_format(term), b"abc")
}

///|
test "resize preserves scrollback contents" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"1\r\n2\r\n3\r\n4")
  assert_eq(term.scrollback_rows(), 1U)
  term.resize(10, 3, 0U, 0U)
  assert_eq(term.scrollback_rows(), 1U)
  term.scroll_viewport_top()
  assert_eq(cell_codepoint(term, 0, 0), b'1'.to_uint())
}

///|
test "resize reflow narrow scrollback stays visible" {
  let term = new_terminal(8, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abcdefgh\r\nzz\r\n333\r\n444\r\n555")
  term.resize(4, 3, 0U, 0U)
  guard term.scrollback_rows() > 0U else {
    fail("expected scrollback rows after resize")
  }
  term.scroll_viewport_top()
  assert_eq(cell_codepoint(term, 0, 0), b'a'.to_uint())
}

///|
test "resize preserves cursor on tracked blank trailing row" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abc\r\n")
  assert_eq(term.cursor_x(), 0)
  assert_eq(term.cursor_y(), 1)
  term.resize(3, 3, 0U, 0U)
  assert_eq(term.cursor_x(), 0)
  assert_eq(term.cursor_y(), 1)
}

///|
test "resize clamps deferred blank row cursor to resized row width" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abc\r\n\x1B[3;5H")
  assert_eq(term.cursor_x(), 4)
  assert_eq(term.cursor_y(), 2)
  term.resize(3, 3, 0U, 0U)
  assert_eq(term.cursor_x(), 2)
  assert_eq(term.cursor_y(), 2)
}

///|
test "resize reflow marks prompt continuations" {
  let term = new_terminal(6, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"\x1B]133;A\x07abcdef")
  term.resize(3, 3, 0U, 0U)
  let prompt = term.screen_row_snapshot(0).unwrap()
  let continuation = term.screen_row_snapshot(1).unwrap()
  guard prompt.wrap() && prompt.semantic_prompt() == Prompt else {
    fail("expected first reflowed row to remain the primary prompt")
  }
  guard continuation.wrap_continuation() &&
    continuation.semantic_prompt() == PromptContinuation else {
    fail("expected reflowed row to become a prompt continuation")
  }
}

///|
test "resize row shrink keeps tracked blank cursor row visible" {
  let term = new_terminal(5, 5)
  let stream = term.vt_stream()
  stream.next_slice(b"abc\r\n")
  assert_eq(term.cursor_x(), 0)
  assert_eq(term.cursor_y(), 1)
  term.resize(5, 2, 0U, 0U)
  assert_eq(term.cursor_x(), 0)
  assert_eq(term.cursor_y(), 1)
  assert_eq(plain_format(term), b"abc")
}

///|
test "resize row grow at bottom pulls scrollback into active area" {
  let term = new_terminal(5, 2)
  let stream = term.vt_stream()
  stream.next_slice(b"1\r\n2\r\n3")
  assert_eq(term.scrollback_rows(), 1U)
  assert_eq(term.cursor_y(), 1)
  term.resize(5, 3, 0U, 0U)
  assert_eq(term.scrollback_rows(), 0U)
  assert_eq(cell_codepoint(term, 0, 0), b'1'.to_uint())
  assert_eq(cell_codepoint(term, 1, 0), b'2'.to_uint())
  assert_eq(cell_codepoint(term, 2, 0), b'3'.to_uint())
}

///|
test "resize row grow above bottom preserves active y without pulling scrollback" {
  let term = new_terminal(5, 2)
  let stream = term.vt_stream()
  stream.next_slice(b"1\r\n2\r\n3")
  stream.next_slice(b"\x1B[H")
  assert_eq(term.scrollback_rows(), 1U)
  assert_eq(term.cursor_y(), 0)
  term.resize(5, 3, 0U, 0U)
  assert_eq(term.scrollback_rows(), 1U)
  assert_eq(cell_codepoint(term, 0, 0), b'2'.to_uint())
  assert_eq(cell_codepoint(term, 1, 0), b'3'.to_uint())
  assert_eq(cell_codepoint(term, 2, 0), 0U)
}

///|
test "resize reflow grow columns pads below preserved cursor" {
  let term = new_terminal(3, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"1\r\n2\r\n3\r\n4")
  assert_eq(term.scrollback_rows(), 1U)
  stream.next_slice(b"\x1B[2J\x1B[Habc")
  assert_eq(term.cursor_x(), 2)
  assert_eq(term.cursor_y(), 0)
  assert_eq(term.scrollback_rows(), 1U)
  term.resize(6, 3, 0U, 0U)
  assert_eq(term.cursor_x(), 2)
  assert_eq(term.cursor_y(), 0)
  assert_eq(term.scrollback_rows(), 1U)
}

///|
test "resize alternate screen keeps 1049 saved primary cursor" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"\x1B[2;5H")
  assert_eq(term.cursor_x(), 4)
  assert_eq(term.cursor_y(), 1)
  stream.next_slice(b"\x1B[?1049h")
  assert_true(term.active_screen() == Alternate)
  stream.next_slice(b"\x1B[Halt")
  term.resize(3, 3, 0U, 0U)
  stream.next_slice(b"\x1B[?1049l")
  assert_true(term.active_screen() == Primary)
  assert_eq(term.cursor_x(), 2)
  assert_eq(term.cursor_y(), 1)
}

///|
test "resize preserves primary and alternate screen contents" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"pri")
  stream.next_slice(b"\x1B[?1049h")
  assert_true(term.active_screen() == Alternate)
  stream.next_slice(b"\x1B[Halt")
  term.resize(10, 3, 0U, 0U)
  assert_true(term.active_screen() == Alternate)
  assert_eq(plain_format(term), b"alt")
  stream.next_slice(b"\x1B[?1049l")
  assert_true(term.active_screen() == Primary)
  assert_eq(plain_format(term), b"pri")
}

///|
test "resize reflows active contents to fewer columns" {
  let term = new_terminal(5, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abcdef")
  term.resize(3, 3, 0U, 0U)
  assert_eq(cell_codepoint(term, 0, 0), 0x61U)
  assert_eq(cell_codepoint(term, 0, 1), 0x62U)
  assert_eq(cell_codepoint(term, 0, 2), 0x63U)
  assert_eq(cell_codepoint(term, 1, 0), 0x64U)
  assert_eq(cell_codepoint(term, 1, 1), 0x65U)
  assert_eq(cell_codepoint(term, 1, 2), 0x66U)
}

///|
test "resize reflows soft wrapped active contents to more columns" {
  let term = new_terminal(3, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abcdef")
  term.resize(6, 3, 0U, 0U)
  assert_eq(cell_codepoint(term, 0, 0), 0x61U)
  assert_eq(cell_codepoint(term, 0, 1), 0x62U)
  assert_eq(cell_codepoint(term, 0, 2), 0x63U)
  assert_eq(cell_codepoint(term, 0, 3), 0x64U)
  assert_eq(cell_codepoint(term, 0, 4), 0x65U)
  assert_eq(cell_codepoint(term, 0, 5), 0x66U)
}

///|
test "resize reflow more columns remaps pending wrap cursor" {
  let term = new_terminal(3, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abcdef")
  assert_eq(term.cursor_x(), 2)
  assert_eq(term.cursor_y(), 1)
  assert_eq(term.cursor_pending_wrap(), true)
  term.resize(6, 3, 0U, 0U)
  assert_eq(term.cursor_x(), 5)
  assert_eq(term.cursor_y(), 0)
  assert_eq(term.cursor_pending_wrap(), true)
}

///|
test "resize reflow more columns remaps saved cursor" {
  let term = new_terminal(3, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"abcdef\x1B7")
  term.resize(6, 3, 0U, 0U)
  stream.next_slice(b"\x1B[H\x1B8")
  assert_eq(term.cursor_x(), 5)
  assert_eq(term.cursor_y(), 0)
  assert_eq(term.cursor_pending_wrap(), true)
}

///|
test "resize reflow to one column eliminates wide character" {
  let term = new_terminal(2, 1)
  let stream = term.vt_stream()
  stream.next_slice(b"\xF0\x9F\x98\x80")
  term.resize(1, 1, 0U, 0U)
  assert_eq(cell_codepoint(term, 0, 0), 0U)
  assert_true(cell_wide(term, 0, 0) == Narrow)
}

///|
test "resize reflow wraps wide character with spacer head" {
  let term = new_terminal(3, 2)
  let stream = term.vt_stream()
  stream.next_slice(b"x\xF0\x9F\x98\x80")
  term.resize(2, 2, 0U, 0U)
  assert_eq(cell_codepoint(term, 0, 0), 0x78U)
  assert_true(cell_wide(term, 0, 0) == Narrow)
  assert_eq(cell_codepoint(term, 0, 1), 0U)
  assert_true(cell_wide(term, 0, 1) == SpacerHead)
  assert_eq(cell_codepoint(term, 1, 0), 0x1F600U)
  assert_true(cell_wide(term, 1, 0) == Wide)
  assert_eq(cell_codepoint(term, 1, 1), 0U)
  assert_true(cell_wide(term, 1, 1) == SpacerTail)
}

///|
test "resize reflow wide retry preserves saved cursor on wide cell" {
  let term = new_terminal(3, 2)
  let stream = term.vt_stream()
  stream.next_slice(b"x\x1B7\xF0\x9F\x98\x80")
  term.resize(2, 2, 0U, 0U)
  stream.next_slice(b"\x1B[H\x1B8")
  assert_eq(term.cursor_x(), 0)
  assert_eq(term.cursor_y(), 1)
}
