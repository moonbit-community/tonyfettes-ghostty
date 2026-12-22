///|
/// Format the current render viewport as framebuffer-style VT bytes.
///
/// Each row starts with an absolute cursor position. The output never relies on
/// CR/LF for layout, so the host terminal's pending-wrap state cannot shift the
/// following rows.
pub fn RenderState::format_vt_framebuffer(self : RenderState) -> Bytes {
  let buffer = Buffer()
  let columns = self.columns().to_int()
  let rows = self.row_iterator()
  while rows.next() {
    match rows.y() {
      Some(y) => formatter_write_vt_cup(buffer, (y + 1).to_uint64(), 1UL)
      None => ()
    }
    match rows.cells() {
      Some(cells) =>
        formatter_write_render_state_frame_row(cells, columns, buffer)
      None => ()
    }
  }
  buffer.contents()
}

///|
fn formatter_write_render_state_frame_row(
  cells : RenderRowCells,
  columns : Int32,
  buffer : @buffer.Buffer,
) -> Unit {
  let output = FormatterOutputState::new()
  let last = formatter_render_state_last_cell(cells, columns)
  if last >= 0 {
    let mut blank_cells = 0
    let mut x = 0
    while x <= last {
      if !cells.select(x.to_uint16()) {
        x += 1
        continue
      }

      match cells.cell() {
        None => ()
        Some(cell) => {
          match cell.wide() {
            SpacerHead | SpacerTail => {
              x += 1
              continue
            }
            Narrow | Wide => ()
          }

          if formatter_history_cell_is_blank(cell) {
            blank_cells += 1
            x += 1
            continue
          }

          if blank_cells > 0 {
            formatter_write_spaces(buffer, blank_cells)
            blank_cells = 0
          }

          output.sync_vt_style(
            cells.state.style_table.get(cell.style_id()),
            buffer,
          )
          formatter_write_cell_text(
            Vt,
            cell,
            cells.state.grapheme_table.get(cell.grapheme_id()),
            buffer,
          )
        }
      }
      x += 1
    }
  }
  output.close(Vt, buffer)
  buffer.write_bytesview(VtEraseToEndOfLine)
}

///|
fn formatter_render_state_last_cell(
  cells : RenderRowCells,
  columns : Int32,
) -> Int32 {
  let mut last = -1
  let mut x = 0
  while x < columns {
    if cells.select(x.to_uint16()) {
      match cells.cell() {
        Some(cell) => if !formatter_history_cell_is_blank(cell) { last = x }
        None => ()
      }
    }
    x += 1
  }
  last
}

///|
const VtStyleReset : Bytes = b"\x1B[0m"

///|
const VtEraseToEndOfLine : Bytes = b"\x1B[K"

///|
const NewlineVt : Bytes = b"\r\n"

///|
fn formatter_write_terminal_extras(
  formatter : Formatter,
  state : StreamTerminalBridgeState,
  buffer : @buffer.Buffer,
) -> Unit {
  if formatter.opts.extra.modes {
    let defaults = @mode.ModePacked::default()
    for mode in formatter_all_modes() {
      let current = state.modes.get(mode)
      let default_ = defaults.get(mode)
      if current != default_ {
        let tag = mode.tag()
        buffer.write_bytesview(b"\x1B[")
        if !tag.ansi() {
          buffer.write_byte(b'?')
        }
        @ascii.write_uint_ascii(buffer, tag.value().to_uint64())
        buffer.write_byte(if current { b'h' } else { b'l' })
      }
    }
  }

  if formatter.opts.extra.scrolling_region {
    if state.screen.cursor.top_margin() != 0 ||
      state.screen.cursor.bottom_margin() != state.screen.grid.rows - 1 {
      buffer.write_bytesview(b"\x1B[")
      @ascii.write_uint_ascii(
        buffer,
        (state.screen.cursor.top_margin() + 1).to_uint64(),
      )
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(
        buffer,
        (state.screen.cursor.bottom_margin() + 1).to_uint64(),
      )
      buffer.write_byte(b'r')
    }
    if state.screen.cursor.left_margin() != 0 ||
      state.screen.cursor.right_margin() != state.screen.grid.cols - 1 {
      buffer.write_bytesview(b"\x1B[")
      @ascii.write_uint_ascii(
        buffer,
        (state.screen.cursor.left_margin() + 1).to_uint64(),
      )
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(
        buffer,
        (state.screen.cursor.right_margin() + 1).to_uint64(),
      )
      buffer.write_byte(b's')
    }
  }

  if formatter.opts.extra.tabstops {
    buffer.write_bytesview(b"\x1B[3g")
    let mut col = 0
    while col < state.screen.grid.cols.to_int() {
      if state.tabstops.get(col.to_uint16()) {
        buffer.write_bytesview(b"\x1B[")
        @ascii.write_uint_ascii(buffer, (col + 1).to_uint64())
        buffer.write_bytesview(b"G\x1BH")
      }
      col += 1
    }
  }

  if formatter.opts.extra.keyboard && state.input_flags.modify_other_keys_2() {
    buffer.write_bytesview(b"\x1B[>4;2m")
  }

  if formatter.opts.extra.pwd {
    match state.metadata.pwd() {
      Some(pwd) =>
        if pwd != "" {
          buffer.write_bytesview(b"\x1B]7;")
          buffer.write_string_utf8(pwd)
          buffer.write_bytesview(b"\x1B\\")
        }
      None => ()
    }
  }

  formatter_write_screen_extras(formatter.opts.extra.screen, state, buffer)
}

///|
fn formatter_write_screen_extras(
  extra : FormatterScreenExtra,
  state : StreamTerminalBridgeState,
  buffer : @buffer.Buffer,
) -> Unit {
  if extra.style && !state.current_style.is_default() {
    formatter_write_vt_style_open(buffer, state.current_style_snapshot())
  }

  if extra.hyperlink {
    match state.hyperlink.uri() {
      Some(uri) => {
        buffer.write_bytesview(b"\x1B]8;")
        match state.hyperlink.explicit_id() {
          Some(id) => {
            buffer.write_bytesview(b"id=")
            buffer.write_string_utf8(id)
            buffer.write_byte(b';')
          }
          None => buffer.write_byte(b';')
        }
        buffer.write_string_utf8(uri)
        buffer.write_bytesview(b"\x1B\\")
      }
      None => ()
    }
  }

  if extra.protection && state.protected_state.cursor_protected() {
    buffer.write_bytesview(b"\x1B[1\"q")
  }

  if extra.kitty_keyboard && state.kitty_keyboard.current().0 != 0 {
    buffer.write_bytesview(b"\x1B[=")
    @ascii.write_uint_ascii(
      buffer,
      state.kitty_keyboard.current().0.to_uint64(),
    )
    buffer.write_bytesview(b";1u")
  }

  if extra.charsets {
    for slot in [@charsets.Slots::G0, G1, G2, G3] {
      let charset = state.charset.charset(slot)
      if charset != Utf8 {
        buffer.write_byte(b'\x1B')
        buffer.write_byte(formatter_charset_designator(slot))
        buffer.write_byte(formatter_charset_final(charset))
      }
    }

    if state.charset.gl() != G0 {
      buffer.write_bytesview(
        match state.charset.gl() {
          G0 => b""
          G1 => b"\x0E"
          G2 => b"\x1Bn"
          G3 => b"\x1Bo"
        },
      )
    }

    if state.charset.gr() != G2 {
      buffer.write_bytesview(
        match state.charset.gr() {
          G0 => b""
          G1 => b"\x1B~"
          G2 => b""
          G3 => b"\x1B|"
        },
      )
    }
  }

  if extra.cursor {
    buffer.write_bytesview(b"\x1B[")
    @ascii.write_uint_ascii(buffer, (state.screen.cursor.y() + 1).to_uint64())
    buffer.write_byte(b';')
    @ascii.write_uint_ascii(buffer, (state.screen.cursor.x() + 1).to_uint64())
    buffer.write_byte(b'H')
  }
}

///|
fn formatter_write_vt_cup(
  buffer : @buffer.Buffer,
  row : UInt64,
  column : UInt64,
) -> Unit {
  buffer.write_bytesview(b"\x1B[")
  @ascii.write_uint_ascii(buffer, row)
  buffer.write_byte(b';')
  @ascii.write_uint_ascii(buffer, column)
  buffer.write_byte(b'H')
}

///|
fn FormatterOutputState::sync_vt_style(
  self : FormatterOutputState,
  next_style : @style.CellStyle,
  buffer : @buffer.Buffer,
) -> Unit {
  if self.vt_style == next_style {
    return
  }

  if next_style.is_default() {
    if !self.vt_style.is_default() {
      buffer.write_bytesview(VtStyleReset)
    }
  } else {
    formatter_write_vt_style_open(buffer, next_style)
  }

  self.vt_style = next_style
}

///|
fn formatter_write_vt_style_open(
  buffer : @buffer.Buffer,
  style : @style.CellStyle,
) -> Unit {
  buffer.write_bytesview(VtStyleReset)
  if style.bold() {
    buffer.write_bytesview(b"\x1B[1m")
  }
  if style.faint() {
    buffer.write_bytesview(b"\x1B[2m")
  }
  if style.italic() {
    buffer.write_bytesview(b"\x1B[3m")
  }
  if style.blink() {
    buffer.write_bytesview(b"\x1B[5m")
  }
  if style.inverse() {
    buffer.write_bytesview(b"\x1B[7m")
  }
  if style.invisible() {
    buffer.write_bytesview(b"\x1B[8m")
  }
  if style.strikethrough() {
    buffer.write_bytesview(b"\x1B[9m")
  }
  if style.overline() {
    buffer.write_bytesview(b"\x1B[53m")
  }

  match style.underline() {
    None => ()
    Single => buffer.write_bytesview(b"\x1B[4m")
    Double => buffer.write_bytesview(b"\x1B[4:2m")
    Curly => buffer.write_bytesview(b"\x1B[4:3m")
    Dotted => buffer.write_bytesview(b"\x1B[4:4m")
    Dashed => buffer.write_bytesview(b"\x1B[4:5m")
  }

  formatter_write_vt_style_color(buffer, 38U, style.fg_color())
  formatter_write_vt_style_color(buffer, 48U, style.bg_color())
  formatter_write_vt_style_color(buffer, 58U, style.underline_color())
}

///|
fn formatter_write_vt_style_color(
  buffer : @buffer.Buffer,
  prefix : UInt32,
  color : @style.StyleColor,
) -> Unit {
  if color.palette_index() is Some(index) {
    buffer.write_bytesview(b"\x1B[")
    @ascii.write_uint_ascii(buffer, prefix.to_uint64())
    buffer.write_bytesview(b";5;")
    @ascii.write_uint_ascii(buffer, index.to_uint64())
    buffer.write_byte(b'm')
  } else if color.rgb_value() is Some(rgb) {
    buffer.write_bytesview(b"\x1B[")
    @ascii.write_uint_ascii(buffer, prefix.to_uint64())
    buffer.write_bytesview(b";2;")
    @ascii.write_uint_ascii(buffer, rgb.r().to_uint64())
    buffer.write_byte(b';')
    @ascii.write_uint_ascii(buffer, rgb.g().to_uint64())
    buffer.write_byte(b';')
    @ascii.write_uint_ascii(buffer, rgb.b().to_uint64())
    buffer.write_byte(b'm')
  }
}

///|
fn formatter_charset_designator(slot : @charsets.Slots) -> Byte {
  match slot {
    G0 => b'('
    G1 => b')'
    G2 => b'*'
    G3 => b'+'
  }
}

///|
fn formatter_charset_final(charset : @charsets.Charset) -> Byte {
  match charset {
    Ascii => b'B'
    British => b'A'
    DecSpecial => b'0'
    Utf8 => b'B'
  }
}

///|
fn formatter_all_modes() -> Array[@mode.Mode] {
  [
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
}
