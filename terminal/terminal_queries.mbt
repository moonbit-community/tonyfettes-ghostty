///|
const DefaultXtversion : String = "libghostty"

///|
const MaxTitleBytes : Int32 = 1024

///|
const MaxEnquiryBytes : Int32 = 256

///|
const MaxXtversionBytes : Int32 = 256

///|
fn Terminal::apply_semantic_prompt(
  self : Terminal,
  prompt : @vt.SemanticPrompt,
) -> Unit {
  match prompt.action() {
    FreshLine => self.semantic_prompt_fresh_line()
    FreshLineNewPrompt => {
      self.semantic_prompt_fresh_line()
      self.screen.semantic.apply_fresh_line_new_prompt(prompt)
      match prompt.redraw() {
        Some(value) => self.metadata.set_shell_redraws_prompt(value)
        None => ()
      }
      self.sync_current_row_prompt()
    }
    NewCommand => {
      self.semantic_prompt_fresh_line()
      self.screen.semantic.apply_fresh_line_new_prompt(prompt)
      match prompt.redraw() {
        Some(value) => self.metadata.set_shell_redraws_prompt(value)
        None => ()
      }
      self.sync_current_row_prompt()
    }
    PromptStart => {
      self.screen.semantic.apply_prompt_start(prompt)
      self.sync_current_row_prompt()
    }
    EndPromptStartInput => self.screen.semantic.start_input(false)
    EndPromptStartInputTerminateEol => self.screen.semantic.start_input(true)
    EndInputStartOutput => {
      self.screen.semantic.set_output()
      self.screen.semantic.clear_row_prompt()
      if self.screen.cursor.x() == 0 {
        self.screen.grid.set_row_semantic_prompt(self.screen.cursor.y(), None)
      }
    }
    EndCommand => self.screen.semantic.set_output()
  }
}

///|
fn Terminal::semantic_prompt_fresh_line(self : Terminal) -> Unit {
  let left_margin = if self.screen.cursor.x().to_int() <
    self.screen.cursor.left_margin().to_int() {
    0
  } else {
    self.screen.cursor.left_margin().to_int()
  }
  if self.screen.cursor.x().to_int() == left_margin {
    return
  }

  self.carriage_return()
  self.index()
}

///|
fn Terminal::sync_current_row_prompt(self : Terminal) -> Unit {
  self.screen.grid.set_row_semantic_prompt(
    self.screen.cursor.y(),
    self.screen.semantic.row_prompt(),
  )
}

///|
#inline
fn Terminal::apply_semantic_after_newline(self : Terminal) -> Unit {
  // A tag pattern lowers to a scalar test; derived enum equality is an
  // out-of-line polymorphic call on this per-linefeed path.
  if self.screen.semantic.cursor_content() is Output {
    return
  }

  if self.screen.semantic.cursor_content_clear_eol() {
    self.screen.semantic.set_output()
    return
  }

  self.screen.semantic.set_row_prompt(PromptContinuation)
  self.screen.grid.set_row_semantic_prompt(
    self.screen.cursor.y(),
    PromptContinuation,
  )
}

///|
fn Terminal::active_hyperlink(self : Terminal) -> @screen.CellHyperlink? {
  self.hyperlink.cell_hyperlink()
}

///|
fn Terminal::write_pty(self : Terminal, data : Bytes) -> Unit {
  self.emit_effect(WritePty(data))
}

///|
fn Terminal::bell(self : Terminal) -> Unit {
  self.emit_effect(RingBell)
}

///|
/// Precomputed responses for the default device attributes. The default
/// config is constant, so its three encodings never change — caching them keeps
/// back-to-back DA queries (the `\x1b[c` hot path) from rebuilding the same
/// bytes (and the `DeviceAttributes::default()` struct graph) on every request.
let default_primary_da_response : Bytes = @vt.DeviceAttributes::default().encode(
  Primary,
)

///|
let default_secondary_da_response : Bytes = @vt.DeviceAttributes::default().encode(
  Secondary,
)

///|
let default_tertiary_da_response : Bytes = @vt.DeviceAttributes::default().encode(
  Tertiary,
)

///|
fn Terminal::report_device_attributes(
  self : Terminal,
  request : @vt.DeviceAttributeRequest,
) -> Unit {
  match self.host.device_attributes {
    Some(attributes) => self.write_pty(attributes.encode(request))
    None =>
      self.write_pty(
        match request {
          Primary => default_primary_da_response
          Secondary => default_secondary_da_response
          Tertiary => default_tertiary_da_response
        },
      )
  }
}

///|
fn Terminal::device_status(
  self : Terminal,
  request : @vt.DeviceStatusRequest,
) -> Unit {
  match request {
    OperatingStatus => self.write_pty(b"\x1B[0n")
    CursorPosition => {
      let x = if self.modes.get(Origin) {
        self.screen.cursor.x().to_int() -
        self.screen.cursor.left_margin().to_int()
      } else {
        self.screen.cursor.x().to_int()
      }
      let y = if self.modes.get(Origin) {
        self.screen.cursor.y().to_int() -
        self.screen.cursor.top_margin().to_int()
      } else {
        self.screen.cursor.y().to_int()
      }
      let buffer = Buffer()
      buffer.write_bytesview(b"\x1B[")
      @ascii.write_uint_ascii(buffer, (y + 1).to_uint64())
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, (x + 1).to_uint64())
      buffer.write_byte(b'R')
      self.write_pty(buffer.contents())
    }
    ColorScheme =>
      match self.host.color_scheme {
        Some(Dark) => self.write_pty(b"\x1B[?997;1n")
        Some(Light) => self.write_pty(b"\x1B[?997;2n")
        None => ()
      }
  }
}

///|
fn Terminal::report_enquiry(self : Terminal) -> Unit {
  let response = self.host.enquiry
  if response.length() == 0 || response.length() >= MaxEnquiryBytes {
    return
  }
  self.write_pty(response)
}

///|
/// Build the XTVERSION reply (`DCS >| <name> ST`) for an already-encoded name.
/// Upstream `reportXtversion` formats this into a fixed stack buffer and
/// allocates nothing per query; this mirrors that single construction so the
/// constant default reply can be precomputed once below.
fn encode_xtversion_response(reported : Bytes) -> Bytes {
  let buffer = Buffer(capacity=reported.length() + 5)
  buffer.write_bytesview(b"\x1BP>|")
  buffer.write_bytesview(reported)
  buffer.write_bytesview(b"\x1B\\")
  buffer.contents()
}

///|
/// Precomputed XTVERSION reply for the built-in default name. The default name
/// is constant, so back-to-back `\x1b[>q` queries reuse this shared value
/// instead of re-encoding `DefaultXtversion` into a fresh `Buffer` each time —
/// restoring upstream's no-per-query-allocation behavior.
let default_xtversion_response : Bytes = encode_xtversion_response(
  @utf8.encode(DefaultXtversion),
)

///|
fn build_xtversion_response(xtversion : String) -> Bytes? {
  if xtversion.is_empty() {
    return Some(default_xtversion_response)
  }
  let version_bytes = @utf8.encode(xtversion)
  if version_bytes.length() > MaxXtversionBytes {
    return None
  }
  Some(encode_xtversion_response(version_bytes))
}

///|
fn Terminal::report_xtversion(self : Terminal) -> Unit {
  if self.host.xtversion_response is Some(response) {
    self.write_pty(response)
  }
}

///|
fn Terminal::report_size(self : Terminal, style : @vt.SizeReportStyle) -> Unit {
  match style {
    Csi14t => {
      let response = match self.cached_csi14t {
        Some(cached) => cached
        None => {
          let encoded = @vt.SizeReportFormat::Csi14t.encode(self.size())
          self.cached_csi14t = Some(encoded)
          encoded
        }
      }
      self.write_pty(response)
    }
    Csi16t => {
      let response = match self.cached_csi16t {
        Some(cached) => cached
        None => {
          let encoded = @vt.SizeReportFormat::Csi16t.encode(self.size())
          self.cached_csi16t = Some(encoded)
          encoded
        }
      }
      self.write_pty(response)
    }
    Csi18t => {
      let response = match self.cached_csi18t {
        Some(cached) => cached
        None => {
          let encoded = @vt.SizeReportFormat::Csi18t.encode(self.size())
          self.cached_csi18t = Some(encoded)
          encoded
        }
      }
      self.write_pty(response)
    }
    Csi21t => {
      let buffer = Buffer()
      buffer.write_bytesview(b"\x1B]l")
      match self.metadata.title() {
        Some(title) => buffer.write_string_utf8(title)
        None => ()
      }
      buffer.write_bytesview(b"\x1B\\")
      self.write_pty(buffer.contents())
    }
  }
}

///|
fn Terminal::window_title(self : Terminal, raw_title : String) -> Unit {
  let title = truncate_utf8(raw_title, MaxTitleBytes)
  self.metadata.set_title(title)
  self.emit_effect(SetTitle(title))
}

///|
fn mode_report_index(mode : @vt.Mode) -> Int32 {
  match mode {
    DisableKeyboard => 0
    Insert => 1
    SendReceiveMode => 2
    Linefeed => 3
    CursorKeys => 4
    Mode132Column => 5
    SlowScroll => 6
    ReverseColors => 7
    Origin => 8
    Wraparound => 9
    Autorepeat => 10
    MouseEventX10 => 11
    CursorBlinking => 12
    CursorVisible => 13
    EnableMode3 => 14
    ReverseWrap => 15
    AltScreenLegacy => 16
    KeypadKeys => 17
    BackarrowKeyMode => 18
    EnableLeftAndRightMargin => 19
    MouseEventNormal => 20
    MouseEventButton => 21
    MouseEventAny => 22
    FocusEvent => 23
    MouseFormatUtf8 => 24
    MouseFormatSgr => 25
    MouseAlternateScroll => 26
    MouseFormatUrxvt => 27
    MouseFormatSgrPixels => 28
    IgnoreKeypadWithNumlock => 29
    AltEscPrefix => 30
    AltSendsEscape => 31
    ReverseWrapExtended => 32
    AltScreen => 33
    SaveCursor => 34
    AltScreenSaveCursorClearEnter => 35
    BracketedPaste => 36
    SynchronizedOutput => 37
    GraphemeCluster => 38
    ReportColorScheme => 39
    InBandSizeReports => 40
  }
}

///|
/// Precomputed DECRPM replies for every known `@vt.Mode` in both Reset (even
/// index) and Set (odd index) states. Built via `@vt.ModeState::get_report` so
/// the encodings stay guaranteed identical to `Report::encode`, while avoiding
/// per-query `mode_from_int` re-lookup and `Buffer` allocation.
let known_mode_reports : FixedArray[Bytes] = {
  let all_modes : FixedArray[@vt.Mode] = [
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
  let table = FixedArray::make(all_modes.length() * 2, b"")
  let base = @vt.ModeState::new()
  for mode in all_modes {
    let idx = mode_report_index(mode) * 2
    let tag = mode.tag()
    table[idx] = base.set(mode, false).get_report(tag).encode()
    table[idx + 1] = base.set(mode, true).get_report(tag).encode()
  }
  table
}

///|
fn Terminal::request_mode(self : Terminal, mode : @vt.Mode) -> Unit {
  let idx = mode_report_index(mode) * 2 +
    (if self.modes.get(mode) { 1 } else { 0 })
  self.write_pty(known_mode_reports[idx])
}

///|
fn Terminal::request_mode_unknown(self : Terminal, tag : @vt.ModeTag) -> Unit {
  self.send_mode_report(self.modes.get_report(tag))
}

///|
fn Terminal::send_mode_report(self : Terminal, report : @vt.Report) -> Unit {
  self.write_pty(report.encode())
}

///|
fn Terminal::query_kitty_keyboard(self : Terminal) -> Unit {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[?")
  @ascii.write_uint_ascii(
    buffer,
    self.kitty_keyboard.current().bits().to_uint64(),
  )
  buffer.write_byte(b'u')
  self.write_pty(buffer.contents())
}

///|
fn truncate_utf8(value : String, max_bytes : Int32) -> String {
  // Each UTF-16 code unit encodes to at most 3 UTF-8 bytes (surrogate pairs are
  // 2 code units -> 4 UTF-8 bytes), so short titles never need scanning or
  // temporary UTF-8 encoding.
  if value.length() * 3 <= max_bytes {
    return value
  }

  let mut total = 0
  for char in value {
    let cp = char.to_int()
    let char_bytes = if cp <= 0x7F {
      1
    } else if cp <= 0x7FF {
      2
    } else if cp <= 0xFFFF {
      3
    } else {
      4
    }
    if total + char_bytes > max_bytes {
      let out = StringBuilder(capacity=max_bytes)
      let mut used = 0
      for ch in value {
        let c = ch.to_int()
        let n = if c <= 0x7F {
          1
        } else if c <= 0x7FF {
          2
        } else if c <= 0xFFFF {
          3
        } else {
          4
        }
        if used + n > max_bytes {
          break
        }
        out.write_char(ch)
        used += n
      }
      return out.to_string()
    }
    total += char_bytes
  }
  value
}
