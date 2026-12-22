///|
fn ascii_string(byte : Byte, count : Int32) -> String {
  let out = StringBuilder(capacity=count)
  let ch = byte.to_int().unsafe_to_char()
  for _ in 0..<count {
    out.write_char(ch)
  }
  out.to_string()
}

///|
fn fill_ascii(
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
}

///|
test "terminal wb/unexposed sub-state dispatch wiring" {
  let state = Terminal::new()
  let stream = state.vt_stream()

  guard state.display_state.status_display() == Main &&
    state.display_state.mouse_shape() == Text &&
    state.protected_state.mode() == Off &&
    !state.protected_state.cursor_protected() &&
    state.input_flags.mouse_shift_capture == None &&
    state.metadata.shell_redraws_prompt() == Enabled else {
    fail("expected default unexposed sub-states")
  }

  stream.next_slice(b"\x1BV")
  guard state.protected_state.mode() == Iso &&
    state.protected_state.cursor_protected() else {
    fail("expected ISO protected mode")
  }
  stream.next_slice(b"\x1BW")
  guard state.protected_state.mode() == Iso &&
    !state.protected_state.cursor_protected() else {
    fail("expected protected mode off to preserve last non-off mode")
  }

  stream.next_slice(
    b"\x1B[1$}\x1B]22;pointer\x07\x1B[>1s\x1B]133;A;click_events=1;redraw=0\x07",
  )
  guard state.display_state.status_display() == StatusLine &&
    state.display_state.mouse_shape() == Pointer &&
    state.input_flags.mouse_shift_capture == Some(true) &&
    state.screen.semantic.click() == ClickEvents &&
    state.metadata.shell_redraws_prompt() == Disabled else {
    fail("expected display, shift-capture, click-mode, and redraw wiring")
  }

  stream.next_slice(b"\x1B]133;N;redraw=last\x07")
  guard state.metadata.shell_redraws_prompt() == Last else {
    fail("expected redraw=last metadata")
  }

  // Single-shift charset survives save/restore cursor.
  stream.next_slice(b"\x1BN\x1B7\x1B8")
  guard state.charset.single_shift() == Some(G2) else {
    fail("expected single-shift charset to survive cursor save/restore")
  }
}

///|
test "terminal wb/covers out-of-bounds and defensive helper guards" {
  let state = Terminal::new()
  fill_ascii(state.screen.grid, 0, [b'A', b'B', b'C'])
  guard state.apply(ReverseIndex) else {
    fail("expected reverse index to be handled")
  }

  state.hyperlink.start("https://example.com", None)
  state.hyperlink.end()
  guard state.active_hyperlink() == None else {
    fail("expected inactive hyperlink state to stay safe")
  }

  state.screen.cursor.set_y(0)
  state.screen.semantic.start_input(false)
  state.apply_semantic_after_newline()
  guard state.screen_row_snapshot(0).unwrap().semantic_prompt() ==
    PromptContinuation else {
    fail("expected semantic continuation on in-bounds newline")
  }

  state.screen.cursor.set_y(state.screen.grid.rows())
  state.screen.semantic.set_row_prompt(Prompt)
  state.sync_current_row_prompt()
  state.screen.semantic.start_input(false)
  state.apply_semantic_after_newline()
  state.apply_semantic_prompt(@vt.SemanticPrompt::new(EndInputStartOutput, []))
  state.apply_semantic_prompt(@vt.SemanticPrompt::new(PromptStart, []))

  state.previous_char = Some(0U)
  state.print_repeat(1)

  state.modes = state.modes.set(ReverseWrap, true)
  state.screen.cursor.set_xy(0, state.screen.grid.rows() + 1)
  state.cursor_left(@vt.CursorMovement::new(2))
}

///|
test "terminal wb/a full clear reclaims the intern id space" {
  let state = Terminal::new()
  state.mode_set(AltScreenSaveCursorClearEnter, true)
  let first_style_table = state.screen.grid.style_table()
  let first_hyperlink_table = state.screen.grid.hyperlink_table()
  let first_grapheme_table = state.screen.grid.grapheme_table()

  let a = @screen.CellStyle::new().apply_attribute(Color256Bg(1))
  let b = @screen.CellStyle::new().apply_attribute(Color256Bg(2))
  let c = @screen.CellStyle::new().apply_attribute(Color256Bg(3))
  state.screen.grid.write_cell(
    0,
    0,
    b'A'.to_uint(),
    Narrow,
    a,
    false,
    Output,
    None,
  )
  state.screen.grid.write_cell(
    0,
    1,
    b'B'.to_uint(),
    Narrow,
    b,
    false,
    Output,
    None,
  )
  state.screen.grid.write_cell(
    0,
    2,
    b'C'.to_uint(),
    Narrow,
    c,
    false,
    Output,
    None,
  )
  guard state.screen.grid.style_table().length() > 1 else {
    fail("expected distinct styles to grow the alt-screen style table")
  }

  state.mode_set(AltScreenSaveCursorClearEnter, false)
  state.mode_set(AltScreenSaveCursorClearEnter, true)
  guard state.screen.grid.style_table().length() == 1 else {
    fail("expected a full clear to reclaim the style id space")
  }
  guard !physical_equal(state.screen.grid.style_table(), first_style_table) &&
    !physical_equal(state.screen.grid.hyperlink_table(), first_hyperlink_table) &&
    !physical_equal(state.screen.grid.grapheme_table(), first_grapheme_table) else {
    fail("expected the clear to swap in fresh intern tables")
  }
}

///|
test "terminal wb/cached size reports, known_mode_reports parity, and truncate_utf8" {
  let state = Terminal::new()
  let stream = state.vt_stream()

  guard state.cached_csi14t is None &&
    state.cached_csi16t is None &&
    state.cached_csi18t is None else {
    fail("expected size report caches to start empty")
  }
  stream.next_slice(b"\x1B[14t\x1B[16t\x1B[18t")
  let initial = state.take_effects()
  guard initial ==
    [
      WritePty(b"\x1B[4;0;0t"),
      WritePty(b"\x1B[6;0;0t"),
      WritePty(b"\x1B[8;24;80t"),
    ] &&
    state.cached_csi14t is Some(_) &&
    state.cached_csi16t is Some(_) &&
    state.cached_csi18t is Some(_) else {
    fail("expected initial size reports to populate caches")
  }

  state.resize(columns=80, rows=24, cell_width_px=8U, cell_height_px=16U)
  guard state.cached_csi14t is None &&
    state.cached_csi16t is None &&
    state.cached_csi18t is None else {
    fail("expected pixel resize to invalidate size report caches")
  }
  stream.next_slice(b"\x1B[14t\x1B[16t\x1B[18t\x1B[18t")
  guard state.take_effects() ==
    [
      WritePty(b"\x1B[4;384;640t"),
      WritePty(b"\x1B[6;16;8t"),
      WritePty(b"\x1B[8;24;80t"),
      WritePty(b"\x1B[8;24;80t"),
    ] else {
    fail("expected updated size reports after pixel resize")
  }

  state.resize(columns=100, rows=30, cell_width_px=8U, cell_height_px=16U)
  stream.next_slice(b"\x1B[14t\x1B[18t")
  guard state.take_effects() ==
    [WritePty(b"\x1B[4;480;800t"), WritePty(b"\x1B[8;30;100t")] else {
    fail("expected updated size reports after grid resize")
  }

  let modes : Array[@vt.Mode] = [
    DisableKeyboard,
    Insert,
    SendReceiveMode,
    Linefeed,
    CursorKeys,
    Mode132Column,
    SlowScroll,
    ReverseColors,
    Origin,
    Wraparound,
    Autorepeat,
    MouseEventX10,
    CursorBlinking,
    CursorVisible,
    EnableMode3,
    ReverseWrap,
    AltScreenLegacy,
    KeypadKeys,
    BackarrowKeyMode,
    EnableLeftAndRightMargin,
    MouseEventNormal,
    MouseEventButton,
    MouseEventAny,
    FocusEvent,
    MouseFormatUtf8,
    MouseFormatSgr,
    MouseAlternateScroll,
    MouseFormatUrxvt,
    MouseFormatSgrPixels,
    IgnoreKeypadWithNumlock,
    AltEscPrefix,
    AltSendsEscape,
    ReverseWrapExtended,
    AltScreen,
    SaveCursor,
    AltScreenSaveCursorClearEnter,
    BracketedPaste,
    SynchronizedOutput,
    GraphemeCluster,
    ReportColorScheme,
    InBandSizeReports,
  ]
  for mode in modes {
    for enabled in [false, true] {
      state.modes = state.modes.set(mode, enabled)
      state.request_mode(mode)
      let expected = state.modes.get_report(mode.tag()).encode()
      guard state.take_effects() == [WritePty(expected)] else {
        fail("expected known_mode_reports to match Report::encode")
      }
    }
  }

  assert_eq(truncate_utf8("ab🎉cd", 5), "ab")
  assert_eq(truncate_utf8("ab🎉cd", 6), "ab🎉")
  let short_title = "build step 42"
  guard truncate_utf8(short_title, MaxTitleBytes) == short_title else {
    fail("expected short title unchanged")
  }
  let medium_ascii = ascii_string(b'a', 500)
  guard truncate_utf8(medium_ascii, MaxTitleBytes) == medium_ascii else {
    fail("expected 500-byte ASCII title unchanged")
  }
  let long_cjk = StringBuilder(capacity=400)
  for _ in 0..<400 {
    long_cjk.write_char('中')
  }
  let truncated = truncate_utf8(long_cjk.to_string(), MaxTitleBytes)
  guard @utf8.encode(truncated).length() == 1023 else {
    fail("expected CJK title truncated cleanly to 341 chars (1023 UTF-8 bytes)")
  }
}
