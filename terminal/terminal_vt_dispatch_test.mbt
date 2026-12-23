///|
fn repeat_ascii_string(byte : Byte, count : Int32) -> String {
  let out = StringBuilder(capacity=count)
  let ch = byte.to_int().unsafe_to_char()
  for _ in 0..<count {
    out.write_char(ch)
  }
  out.to_string()
}

///|
fn feed_vt(terminal : @terminal.Terminal, bytes : Bytes) -> Unit {
  terminal.vt_stream().next_slice(bytes)
}

///|
fn snap_row(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
) -> @screen.PageRowState {
  terminal.screen_row_snapshot(row).unwrap()
}

///|
fn snap_cell(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState {
  terminal.screen_cell_snapshot(row, col).unwrap()
}

///|
fn snap_style(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.CellStyle {
  terminal.screen_cell_style_snapshot(row, col).unwrap()
}

///|
test "terminal vt dispatch/applies printable semantic hyperlink actions" {
  let terminal = @terminal.Terminal::new()
  feed_vt(
    terminal, b"\x1B]133;A;click_events=1\x07\x1B[1;46m\x1B]8;;https://example.com\x07A\x1B[2b\x1B]8;;\x07B",
  )

  let row = snap_row(terminal, 0)
  guard row.semantic_prompt() == Prompt &&
    row.styled() &&
    row.hyperlink() &&
    row.dirty() else {
    fail("expected printed row metadata")
  }

  let first = snap_cell(terminal, 0, 0)
  let first_style = snap_style(terminal, 0, 0)
  guard first.codepoint() == b'A'.to_uint() &&
    first.semantic_content() == Prompt &&
    first_style.bold() &&
    first_style.bg_color().palette_index() == Some(@color.Name::Cyan.code()) else {
    fail("expected first cell style and semantic metadata")
  }
  let first_link_ok = match terminal.screen_cell_hyperlink_snapshot(0, 0) {
    Some(link) =>
      link.uri() == "https://example.com" &&
      link.explicit_id() == None &&
      link.implicit_id() == Some(0)
    None => false
  }
  guard first_link_ok else { fail("expected implicit hyperlink metadata") }

  guard snap_cell(terminal, 0, 1).codepoint() == b'A'.to_uint() &&
    snap_cell(terminal, 0, 2).codepoint() == b'A'.to_uint() &&
    snap_cell(terminal, 0, 3).codepoint() == b'B'.to_uint() &&
    terminal.screen_cell_hyperlink_snapshot(0, 3) == None else {
    fail("expected repeat-print and hyperlink end behavior")
  }
}

///|
test "terminal vt dispatch/switches screens and restores cursor modes" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"\x1B[4;8H")

  // Resetting legacy alt-screen while already on Primary is a no-op.
  terminal.mode_set(AltScreenLegacy, false)
  guard terminal.active_screen() == Primary else {
    fail("expected switching to same screen to stay on primary")
  }

  terminal.mode_set(AltScreenLegacy, true)
  guard terminal.active_screen() == Alternate &&
    terminal.cursor_x() == 7 &&
    terminal.cursor_y() == 3 else {
    fail("expected legacy alt-screen switch to copy cursor")
  }

  feed_vt(terminal, b"\x1B[2;2H")
  terminal.mode_set(AltScreenLegacy, false)
  guard terminal.active_screen() == Primary &&
    terminal.cursor_x() == 1 &&
    terminal.cursor_y() == 1 else {
    fail("expected legacy alt-screen exit to copy alternate cursor state")
  }

  terminal.mode_set(AltScreen, true)
  feed_vt(terminal, b"\x1B[1;1HZ")
  terminal.mode_set(AltScreen, false)
  terminal.mode_set(AltScreen, true)
  guard snap_cell(terminal, 0, 0).is_empty() else {
    fail("expected mode 1047 exit to clear alternate screen")
  }
  terminal.mode_set(AltScreen, false)

  feed_vt(terminal, b"\x1B[3;5H")
  terminal.mode_set(AltScreenSaveCursorClearEnter, true)
  guard terminal.active_screen() == Alternate &&
    terminal.cursor_x() == 4 &&
    terminal.cursor_y() == 2 else {
    fail("expected mode 1049 entry to copy cursor into alt screen")
  }
  feed_vt(terminal, b"\x1B[10;10H")
  terminal.mode_set(AltScreenSaveCursorClearEnter, false)
  guard terminal.active_screen() == Primary &&
    terminal.cursor_x() == 4 &&
    terminal.cursor_y() == 2 else {
    fail("expected mode 1049 exit to restore saved primary cursor")
  }
}

///|
test "terminal vt dispatch/applies semantic newline transitions" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"Hello\x1B]133;N\x07")
  guard terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 1 &&
    snap_row(terminal, 1).semantic_prompt() == Prompt else {
    fail("expected new-command semantic prompt to fresh-line")
  }
  feed_vt(terminal, b"P")
  guard snap_cell(terminal, 1, 0).semantic_content() == Prompt else {
    fail("expected printed char after 133;N to carry Prompt content")
  }

  feed_vt(terminal, b"\x1B]133;I\x07\r\n")
  guard terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 2 &&
    snap_row(terminal, 2).semantic_prompt() == None else {
    fail(
      "expected terminate-eol input to leave next row prompt unset on linefeed",
    )
  }
  feed_vt(terminal, b"O")
  guard snap_cell(terminal, 2, 0).semantic_content() == Output else {
    fail(
      "expected terminate-eol input to clear cursor content to Output on linefeed",
    )
  }
}

///|
test "terminal vt dispatch/applies reverse index at the top margin" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"\x1B[2;3r\x1B[2;1HA\x1B[3;1HB\x1B[2;1H\x1BM")
  guard terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 1 &&
    snap_cell(terminal, 1, 0).is_empty() &&
    snap_cell(terminal, 2, 0).codepoint() == b'A'.to_uint() else {
    fail("expected reverse index to scroll region downward")
  }
}

///|
test "terminal vt dispatch/applies edit and scroll mutations" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"ABCDE\r\x1B[2C\x1B[2P")
  guard snap_cell(terminal, 0, 0).codepoint() == b'A'.to_uint() &&
    snap_cell(terminal, 0, 1).codepoint() == b'B'.to_uint() &&
    snap_cell(terminal, 0, 2).codepoint() == b'E'.to_uint() &&
    snap_cell(terminal, 0, 3).is_empty() else {
    fail("expected delete chars behavior")
  }

  feed_vt(terminal, b"\r\x1B[3C\x1B[48;5;5m\x1B[X")
  guard snap_style(terminal, 0, 3).bg_color().palette_index() == Some(5) else {
    fail("expected erase chars to preserve current background style")
  }

  let pending_wrap = @terminal.Terminal::new()
  feed_vt(pending_wrap, b"\x1B[1;80HZ")
  guard pending_wrap.cursor_pending_wrap() else {
    fail("expected print at right edge to enter pending wrap")
  }
  feed_vt(pending_wrap, b"\x1B[4K")
  guard snap_cell(pending_wrap, 0, 79).codepoint() == b'Z'.to_uint() else {
    fail("expected pending-wrap erase-right guard to no-op")
  }

  let scroll = @terminal.Terminal::new()
  feed_vt(scroll, b"A\x1BEB\x1BEC\x1B[1;1H\x1B[1S")
  guard snap_cell(scroll, 0, 0).codepoint() == b'B'.to_uint() &&
    snap_cell(scroll, 1, 0).codepoint() == b'C'.to_uint() else {
    fail("expected scroll up to move rows")
  }
  feed_vt(scroll, b"\x1B[1T")
  guard snap_cell(scroll, 0, 0).is_empty() &&
    snap_cell(scroll, 1, 0).codepoint() == b'B'.to_uint() else {
    fail("expected scroll down to insert a blank row")
  }
}

///|
test "terminal vt dispatch/applies decaln full reset and kitty color protocol" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"\x1B]21;5=rgb:01/02/03;foreground=rgb:04/05/06\x07")
  guard terminal.palette_dirty() &&
    terminal.palette()[5] == @color.RGB::new(1, 2, 3) &&
    terminal.foreground_color() == Some(@color.RGB::new(4, 5, 6)) else {
    fail("expected kitty color protocol mutation")
  }

  feed_vt(
    terminal, b"\x1B[1;31;42m\x1B]8;;https://example.com\x07\x1B]133;A\x07X\x1B#8",
  )
  let decaln_style = snap_style(terminal, 0, 0)
  guard !decaln_style.bold() &&
    decaln_style.fg_color().palette_index() == Some(@color.Name::Red.code()) &&
    decaln_style.bg_color().palette_index() == Some(@color.Name::Green.code()) &&
    snap_cell(terminal, 0, 0).codepoint() == b'E'.to_uint() &&
    terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 0 else {
    fail("expected decaln behavior")
  }

  feed_vt(terminal, b"\x1Bc")
  guard !terminal.palette_dirty() &&
    snap_cell(terminal, 0, 0).is_empty() &&
    terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 0 &&
    terminal.palette()[5] == @color.RGB::new(1, 2, 3) &&
    terminal.foreground_color() == Some(@color.RGB::new(4, 5, 6)) else {
    fail("expected full reset to clear screen while keeping palette colors")
  }
  // Printing after RIS verifies style, hyperlink, and semantic content were reset.
  feed_vt(terminal, b"A")
  guard snap_style(terminal, 0, 0).is_default() &&
    terminal.screen_cell_hyperlink_snapshot(0, 0) == None &&
    snap_cell(terminal, 0, 0).semantic_content() == Output else {
    fail("expected full reset to reset style, hyperlink, and semantic state")
  }
}

///|
test "terminal vt dispatch/covers print guards and carriage return margins" {
  let terminal = @terminal.Terminal::new()
  guard terminal.title() == None &&
    terminal.screen_row_snapshot(24) == None &&
    terminal.screen_cell_snapshot(0, 80) == None else {
    fail("expected default metadata and out-of-bounds accessors")
  }

  feed_vt(terminal, b"\x1B[?69h\x1B[11;20s\x1B[?6h\x1B[1;15H\r")
  guard terminal.cursor_x() == 10 else {
    fail("expected carriage return to honor origin left margin")
  }

  feed_vt(terminal, b"\x1B[?6l\x1B[1;1H\r")
  guard terminal.cursor_x() == 0 else {
    fail("expected carriage return to fall back to column zero")
  }

  // Print and repeat-print no-op on StatusLine display.
  feed_vt(terminal, b"\x1B[1$}X\x1B[3b")
  guard snap_cell(terminal, 0, 0).is_empty() else {
    fail("expected print and repeat-print to no-op outside the main display")
  }

  // Back to Main display: NUL, repeat-without-prev, and wide CJK print.
  feed_vt(terminal, b"\x1B[0$}\x00\x1B[2b\xE4\xB8\xAD")
  guard snap_cell(terminal, 0, 0).wide() == Wide &&
    snap_cell(terminal, 0, 1).wide() == SpacerTail else {
    fail("expected wide print layout")
  }
}

///|
test "terminal vt dispatch/covers semantic prompt variants and explicit hyperlinks" {
  let terminal = @terminal.Terminal::new()
  feed_vt(
    terminal, b"Hi\x1B]133;L\x07\x1B]133;A;redraw=0\x07\x1B]8;id=foo;http://example.com\x07X",
  )
  guard terminal.cursor_x() == 1 &&
    terminal.cursor_y() == 1 &&
    snap_cell(terminal, 1, 0).semantic_content() == Prompt else {
    fail("expected fresh-line semantic prompt behavior")
  }
  let explicit_link_ok = match terminal.screen_cell_hyperlink_snapshot(1, 0) {
    Some(link) =>
      link.uri() == "http://example.com" &&
      link.explicit_id() == Some("foo") &&
      link.implicit_id() == None
    None => false
  }
  guard explicit_link_ok else {
    fail("expected explicit hyperlink to be written to the grid")
  }

  feed_vt(terminal, b"\x1B]133;P;k=c\x07\x1B]133;B\x07I")
  guard snap_row(terminal, 1).semantic_prompt() == PromptContinuation &&
    snap_cell(terminal, 1, 1).semantic_content() == Input else {
    fail("expected prompt-start continuation and input state")
  }

  let reset_row = @terminal.Terminal::new()
  feed_vt(reset_row, b"\x1B]133;P;k=i\x07\x1B]133;C\x07\x1B]133;D\x07O")
  guard snap_cell(reset_row, 0, 0).semantic_content() == Output &&
    snap_row(reset_row, 0).semantic_prompt() == None else {
    fail("expected output transition to clear row prompt at column zero")
  }

  // Fresh line at x < left_margin stays at (0, 0).
  let fresh_line = @terminal.Terminal::new()
  feed_vt(fresh_line, b"\x1B[?69h\x1B[11;20s\x1B]133;L\x07")
  guard fresh_line.cursor_x() == 0 && fresh_line.cursor_y() == 0 else {
    fail("expected fresh line at x<left-margin to no-op")
  }
}

///|
test "terminal vt dispatch/covers movement erase and insertion arms" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"\x08\x1B[20hAB\n")
  guard terminal.cursor_x() == 0 && terminal.cursor_y() == 1 else {
    fail("expected linefeed mode to add carriage return")
  }

  feed_vt(terminal, b"\x1B[?69h\x1B[11;20s\x1B[5;1H\x1BD")
  guard terminal.cursor_y() == 5 else {
    fail("expected index outside the scroll region to move down one row")
  }
  feed_vt(terminal, b"\x1BM")
  guard terminal.cursor_y() == 4 else {
    fail("expected reverse index outside top margin to move cursor up")
  }

  let erase = @terminal.Terminal::new()
  feed_vt(
    erase, b"ABC\x1BEDEF\x1B[48;5;4m\x1B[0J\x1B[1J\x1B[2J\x1B[3J\x1B[3JABCDE\x1B[1;3H\x1B[0K\x1B[1K\x1B[2KABCDE\x1B[1;3H\x1B[4K",
  )
  guard snap_style(erase, 0, 2).bg_color().palette_index() == Some(4) else {
    fail(
      "expected erase-line-right-unless-pending-wrap to erase when not pending wrap",
    )
  }
  feed_vt(erase, b"\x1B[1L\x1B[1@\x1B[1M")
}

///|
test "terminal vt dispatch/covers kitty color query and reset branches" {
  let terminal = @terminal.Terminal::new()
  feed_vt(
    terminal, b"\x1B]21;foreground=rgb:01/02/03;foreground=?;background=rgb:07/08/09;cursor=rgb:0A/0B/0C;selection_background=rgb:0D/0E/0F\x07",
  )
  guard terminal.foreground_color() == Some(@color.RGB::new(1, 2, 3)) &&
    terminal.background_color() == Some(@color.RGB::new(7, 8, 9)) &&
    terminal.cursor_color() == Some(@color.RGB::new(10, 11, 12)) else {
    fail("expected kitty color set branches")
  }

  feed_vt(
    terminal, b"\x1B]21;5=rgb:11/12/13;5=;foreground=;background=;cursor=;selection_background=\x07",
  )
  guard terminal.palette()[5] == @color.Name::Magenta.default_rgb() &&
    terminal.foreground_color() == None &&
    terminal.background_color() == None &&
    terminal.cursor_color() == None else {
    fail("expected kitty color reset branches")
  }
}

///|
test "terminal vt dispatch/covers cursor-left wrap modes" {
  let plain = @terminal.Terminal::new()
  feed_vt(plain, b"\x1B[?7l\x1B[2;4H\x1B[1D")
  guard plain.cursor_x() == 2 && plain.cursor_y() == 1 else {
    fail("expected cursor-left without wraparound")
  }

  let reverse = @terminal.Terminal::new()
  feed_vt(reverse, b"\x1B[?45h\x1B[1D")
  guard reverse.cursor_x() == 0 && reverse.cursor_y() == 0 else {
    fail("expected reverse-wrap top-left clamp")
  }

  let pending = @terminal.Terminal::new()
  feed_vt(pending, b"\x1B[?45h\x1B[1;80HZ\x1B[1D")
  guard !pending.cursor_pending_wrap() &&
    pending.cursor_x() == 79 &&
    pending.cursor_y() == 0 else {
    fail("expected pending-wrap cursor-left to consume wrap flag")
  }

  let extended = @terminal.Terminal::new()
  feed_vt(extended, b"\x1B[2;3r\x1B[?1045h\x1B[2;1H\x1B[1D")
  guard extended.cursor_x() == 79 && extended.cursor_y() == 2 else {
    fail("expected reverse-wrap-extended top wrap")
  }

  let left_margin_branch = @terminal.Terminal::new()
  feed_vt(
    left_margin_branch, b"\x1B[?69h\x1B[11;20s\x1B[?1045h\x1B[2;1H\x1B[1D",
  )
  guard left_margin_branch.cursor_x() == 19 &&
    left_margin_branch.cursor_y() == 0 else {
    fail("expected x<left-margin reverse wrap behavior")
  }

  let top_return = @terminal.Terminal::new()
  feed_vt(top_return, b"\x1B[?45h\x1B[1;2H\x1B[2D")
  guard top_return.cursor_x() == 0 && top_return.cursor_y() == 0 else {
    fail("expected reverse-wrap to stop at the top row")
  }

  let y_zero_return = @terminal.Terminal::new()
  feed_vt(y_zero_return, b"\x1B[2;3r\x1B[?45h\x1B[1;2H\x1B[2D")
  guard y_zero_return.cursor_x() == 0 && y_zero_return.cursor_y() == 0 else {
    fail("expected reverse-wrap to stop at row zero outside the top margin")
  }

  let no_prev_wrap = @terminal.Terminal::new()
  feed_vt(no_prev_wrap, b"\x1B[?45h\x1B[2;1H\x1B[1D")
  guard no_prev_wrap.cursor_x() == 0 && no_prev_wrap.cursor_y() == 1 else {
    fail("expected reverse-wrap to stop when the previous row did not wrap")
  }

  let prev_wrap = @terminal.Terminal::new()
  feed_vt(prev_wrap, b"\x1B[?45h")
  feed_vt(prev_wrap, @utf8.encode(repeat_ascii_string(b'A', 81)))
  feed_vt(prev_wrap, b"\x1B[2;1H\x1B[1D")
  guard prev_wrap.cursor_x() == 79 && prev_wrap.cursor_y() == 0 else {
    fail("expected reverse-wrap to jump to the previous wrapped row")
  }
}

///|
test "terminal vt dispatch/applies cursor movement modes and encoder sync" {
  let terminal = @terminal.Terminal::new()

  feed_vt(terminal, b"\x1B[4;5H\x1B[2G\x1B[6d\x1B[3a\x1B[2e\x1B[2A\x1B[0B")
  guard terminal.cursor_x() == 4 && terminal.cursor_y() == 6 else {
    fail("expected cursor positioning and relative motion")
  }

  feed_vt(terminal, b"\x1B[10D")
  guard terminal.cursor_x() == 0 && !terminal.cursor_pending_wrap() else {
    fail("expected cursor left clamp")
  }
  feed_vt(terminal, b"\x1B[100C")
  guard terminal.cursor_x() == 79 && !terminal.cursor_pending_wrap() else {
    fail("expected cursor right clamp")
  }
  feed_vt(terminal, b"\x1B[65535a")
  guard terminal.cursor_x() == 79 else {
    fail("expected large relative column saturation")
  }

  feed_vt(terminal, b"\x1B[3 q")
  guard terminal.cursor_visual_style() == Underline &&
    terminal.mode_get(CursorBlinking) else {
    fail("expected cursor style metadata update")
  }

  // modifyOtherKeys=2 vs Legacy observable via sync_key_encoder
  let key_encoder = @input.KeyEncoder::new()
  feed_vt(terminal, b"\x1B[>4;2m")
  terminal.sync_key_encoder(key_encoder)
  guard key_encoder.modify_other_keys_state_2() else {
    fail("expected modify-other-keys state 2")
  }
  feed_vt(terminal, b"\x1B[>0m")
  terminal.sync_key_encoder(key_encoder)
  guard !key_encoder.modify_other_keys_state_2() else {
    fail("expected legacy modify-key format reset")
  }

  // Mouse event and format modes observable via sync_mouse_encoder
  let mouse_encoder = @input.MouseEncoder::new()
  for
    pair in [
      (b"\x1B[?1002h", b"\x1B[?1002l", @input.MouseEvent::Button),
      (b"\x1B[?9h", b"\x1B[?9l", X10),
      (b"\x1B[?1000h", b"\x1B[?1000l", Normal),
      (b"\x1B[?1003h", b"\x1B[?1003l", Any),
    ] {
    let (set_seq, reset_seq, expected) = pair
    feed_vt(terminal, set_seq)
    terminal.sync_mouse_encoder(mouse_encoder)
    guard mouse_encoder.event() == expected else {
      fail("expected mouse event mode to sync")
    }
    feed_vt(terminal, reset_seq)
    terminal.sync_mouse_encoder(mouse_encoder)
    guard mouse_encoder.event() == None else {
      fail("expected mouse event mode reset to sync")
    }
  }

  for
    pair in [
      (b"\x1B[?1006h", b"\x1B[?1006l", @input.MouseFormat::Sgr),
      (b"\x1B[?1005h", b"\x1B[?1005l", Utf8),
      (b"\x1B[?1015h", b"\x1B[?1015l", Urxvt),
      (b"\x1B[?1016h", b"\x1B[?1016l", SgrPixels),
    ] {
    let (set_seq, reset_seq, expected) = pair
    feed_vt(terminal, set_seq)
    terminal.sync_mouse_encoder(mouse_encoder)
    guard mouse_encoder.format() == expected else {
      fail("expected mouse format mode to sync")
    }
    feed_vt(terminal, reset_seq)
    terminal.sync_mouse_encoder(mouse_encoder)
    guard mouse_encoder.format() == X10 else {
      fail("expected mouse format mode reset to sync")
    }
  }

  // Save/restore mode
  feed_vt(terminal, b"\x1B[?25l\x1B[?25s\x1B[?25h")
  guard terminal.mode_get(CursorVisible) else {
    fail("expected cursor-visible mode set")
  }
  feed_vt(terminal, b"\x1B[?25r")
  guard !terminal.mode_get(CursorVisible) else {
    fail("expected restore mode to reapply saved value")
  }
}

///|
test "terminal vt dispatch/applies margin actions and cursor save branches" {
  let terminal = @terminal.Terminal::new()

  feed_vt(terminal, b"\x1B[3;5r")
  guard terminal.cursor_top_margin() == 2 &&
    terminal.cursor_bottom_margin() == 4 &&
    terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 0 else {
    fail("expected top/bottom margin state")
  }

  feed_vt(terminal, b"\x1B[?6h")
  guard terminal.mode_get(Origin) &&
    terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 2 else {
    fail("expected origin mode home position")
  }

  feed_vt(terminal, b"\x1B[?69h\x1B[11;20s")
  guard terminal.mode_get(EnableLeftAndRightMargin) &&
    terminal.cursor_left_margin() == 10 &&
    terminal.cursor_right_margin() == 19 &&
    terminal.cursor_x() == 10 &&
    terminal.cursor_y() == 2 else {
    fail("expected left/right margin state")
  }

  feed_vt(terminal, b"\x1B[100C")
  guard terminal.cursor_x() == 19 else {
    fail("expected cursor right margin clamp")
  }
  feed_vt(terminal, b"\x1B[1;3H\x1B[5D\x1B[1Z")
  guard terminal.cursor_x() == 10 else {
    fail("expected origin left-margin clamp and tab-back limit")
  }

  // CSI s resets L/R margins when DECLRMM is enabled.
  feed_vt(terminal, b"\x1B[s")
  guard terminal.cursor_left_margin() == 0 &&
    terminal.cursor_right_margin() == 79 &&
    terminal.cursor_x() == 0 &&
    terminal.cursor_y() == 2 else {
    fail("expected enabled ambiguous margin branch")
  }

  // CSI s saves cursor when DECLRMM is disabled.
  feed_vt(terminal, b"\x1B[?69l\x1B[4;5H\x1B[s\x1B[1;1H\x1B[u")
  guard !terminal.mode_get(EnableLeftAndRightMargin) &&
    terminal.cursor_x() == 4 &&
    terminal.cursor_y() == 4 &&
    terminal.mode_get(Origin) else {
    fail("expected restore cursor after ambiguous save")
  }
}

///|
test "terminal vt dispatch/applies charset save restore and keyboard state" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"\x1B)A\x0E\x1B[1\"q\x1B[?6h\x1B[2;3H\x1B7")
  feed_vt(terminal, b"\x1B)B\x0F\x1B[0\"q\x1B[?6l\x1B[10;10H\x1B8")
  guard terminal.cursor_x() == 2 &&
    terminal.cursor_y() == 1 &&
    terminal.mode_get(Origin) else {
    fail("expected restored cursor position and origin mode")
  }
  // Restored G1 British charset, GL=G1, and DEC protection observable via VT formatter.
  let formatted = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Vt,
      extra=@terminal.FormatterTerminalExtra::new(
        screen=@terminal.FormatterScreenExtra::new(
          charsets=true,
          protection=true,
        ),
      ),
    ),
  ).format()
  guard bytes_contains(formatted, b"\x1B)A") &&
    bytes_contains(formatted, b"\x0E") &&
    bytes_contains(formatted, b"\x1B[1\"q") else {
    fail("expected restored charset and DEC protection in VT formatter")
  }

  // Mode 1048 save/restore cursor
  feed_vt(terminal, b"\x1B[5;6H\x1B[?1048h\x1B[1;1H\x1B[?1048l")
  guard terminal.cursor_x() == 5 && terminal.cursor_y() == 4 else {
    fail("expected save-cursor mode restore")
  }

  // Kitty keyboard stack push / or / not / set / pop
  feed_vt(terminal, b"\x1B[>3u\x1B[=4;2u")
  guard terminal.kitty_keyboard_flags() == @vt.KittyKeyboardFlags::from_byte(7) else {
    fail("expected kitty keyboard or state")
  }
  feed_vt(terminal, b"\x1B[=1;3u")
  guard terminal.kitty_keyboard_flags() == @vt.KittyKeyboardFlags::from_byte(6) else {
    fail("expected kitty keyboard not state")
  }
  feed_vt(terminal, b"\x1B[=5;1u")
  guard terminal.kitty_keyboard_flags() == @vt.KittyKeyboardFlags::from_byte(5) else {
    fail("expected kitty keyboard set state")
  }
  feed_vt(terminal, b"\x1B[<9u")
  guard terminal.kitty_keyboard_flags() == @vt.KittyKeyboardFlags::from_byte(0) else {
    fail("expected kitty keyboard pop reset")
  }
}

///|
test "terminal vt dispatch/applies tab operations and movement outside margins" {
  let terminal = @terminal.Terminal::new()
  feed_vt(terminal, b"\t")
  guard terminal.cursor_x() == 8 else {
    fail("expected default horizontal tab stop")
  }
  feed_vt(terminal, b"\x1B[1;6H\x1BH\x1B[1;1H\t")
  guard terminal.cursor_x() == 5 else { fail("expected custom tab stop") }
  feed_vt(terminal, b"\x1B[0g\x1B[1;1H\t")
  guard terminal.cursor_x() == 8 else {
    fail("expected fallback to default tab stop after clear current")
  }
  feed_vt(terminal, b"\x1B[3g\x1B[1;1H\t")
  guard terminal.cursor_x() == 79 else {
    fail("expected tab without stops to run to right edge")
  }
  feed_vt(terminal, b"\x1B[2I")
  guard terminal.cursor_x() == 79 else {
    fail("expected horizontal tab at right edge to stay put")
  }
  feed_vt(terminal, b"\x1B[?5W\x1B[1;21H\x1B[1Z")
  guard terminal.cursor_x() == 16 else {
    fail("expected horizontal tab back to previous default stop after reset")
  }

  let margins = @terminal.Terminal::new()
  feed_vt(margins, b"\x1B[3;5r\x1B[10;1H\x1B[1B")
  guard margins.cursor_y() == 10 else {
    fail("expected cursor down below bottom margin")
  }
  feed_vt(margins, b"\x1B[?69h\x1B[11;20s\x1B[1;80H\x1B[1C")
  guard margins.cursor_x() == 79 else {
    fail("expected cursor right outside right margin")
  }
}

///|
test "terminal vt dispatch/applies osc color sets resets and queries" {
  let terminal = @terminal.Terminal::new()
  feed_vt(
    terminal, b"\x1B]4;1;rgb:09/08/07\x07\x1B]10;rgb:01/02/03\x07\x1B]11;rgb:04/05/06\x07\x1B]12;rgb:07/08/09\x07\x1B]13;rgb:09/09/09\x07\x1B]5;0;rgb:06/06/06\x07",
  )
  guard terminal.palette_dirty() &&
    terminal.palette()[1] == @color.RGB::new(9, 8, 7) &&
    terminal.foreground_color() == Some(@color.RGB::new(1, 2, 3)) &&
    terminal.background_color() == Some(@color.RGB::new(4, 5, 6)) &&
    terminal.cursor_color() == Some(@color.RGB::new(7, 8, 9)) else {
    fail("expected osc color set operations")
  }

  feed_vt(terminal, b"\x1B]4;2;rgb:14/15/16\x07")
  terminal.clear_palette_dirty()
  feed_vt(
    terminal, b"\x1B]104;1\x07\x1B]110\x07\x1B]111\x07\x1B]112\x07\x1B]114\x07",
  )
  guard terminal.palette_dirty() &&
    terminal.palette()[1] == @color.Name::Red.default_rgb() &&
    terminal.foreground_color() == None &&
    terminal.background_color() == None &&
    terminal.cursor_color() == None else {
    fail("expected individual osc color resets")
  }

  terminal.clear_palette_dirty()
  feed_vt(terminal, b"\x1B]104\x07")
  guard terminal.palette_dirty() &&
    terminal.palette()[2] == @color.Name::Green.default_rgb() else {
    fail("expected full palette reset")
  }

  let clean = @terminal.Terminal::new()
  feed_vt(clean, b"\x1B]4;1;?\x07\x1B]105;0\x07")
  guard !clean.palette_dirty() else {
    fail("expected query-only color operation to leave palette clean")
  }
}

///|
test "terminal vt dispatch/applies query responses title truncation and passive actions" {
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
  terminal.resize(columns=80, rows=24, cell_width_px=9U, cell_height_px=18U)

  feed_vt(terminal, b"\x07")
  assert_eq(terminal.take_effects(), [RingBell])

  feed_vt(terminal, b"\x1B]0;Hello World\x07")
  guard terminal.title() == Some("Hello World") else {
    fail("expected title state")
  }
  assert_eq(terminal.take_effects(), [SetTitle("Hello World")])

  feed_vt(
    terminal, b"\x1B[5n\x1B[5;10H\x1B[6n\x1B[5;20r\x1B[?6h\x1B[3;5H\x1B[6n\x1B[?7$p\x1B[?7l\x1B[?7$p\x1B[?9999$p\x1B[c\x1B[>c\x1B[=c\x1B[14t\x1B[16t\x1B[18t\x1B[21t\x1B[>q\x1B[>1u\x1B[?u\x05\x1B[?996n",
  )
  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B[0n"),
    WritePty(b"\x1B[5;10R"),
    WritePty(b"\x1B[3;5R"),
    WritePty(b"\x1B[?7;1$y"),
    WritePty(b"\x1B[?7;2$y"),
    WritePty(b"\x1B[?9999;0$y"),
    WritePty(b"\x1B[?64;22;52c"),
    WritePty(b"\x1B[>41;100;7c"),
    WritePty(b"\x1BP!|00000009\x1B\\"),
    WritePty(b"\x1B[4;432;720t"),
    WritePty(b"\x1B[6;18;9t"),
    WritePty(b"\x1B[8;24;80t"),
    WritePty(b"\x1B]lHello World\x1B\\"),
    WritePty(b"\x1BP>|ghostty 1.2.3\x1B\\"),
    WritePty(b"\x1B[?1u"),
    WritePty(b"ghostty"),
    WritePty(b"\x1B[?997;2n"),
  ])

  // Long title truncation, untitled reports, Dark scheme, and enquiry/xtversion overflow.
  let defaults = @terminal.Terminal::new()
  let long_title_buf = Buffer()
  long_title_buf.write_bytesview(b"\x1B]0;")
  long_title_buf.write_string_utf8(repeat_ascii_string(b'x', 1100))
  long_title_buf.write_byte(0x07)
  feed_vt(defaults, long_title_buf.contents())
  let truncated = repeat_ascii_string(b'x', 1024)
  guard defaults.title() == Some(truncated) else {
    fail("expected long title truncation")
  }
  assert_eq(defaults.take_effects(), [SetTitle(truncated)])

  let untitled = @terminal.Terminal::new()
  feed_vt(untitled, b"\x1B[16t\x1B[18t\x1B[21t")
  assert_eq(untitled.take_effects(), [
    WritePty(b"\x1B[6;0;0t"),
    WritePty(b"\x1B[8;24;80t"),
    WritePty(b"\x1B]l\x1B\\"),
  ])

  let dark = @terminal.Terminal::new(color_scheme=Dark)
  feed_vt(dark, b"\x1B[?996n")
  assert_eq(dark.take_effects(), [WritePty(b"\x1B[?997;1n")])

  let overflow = @terminal.Terminal::new(
    enquiry=@utf8.encode(repeat_ascii_string(b'e', 256)),
    xtversion=repeat_ascii_string(b'v', 257),
  )
  feed_vt(overflow, b"\x05\x1B[>q")
  assert_eq(overflow.take_effects(), [])

  // Passive effects and passthrough sequences leave subsequent text intact.
  let passive = @terminal.Terminal::new()
  feed_vt(
    passive, b"\x1B]52;c;?\x07\x1B]9;hello world\x07\x1B]9;4;3;40\x07\x1B]9;9;file:///tmp\x07\x1B[22;0t\x1B[22;0;5t\x1B[23;0t\x1B[23;0;5t\x1BP1;2+qa\x1B\\z\x1B_a\x1B\\z",
  )
  guard snap_cell(passive, 0, 0).codepoint() == b'z'.to_uint() &&
    snap_cell(passive, 0, 1).codepoint() == b'z'.to_uint() else {
    fail("expected later printable text to remain functional")
  }
}

///|
test "DECSLRM reset and cursor bounds use live terminal dimensions after resize" {
  let terminal = @terminal.Terminal::new()
  terminal.resize(columns=145, rows=39)

  // Neovim vsplit scrolling enables DECSLRM (?69h), sets margins, then resets (?69l).
  feed_vt(terminal, b"\x1B[?69h\x1B[31;145s\x1B[?69l")
  assert_eq(terminal.cursor_left_margin(), 0)
  assert_eq(terminal.cursor_right_margin(), 144)

  // Writing 110 characters on row 0 must stay on row 0 (never wrap at column 80).
  feed_vt(terminal, b"\x1B[1;1H")
  feed_vt(terminal, @utf8.encode(repeat_ascii_string(b'A', 110)))
  assert_eq(terminal.cursor_y(), 0)
  assert_eq(terminal.cursor_x(), 110)

  // Cursor movement outside restricted scroll margins uses live rows/cols (39/145).
  feed_vt(terminal, b"\x1B[1;20r\x1B[25;1H\x1B[5B")
  assert_eq(terminal.cursor_y(), 29)
  feed_vt(terminal, b"\x1B[?69h\x1B[1;50s\x1B[1;90H\x1B[10C")
  assert_eq(terminal.cursor_x(), 99)
}
