// Black-box scrollback behaviour tests, driving Terminal through escape
// sequences and reading back the buffer via the public snapshot API. These
// guard the deque-based history and circular active-grid row order (a scroll
// hands row buffers to history while their physical slots are reused, so
// aliasing/ordering bugs would surface here) independently of renderer state.
//
// screen_cell_snapshot reads the current VIEWPORT (rows 0..height-1):
// scroll_viewport_top() exposes the oldest rows (top of history),
// scroll_viewport_bottom() exposes the active screen.

///|
/// Codepoint at column 0 of viewport row `row`.
fn view_cp0(term : @terminal.Terminal, row : Int32) -> UInt32 {
  term.screen_cell_snapshot(row.to_uint16(), 0).unwrap().codepoint()
}

///|
/// A fresh terminal sized to cols x rows.
fn sized_terminal(cols : Int32, rows : Int32) -> @terminal.Terminal raise {
  let term = @terminal.Terminal::new()
  term.resize(
    columns=cols.to_uint16(),
    rows=rows.to_uint16(),
    cell_width_px=8U,
    cell_height_px=16U,
  )
  term
}

///|
test "scrollback/lines scroll into history in order" {
  let term = sized_terminal(10, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"A\r\nB\r\nC\r\nD\r\nE\r\nF")
  // 3-row screen: A,B,C scroll into history, D,E,F stay on screen.
  assert_eq(term.scrollback_rows(), 3U)
  assert_eq(term.total_rows(), 6U)
  term.scroll_viewport_bottom()
  assert_eq(view_cp0(term, 0), b'D'.to_uint())
  assert_eq(view_cp0(term, 1), b'E'.to_uint())
  assert_eq(view_cp0(term, 2), b'F'.to_uint())
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'A'.to_uint())
  assert_eq(view_cp0(term, 1), b'B'.to_uint())
  assert_eq(view_cp0(term, 2), b'C'.to_uint())
}

///|
test "scrollback/active screen edits do not corrupt history" {
  let term = sized_terminal(10, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"A\r\nB\r\nC\r\nD\r\nE\r\nF")
  // Overwrite the whole active screen in place; history must be untouched.
  // This is the regression guard for circular-row reuse: a harvested line stays
  // in history while its former physical slot becomes a new active blank row,
  // so a stale alias would let a screen edit leak into scrollback.
  stream.next_slice(b"\x1b[H1\r\n2\r\n3")
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'A'.to_uint())
  assert_eq(view_cp0(term, 1), b'B'.to_uint())
  assert_eq(view_cp0(term, 2), b'C'.to_uint())
  term.scroll_viewport_bottom()
  assert_eq(view_cp0(term, 0), b'1'.to_uint())
  assert_eq(view_cp0(term, 2), b'3'.to_uint())
}

///|
test "scrollback/multi-line scroll up preserves order and clears tail" {
  let term = sized_terminal(10, 4)
  let stream = term.vt_stream()
  stream.next_slice(b"A\r\nB\r\nC\r\nD")
  assert_eq(term.scrollback_rows(), 0U)
  // Scroll up by 2 at once: the count>1 path is where an in-place clear of an
  // aliased scrolled-in row would corrupt a moved row.
  stream.next_slice(b"\x1b[2S")
  assert_eq(term.scrollback_rows(), 2U)
  // Active screen: C,D then two blank rows.
  term.scroll_viewport_bottom()
  assert_eq(view_cp0(term, 0), b'C'.to_uint())
  assert_eq(view_cp0(term, 1), b'D'.to_uint())
  assert_eq(term.screen_cell_snapshot(2, 0).unwrap().is_empty(), true)
  assert_eq(term.screen_cell_snapshot(3, 0).unwrap().is_empty(), true)
  // Top of the buffer: A,B (history) then C,D.
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'A'.to_uint())
  assert_eq(view_cp0(term, 1), b'B'.to_uint())
  assert_eq(view_cp0(term, 2), b'C'.to_uint())
  assert_eq(view_cp0(term, 3), b'D'.to_uint())
}

///|
test "scrollback/alternate screen accumulates no history" {
  let term = sized_terminal(10, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"\x1b[?1049h")
  stream.next_slice(b"A\r\nB\r\nC\r\nD\r\nE\r\nF")
  // The alternate screen has no scrollback; scrolling there must not grow it.
  assert_eq(term.scrollback_rows(), 0U)
}

///|
test "scrollback/wide character survives scroll into history" {
  let term = sized_terminal(10, 2)
  let stream = term.vt_stream()
  // "中" (a wide CJK cell) then enough newlines to push it into history.
  stream.next_slice(b"\xE4\xB8\xAD\r\nx\r\ny\r\nz")
  term.scroll_viewport_top()
  let head = term.screen_cell_snapshot(0, 0).unwrap()
  assert_eq(head.codepoint(), 0x4E2D)
  guard head.wide() == Wide else {
    fail("expected wide head cell preserved in scrollback")
  }
  guard term.screen_cell_snapshot(0, 1).unwrap().wide() == SpacerTail else {
    fail("expected spacer tail after wide cell in scrollback")
  }
}

///|
test "scrollback/trailing spacer head survives scroll into history" {
  // Regression for the zero-copy enqueue. A wide character that cannot fit in
  // the last column leaves a trailing SpacerHead and wraps. When that row
  // scrolls off its cells are *moved* (shared) into the history row, and the
  // grid shift that immediately follows calls row_will_be_shifted on it — which
  // for a trailing SpacerHead clears that cell in place. With the shared array
  // that would corrupt the just-captured scrollback row, so the full-width
  // shift must skip the cleanup of rows it fully replaces. (The wide char at
  // column 0 is covered above; this guards the right-edge SpacerHead.)
  let term = sized_terminal(2, 2)
  let stream = term.vt_stream()
  // "x" then a wide emoji that can't fit in the last column: SpacerHead at col 1,
  // emoji wraps to row 1. The newline pushes the SpacerHead row into history.
  stream.next_slice(b"x\xF0\x9F\x98\x80\r\n")
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'x'.to_uint())
  guard term.screen_cell_snapshot(0, 1).unwrap().wide() == SpacerHead else {
    fail("trailing SpacerHead was cleared in the captured scrollback row")
  }
}

///|
test "scrollback/reflow on resize preserves history content" {
  let term = sized_terminal(10, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"A\r\nB\r\nC\r\nD\r\nE")
  assert_eq(term.scrollback_rows(), 2U)
  // Narrowing the columns rebuilds the buffer through reflow
  // (`screen_grid_from_rows`); short single-char rows must survive intact.
  term.resize(columns=8, rows=3, cell_width_px=8U, cell_height_px=16U)
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'A'.to_uint())
  assert_eq(view_cp0(term, 1), b'B'.to_uint())
  assert_eq(view_cp0(term, 2), b'C'.to_uint())
  term.scroll_viewport_bottom()
  assert_eq(view_cp0(term, 2), b'E'.to_uint())
}

///|
test "scrollback/wrapped origin survives row resize then column reflow" {
  let term = sized_terminal(6, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"A\r\nB\r\nC\r\nD")
  // The line feed before D rotates the three-row active grid once. Growing only
  // rows pulls A back from history without column reflow.
  term.resize(columns=6, rows=4, cell_width_px=8U, cell_height_px=16U)
  term.scroll_viewport_bottom()
  assert_eq(view_cp0(term, 0), b'A'.to_uint())
  assert_eq(view_cp0(term, 1), b'B'.to_uint())
  assert_eq(view_cp0(term, 2), b'C'.to_uint())
  assert_eq(view_cp0(term, 3), b'D'.to_uint())

  // A column change rebuilds the grid through reflow; it must consume the same
  // logical order even though the source grid had a non-zero origin.
  term.resize(columns=4, rows=4, cell_width_px=8U, cell_height_px=16U)
  term.scroll_viewport_bottom()
  assert_eq(view_cp0(term, 0), b'A'.to_uint())
  assert_eq(view_cp0(term, 1), b'B'.to_uint())
  assert_eq(view_cp0(term, 2), b'C'.to_uint())
  assert_eq(view_cp0(term, 3), b'D'.to_uint())
}

///|
test "scrollback/primary and alternate keep independent wrapped origins" {
  let term = sized_terminal(6, 3)
  let stream = term.vt_stream()
  stream.next_slice(b"A\r\nB\r\nC\r\nD")

  // Mode 47 switches without clearing, so the alternate grid can wrap
  // independently and remain inspectable after returning to primary.
  stream.next_slice(b"\x1b[?47h\x1b[H")
  stream.next_slice(b"X\r\nY\r\nZ\r\nW")
  stream.next_slice(b"\x1b[?47l")
  assert_eq(view_cp0(term, 0), b'B'.to_uint())
  assert_eq(view_cp0(term, 1), b'C'.to_uint())
  assert_eq(view_cp0(term, 2), b'D'.to_uint())

  stream.next_slice(b"\x1b[?47h")
  assert_eq(view_cp0(term, 0), b'Y'.to_uint())
  assert_eq(view_cp0(term, 1), b'Z'.to_uint())
  assert_eq(view_cp0(term, 2), b'W'.to_uint())
  stream.next_slice(b"\x1b[?47l")
}

///|
test "scrollback/index at bottom of top attached partial scroll region captures scrollback" {
  let term = sized_terminal(5, 5)
  let stream = term.vt_stream()
  stream.next_slice(b"1\r\n2\r\n3")
  stream.next_slice(b"\x1B[1;3r\x1B[3;1H\nY")
  assert_eq(term.scrollback_rows(), 1U)
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'1'.to_uint())
}

///|
test "scrollback/scroll up in top attached partial scroll region captures scrollback" {
  let term = sized_terminal(5, 5)
  let stream = term.vt_stream()
  stream.next_slice(b"1\r\n2\r\n3")
  stream.next_slice(b"\x1B[1;3r\x1B[1S")
  assert_eq(term.scrollback_rows(), 1U)
  term.scroll_viewport_top()
  assert_eq(view_cp0(term, 0), b'1'.to_uint())
}
