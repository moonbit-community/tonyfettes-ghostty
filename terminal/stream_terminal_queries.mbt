///|
const DefaultXtversion : String = "libghostty"

///|
const MaxTitleBytes : Int32 = 1024

///|
const MaxEnquiryBytes : Int32 = 256

///|
const MaxXtversionBytes : Int32 = 256

///|
fn StreamTerminalBridgeState::apply_semantic_prompt(
  self : StreamTerminalBridgeState,
  prompt : @osc.SemanticPrompt,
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
fn StreamTerminalBridgeState::semantic_prompt_fresh_line(
  self : StreamTerminalBridgeState,
) -> Unit {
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
fn StreamTerminalBridgeState::sync_current_row_prompt(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.screen.grid.set_row_semantic_prompt(
    self.screen.cursor.y(),
    self.screen.semantic.row_prompt(),
  )
}

///|
fn StreamTerminalBridgeState::apply_semantic_after_newline(
  self : StreamTerminalBridgeState,
) -> Unit {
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
fn StreamTerminalBridgeState::active_hyperlink(
  self : StreamTerminalBridgeState,
) -> @hyperlink.CellHyperlink? {
  self.hyperlink.cell_hyperlink()
}

///|
fn StreamTerminalBridgeState::write_pty(
  self : StreamTerminalBridgeState,
  data : Bytes,
) -> Unit {
  self.effects.write_pty(data)
}

///|
fn StreamTerminalBridgeState::bell(self : StreamTerminalBridgeState) -> Unit {
  self.effects.bell()
}

///|
/// Precomputed responses for the default device attributes. The default
/// config is constant, so its three encodings never change — caching them keeps
/// back-to-back DA queries (the `\x1b[c` hot path) from rebuilding the same
/// bytes (and the `DeviceAttributes::default()` struct graph) on every request.
let default_primary_da_response : Bytes = @device.DeviceAttributes::default().encode(
  Primary,
)

///|
let default_secondary_da_response : Bytes = @device.DeviceAttributes::default().encode(
  Secondary,
)

///|
let default_tertiary_da_response : Bytes = @device.DeviceAttributes::default().encode(
  Tertiary,
)

///|
fn StreamTerminalBridgeState::report_device_attributes(
  self : StreamTerminalBridgeState,
  request : @device.DeviceAttributeRequest,
) -> Unit {
  match self.effects.device_attributes() {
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
fn StreamTerminalBridgeState::device_status(
  self : StreamTerminalBridgeState,
  request : @device.DeviceStatusRequest,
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
      match self.effects.color_scheme() {
        Some(Dark) => self.write_pty(b"\x1B[?997;1n")
        Some(Light) => self.write_pty(b"\x1B[?997;2n")
        None => ()
      }
  }
}

///|
fn StreamTerminalBridgeState::report_enquiry(
  self : StreamTerminalBridgeState,
) -> Unit {
  let response = self.effects.enquiry()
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
fn StreamTerminalBridgeState::report_xtversion(
  self : StreamTerminalBridgeState,
) -> Unit {
  let version_bytes = @utf8.encode(self.effects.xtversion())
  if version_bytes.length() == 0 {
    self.write_pty(default_xtversion_response)
    return
  }
  if version_bytes.length() > MaxXtversionBytes {
    return
  }
  self.write_pty(encode_xtversion_response(version_bytes))
}

///|
fn StreamTerminalBridgeState::report_size(
  self : StreamTerminalBridgeState,
  style : @csi.SizeReportStyle,
) -> Unit {
  match style {
    Csi14t =>
      match self.effects.size() {
        Some(size) => self.write_pty(@size_report.encode(Csi14t, size))
        None => ()
      }
    Csi16t =>
      match self.effects.size() {
        Some(size) => self.write_pty(@size_report.encode(Csi16t, size))
        None => ()
      }
    Csi18t =>
      match self.effects.size() {
        Some(size) => self.write_pty(@size_report.encode(Csi18t, size))
        None => ()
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
fn StreamTerminalBridgeState::window_title(
  self : StreamTerminalBridgeState,
  raw_title : String,
) -> Unit {
  self.metadata.set_title(truncate_utf8(raw_title, MaxTitleBytes))
  self.effects.title_changed()
}

///|
fn StreamTerminalBridgeState::request_mode(
  self : StreamTerminalBridgeState,
  mode : @mode.Mode,
) -> Unit {
  self.send_mode_report(self.modes.get_report(mode.tag()))
}

///|
fn StreamTerminalBridgeState::request_mode_unknown(
  self : StreamTerminalBridgeState,
  tag : @mode.ModeTag,
) -> Unit {
  self.send_mode_report(self.modes.get_report(tag))
}

///|
fn StreamTerminalBridgeState::send_mode_report(
  self : StreamTerminalBridgeState,
  report : @mode.Report,
) -> Unit {
  self.write_pty(report.encode())
}

///|
fn StreamTerminalBridgeState::query_kitty_keyboard(
  self : StreamTerminalBridgeState,
) -> Unit {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[?")
  @ascii.write_uint_ascii(buffer, self.kitty_keyboard.current().0.to_uint64())
  buffer.write_byte(b'u')
  self.write_pty(buffer.contents())
}

///|
fn truncate_utf8(value : String, max_bytes : Int32) -> String {
  let original = @utf8.encode(value)
  if original.length() <= max_bytes {
    return value
  }

  let out = StringBuilder(capacity=max_bytes)
  let mut used = 0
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
    if used + char_bytes > max_bytes {
      break
    }
    out.write_char(char)
    used += char_bytes
  }
  out.to_string()
}
