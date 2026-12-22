///|
fn expect_terminal_cell(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState {
  terminal.screen_cell_snapshot(row, col).unwrap()
}

///|
fn expect_row_text(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
  expected : Bytes,
) -> Unit raise {
  for index in 0..<expected.length() {
    guard expect_terminal_cell(terminal, row, index.to_uint16()).codepoint() ==
      expected[index].to_uint() else {
      fail("expected row text")
    }
  }
}

///|
test "stream terminal/applies bytes across split escape writes" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  guard terminal.title() == None &&
    terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 0 &&
    terminal.cursor_visual_style() == Block &&
    !terminal.palette_dirty() &&
    terminal.screen_row_snapshot(24) == None &&
    terminal.screen_cell_snapshot(0, 80) == None else {
    fail("expected default public state")
  }

  stream.next_slice(b"Hello \x1B")
  stream.next_slice(b"[1mBold\x1B[0m")
  assert_eq(terminal.take_effects(), [])

  let row = terminal.screen_row_snapshot(0).unwrap()
  guard row.styled() && row.dirty() else {
    fail("expected row snapshot after split escape writes")
  }
  guard expect_terminal_cell(terminal, 0, 0).codepoint() == b'H'.to_uint() &&
    expect_terminal_cell(terminal, 0, 6).codepoint() == b'B'.to_uint() &&
    terminal.screen_cell_style_snapshot(0, 6).unwrap().bold() &&
    expect_terminal_cell(terminal, 0, 9).codepoint() == b'd'.to_uint() else {
    fail("expected split escape sequence to preserve parser state")
  }
}

///|
test "stream terminal/returns query replies and host effects" {
  let attributes = @vt.DeviceAttributes::new(
    @vt.PrimaryDeviceAttributes::new(Vt420, [AnsiColor, Clipboard]),
    @vt.SecondaryDeviceAttributes::new(Vt420, 100, 7),
    @vt.TertiaryDeviceAttributes::new(9U),
  )
  let terminal = @terminal.Terminal::new(
    color_scheme=Light,
    device_attributes=attributes,
    enquiry=b"ghostty",
    xtversion="ghostty 1.2.3",
  )
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=9U, cell_height_px=18U)

  stream.next(0x07)
  assert_eq(terminal.take_effects(), [RingBell])
  stream.next_slice(
    b"\x1B]2;Hello World\x1B\\\x1B[?7$p\x1B[c\x1B[>c\x1B[=c\x1B[14t\x1B[16t\x1B[18t\x1B[>q\x1B[?996n\x05",
  )

  guard terminal.title() == Some("Hello World") else {
    fail("expected title state")
  }
  assert_eq(terminal.take_effects(), [
    SetTitle("Hello World"),
    WritePty(b"\x1B[?7;1$y"),
    WritePty(b"\x1B[?64;22;52c"),
    WritePty(b"\x1B[>41;100;7c"),
    WritePty(b"\x1BP!|00000009\x1B\\"),
    WritePty(b"\x1B[4;432;720t"),
    WritePty(b"\x1B[6;18;9t"),
    WritePty(b"\x1B[8;24;80t"),
    WritePty(b"\x1BP>|ghostty 1.2.3\x1B\\"),
    WritePty(b"\x1B[?997;2n"),
    WritePty(b"ghostty"),
  ])
  assert_eq(terminal.take_effects(), [])
}

///|
test "stream terminal/uses default fallbacks and palette dirtiness" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(
    b"\x1B[c\x1B[18t\x1B[?996n\x1B[>q\x05\x1B]21;5=rgb:01/02/03\x07A",
  )

  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B[?62;22c"),
    WritePty(b"\x1B[8;24;80t"),
    WritePty(b"\x1BP>|libghostty\x1B\\"),
  ])

  guard terminal.palette_dirty() &&
    expect_terminal_cell(terminal, 0, 0).codepoint() == b'A'.to_uint() else {
    fail("expected palette dirtiness and printable text")
  }
  terminal.clear_palette_dirty()
  guard !terminal.palette_dirty() else {
    fail("expected public palette dirty clear")
  }
}

///|
test "stream terminal/default secondary and tertiary device attributes" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // No device_attributes config is set, so each query takes the cached default
  // reply branch: Primary (`c`), Secondary (`>c`), and Tertiary (`=c`).
  stream.next_slice(b"\x1B[c\x1B[>c\x1B[=c")

  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B[?62;22c"),
    WritePty(b"\x1B[>1;0;0c"),
    WritePty(b"\x1BP!|00000000\x1B\\"),
  ])
}

///|
test "stream terminal/resize updates dimensions and reports size" {
  let terminal = @terminal.Terminal::new()

  terminal.mode_set(SynchronizedOutput, true)
  terminal.mode_set(InBandSizeReports, true)

  terminal.resize(columns=100, rows=40, cell_width_px=9U, cell_height_px=18U)
  guard terminal.columns() == 100 &&
    terminal.rows() == 40 &&
    terminal.width_px() == 900U &&
    terminal.height_px() == 720U &&
    terminal.size() ==
    @vt.Size::new(rows=40, columns=100, cell_width=9U, cell_height=18U) else {
    fail("expected resize dimensions")
  }
  guard !terminal.mode_get(SynchronizedOutput) else {
    fail("expected resize to disable synchronized output")
  }
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B[48;40;100;720;900t")])
}

///|
test "stream terminal/resize rejects zero dimensions and saturates pixels" {
  let terminal = @terminal.Terminal::new()

  let zero_cols_rejected = try {
    terminal.resize(columns=0, rows=24, cell_width_px=9U, cell_height_px=18U)
    false
  } catch {
    InvalidDimensions(columns=0, rows=24) => true
    _ => false
  }
  let zero_rows_rejected = try {
    terminal.resize(columns=80, rows=0, cell_width_px=9U, cell_height_px=18U)
    false
  } catch {
    InvalidDimensions(columns=80, rows=0) => true
    _ => false
  }
  guard zero_cols_rejected && zero_rows_rejected else {
    fail("expected resize invalid-dimensions error")
  }
  terminal.resize(
    columns=100,
    rows=40,
    cell_width_px=0xFFFFFFFF,
    cell_height_px=0xFFFFFFFF,
  )
  assert_eq(terminal.take_effects(), [])
  guard terminal.width_px() == 0xFFFFFFFF && terminal.height_px() == 0xFFFFFFFF else {
    fail("expected saturated pixel dimensions")
  }
}

///|
test "stream terminal/scrollback viewport tracks active screen rows" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  terminal.resize(columns=5, rows=2, cell_width_px=0U, cell_height_px=0U)
  stream.next_slice(b"hello\x1BD\x1BD\x1BD")

  guard terminal.active_screen() == Primary else {
    fail("expected primary screen by default")
  }
  guard terminal.total_rows() == 4U && terminal.scrollback_rows() == 2U else {
    fail("expected scrollback accounting")
  }
  guard expect_terminal_cell(terminal, 0, 0).codepoint() == 0U &&
    expect_terminal_cell(terminal, 1, 0).codepoint() == 0U else {
    fail("expected scrolled viewport bottom to be blank")
  }

  terminal.scroll_viewport_top()
  expect_row_text(terminal, 0, b"hello")

  terminal.scroll_viewport_bottom()
  guard expect_terminal_cell(terminal, 0, 0).codepoint() == 0U else {
    fail("expected viewport bottom after scroll reset")
  }

  terminal.scroll_viewport_delta(-2)
  expect_row_text(terminal, 0, b"hello")
}

///|
test "stream terminal/semantic_prompt_row_range returns None without OSC 133" {
  let terminal = @terminal.Terminal::new()

  // No semantic sequences sent — range should be None for any row.
  guard terminal.semantic_prompt_row_range(0) == None &&
    terminal.semantic_prompt_row_range(1) == None else {
    fail("expected None when no OSC 133 seen")
  }
}

///|
test "stream terminal/combining codepoints accumulate as grapheme extras" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // 'e' (U+0065) followed by combining acute accent (U+0301) → é
  // The accent (U+0301) is zero-width and should be combined onto 'e'.
  stream.next_slice(@utf8.encode("e\u{0301}"))
  let cell = expect_terminal_cell(terminal, 0, 0)
  guard cell.codepoint() == 0x65U &&
    cell.has_grapheme() &&
    terminal.screen_cell_grapheme_codepoints_snapshot(0, 0) == [0x301U] else {
    fail(
      "expected combining accent to be stored as grapheme extra on the base cell",
    )
  }

  // Second combining codepoint appended to same base cell
  stream.next_slice(@utf8.encode("\u{0300}"))
  let cell2 = expect_terminal_cell(terminal, 0, 0)
  guard cell2.codepoint() == 0x65U &&
    terminal.screen_cell_grapheme_codepoints_snapshot(0, 0) == [0x301U, 0x300U] else {
    fail("expected second combining codepoint to accumulate")
  }

  // A new printable character at the next column has no grapheme extras
  stream.next_slice(b"a")
  let cell3 = expect_terminal_cell(terminal, 0, 1)
  guard !cell3.has_grapheme() &&
    terminal.screen_cell_grapheme_codepoints_snapshot(0, 1) == [] else {
    fail("expected adjacent plain cell to have no grapheme extras")
  }
}

///|
test "stream terminal/semantic_prompt_row_range covers prompt and output zones" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  terminal.resize(columns=80, rows=5, cell_width_px=0U, cell_height_px=0U)

  // Row 0: prompt start.
  stream.next_slice(b"\x1B]133;A\x07prompt>")
  // Switch to output mode (cursor.x != 0 so no row override), then \r\n
  // advances to row 1 with cursor_content=Output — apply_semantic_after_newline
  // returns early and row 1 keeps its initial None state.
  stream.next_slice(b"\x1B]133;C\x07\r\n")
  // Rows 1 and 2: output, each \r\n keeps cursor_content=Output → rows stay None.
  stream.next_slice(b"output line 1\r\n")
  stream.next_slice(b"output line 2\r\n")
  // Row 3: second prompt.
  stream.next_slice(b"\x1B]133;A\x07$ ")

  guard terminal.semantic_prompt_row_range(0) ==
    Some(@terminal.RowRange::new(start=0, end=0)) else {
    fail("expected prompt row to map to its own zone")
  }
  // Rows 1 and 2 are both None — one output zone.
  guard terminal.semantic_prompt_row_range(1) ==
    Some(@terminal.RowRange::new(start=1, end=2)) &&
    terminal.semantic_prompt_row_range(2) ==
    Some(@terminal.RowRange::new(start=1, end=2)) else {
    fail("expected output rows to share the same zone")
  }
  guard terminal.semantic_prompt_row_range(3) ==
    Some(@terminal.RowRange::new(start=3, end=3)) else {
    fail("expected second prompt row to map to its own zone")
  }
}

///|
test "stream terminal/mode 2027 still combines zero-width codepoints" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // With grapheme cluster mode (2027) enabled, a zero-width combining mark must
  // still attach to its base cell — upstream Ghostty appends it in the 2027
  // grapheme-segmentation path just as in the legacy path.
  terminal.mode_set(GraphemeCluster, true)
  stream.next_slice(@utf8.encode("e\u{0301}"))
  let cell = expect_terminal_cell(terminal, 0, 0)
  guard cell.codepoint() == b'e'.to_uint() &&
    cell.has_grapheme() &&
    terminal.screen_cell_grapheme_codepoints_snapshot(0, 0) == [0x301U] else {
    fail("expected combining codepoint combined when mode 2027 is on")
  }

  // Same behavior with mode 2027 disabled.
  terminal.mode_set(GraphemeCluster, false)
  stream.next_slice(@utf8.encode("e\u{0301}"))
  let cell2 = expect_terminal_cell(terminal, 0, 1)
  guard cell2.has_grapheme() &&
    terminal.screen_cell_grapheme_codepoints_snapshot(0, 1) == [0x301U] else {
    fail("expected combining codepoint appended when mode 2027 is off")
  }
}

///|
test "stream terminal/semantic_prompt_row_range spans prompt continuation rows" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // 3 rows: row 0 = Prompt, row 1 = PromptContinuation, row 2 = output (None).
  terminal.resize(columns=80, rows=3, cell_width_px=0U, cell_height_px=0U)

  // Row 0: prompt start; \r\n with cursor_content=Prompt triggers
  // apply_semantic_after_newline → row 1 = PromptContinuation.
  stream.next_slice(b"\x1B]133;A\x07line1\r\n")
  // Row 1: explicit continuation marker.
  stream.next_slice(b"\x1B]133;A;k=c\x07line2\r\n")
  // Row 2: output at column 0 — EndInputStartOutput with x=0 overrides row 2
  // back to None.
  stream.next_slice(b"\x1B]133;C\x07output")

  // Rows 0 and 1 share one prompt zone.
  guard terminal.semantic_prompt_row_range(0) ==
    Some(@terminal.RowRange::new(start=0, end=1)) &&
    terminal.semantic_prompt_row_range(1) ==
    Some(@terminal.RowRange::new(start=0, end=1)) else {
    fail("expected prompt and continuation to share zone")
  }
  guard terminal.semantic_prompt_row_range(2) ==
    Some(@terminal.RowRange::new(start=2, end=2)) else {
    fail("expected output row to be its own zone")
  }
}

///|
test "stream terminal/semantic_prompt_row_range is screen-local" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=5, cell_width_px=0U, cell_height_px=0U)

  // Primary screen sees an OSC 133 prompt → it has a semantic zone.
  stream.next_slice(b"\x1B]133;A\x07prompt>")
  guard terminal.semantic_prompt_row_range(0) ==
    Some(@terminal.RowRange::new(start=0, end=0)) else {
    fail("expected primary prompt zone")
  }

  // Enter the alternate screen (fullscreen app). It received no OSC 133, so it
  // must not inherit the primary screen's terminal-wide semantic state: every
  // row query is None rather than a leaked full-screen output zone.
  stream.next_slice(b"\x1B[?1049h")
  guard terminal.active_screen() == Alternate else {
    fail("expected alternate screen after 1049h")
  }
  guard terminal.semantic_prompt_row_range(0) == None &&
    terminal.semantic_prompt_row_range(4) == None else {
    fail("expected no semantic zone leaked onto the alternate screen")
  }

  // Returning to the primary screen restores its semantic state intact.
  stream.next_slice(b"\x1B[?1049l")
  guard terminal.active_screen() == Primary else {
    fail("expected primary screen after 1049l")
  }
  guard terminal.semantic_prompt_row_range(0) ==
    Some(@terminal.RowRange::new(start=0, end=0)) else {
    fail("expected primary semantic zone to survive the alt-screen round trip")
  }
}

///|
test "stream terminal/clearing alternate screen resets its semantic state" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=5, cell_width_px=0U, cell_height_px=0U)

  // Enter the alternate screen and let it emit its own OSC 133 prompt: the
  // alternate screen legitimately has a semantic zone of its own.
  stream.next_slice(b"\x1B[?1049h")
  stream.next_slice(b"\x1B]133;A\x07prompt>")
  guard terminal.semantic_prompt_row_range(0) ==
    Some(@terminal.RowRange::new(start=0, end=0)) else {
    fail("expected alternate screen to track its own prompt zone")
  }

  // Leave and re-enter: ?1049h clears the alternate screen, which wipes its
  // per-row markers. The reused, now-blank alternate session must not keep the
  // previous session's seen()=true and report a phantom output zone.
  stream.next_slice(b"\x1B[?1049l")
  stream.next_slice(b"\x1B[?1049h")
  guard terminal.active_screen() == Alternate else {
    fail("expected alternate screen after re-entry")
  }
  guard terminal.semantic_prompt_row_range(0) == None &&
    terminal.semantic_prompt_row_range(4) == None else {
    fail("expected cleared alternate screen to carry no semantic zone")
  }
}

///|
test "stream terminal/copied default cell is not reported as styled" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // Plain default text followed by a bold cell.
  stream.next_slice(b"A\x1B[1mB\x1B[0m")

  // has_styling() compares the style value (`!is_default()`), not object
  // identity, so it must be false for the unstyled cell (regression: an
  // identity-only check reported every copied default cell as styled) and true
  // for the bold one.
  let plain = expect_terminal_cell(terminal, 0, 0)
  let bold = expect_terminal_cell(terminal, 0, 1)
  guard !plain.has_styling() && bold.has_styling() else {
    fail("expected copied default cell unstyled and bold cell styled")
  }
}

///|
test "stream terminal/grapheme_codepoints visible through row iterator" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  let render = @terminal.RenderState::new()

  // Write 'n' + combining tilde (U+0303) → ñ
  stream.next_slice(@utf8.encode("n\u{0303}"))
  render.update(terminal)

  let iter = render.row_iterator()
  guard iter.next() else { fail("expected at least one row") }
  let cells = iter.cells().unwrap()
  guard cells.next() else { fail("expected at least one cell") }
  let cell = cells.cell().unwrap()
  guard cell.codepoint() == b'n'.to_uint() &&
    cell.has_grapheme() &&
    cells.cell_grapheme_codepoints() == [0x303U] else {
    fail("expected grapheme codepoints accessible through render row iterator")
  }
}

///|
test "stream terminal/emoji skin-tone modifier combines onto base emoji" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // 👍 (U+1F44D, wide) + 🏽 (U+1F3FD, skin-tone modifier). wcwidth reports the
  // modifier as wide, but it must extend the base emoji's grapheme cluster, not
  // land in its own cell.
  stream.next_slice(@utf8.encode("👍🏽"))
  let cell = expect_terminal_cell(terminal, 0, 0)
  guard cell.codepoint() == 0x1F44DU &&
    cell.has_grapheme() &&
    terminal.screen_cell_grapheme_codepoints_snapshot(0, 0) == [0x1F3FDU] else {
    fail("expected skin-tone modifier combined onto the base emoji")
  }

  // The modifier consumed no cell of its own: the next character lands at
  // column 2 (after the wide emoji + its spacer tail), not column 4.
  stream.next_slice(b"X")
  guard expect_terminal_cell(terminal, 0, 2).codepoint() == b'X'.to_uint() else {
    fail("expected the skin-tone modifier not to occupy its own cell")
  }
}

///|
test "stream terminal/emoji variation selector does not widen a narrow base" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  // ❤ (U+2764, narrow) + VS16 (U+FE0F, emoji presentation) + X. VS16 would make
  // the cluster render width-2, but we do not re-width an already-placed narrow
  // cell; dropping the selector keeps the grid cell and the emitted text the
  // same width, so a formatter round-trip cannot overlap the next column.
  stream.next_slice(@utf8.encode("\u{2764}\u{FE0F}X"))
  let base = expect_terminal_cell(terminal, 0, 0)
  guard base.codepoint() == 0x2764U && !base.has_grapheme() else {
    fail("expected the width-changing VS16 to be dropped on a narrow base")
  }

  // The base consumed a single column, so X is its immediate neighbour.
  guard expect_terminal_cell(terminal, 0, 1).codepoint() == b'X'.to_uint() else {
    fail("expected X adjacent to the narrow base")
  }
}
