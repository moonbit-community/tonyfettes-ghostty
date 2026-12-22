///|
fn StreamTerminalBridgeState::apply_color_operation(
  self : StreamTerminalBridgeState,
  command : @osc.ColorCommand,
) -> Unit {
  let requests = command.requests()
  if requests.length() == 0 {
    return
  }

  for request in requests {
    match request {
      Set(set) => self.apply_color_set(set)
      Query(target) => self.apply_color_query(target, command.terminator())
      Reset(target) => self.apply_color_reset(target)
      ResetPalette =>
        if self.colors.has_palette_changes() {
          self.colors.reset_palette()
          self.palette_dirty = true
        }
    }
  }
}

///|
fn StreamTerminalBridgeState::apply_color_query(
  self : StreamTerminalBridgeState,
  target : @osc.ColorTarget,
  terminator : @osc.Terminator,
) -> Unit {
  match target {
    Palette(index) => {
      let buffer = Buffer()
      buffer.write_bytesview(b"\x1B]4;")
      @ascii.write_uint_ascii(buffer, index.to_uint64())
      buffer.write_byte(b';')
      write_osc_rgb(buffer, self.colors.palette_color(index))
      write_osc_terminator(buffer, terminator)
      self.write_pty(buffer.contents())
    }
    Dynamic(dynamic) =>
      match self.dynamic_color_query(dynamic) {
        Some(color) => {
          let buffer = Buffer()
          buffer.write_bytesview(b"\x1B]")
          @ascii.write_uint_ascii(buffer, dynamic.code().to_uint64())
          buffer.write_byte(b';')
          write_osc_rgb(buffer, color)
          write_osc_terminator(buffer, terminator)
          self.write_pty(buffer.contents())
        }
        None => ()
      }
    Special(_) => ()
  }
}

///|
fn StreamTerminalBridgeState::dynamic_color_query(
  self : StreamTerminalBridgeState,
  dynamic : @color.Dynamic,
) -> @color.RGB? {
  match dynamic {
    Foreground =>
      match self.colors.foreground() {
        Some(color) => Some(color)
        None => self.colors.default_foreground()
      }
    Background =>
      match self.colors.background() {
        Some(color) => Some(color)
        None => self.colors.default_background()
      }
    Cursor =>
      match self.colors.cursor() {
        Some(color) => Some(color)
        None => self.colors.default_cursor()
      }
    PointerForeground
    | PointerBackground
    | TektronixForeground
    | TektronixBackground
    | HighlightBackground
    | TektronixCursor
    | HighlightForeground => None
  }
}

///|
fn write_osc_rgb(buffer : @buffer.Buffer, color : @color.RGB) -> Unit {
  buffer.write_bytesview(b"rgb:")
  write_hex_byte(buffer, color.r())
  buffer.write_byte(b'/')
  write_hex_byte(buffer, color.g())
  buffer.write_byte(b'/')
  write_hex_byte(buffer, color.b())
}

///|
fn write_osc_terminator(
  buffer : @buffer.Buffer,
  terminator : @osc.Terminator,
) -> Unit {
  match terminator {
    Bel => buffer.write_byte(b'\x07')
    St => buffer.write_bytesview(b"\x1B\\")
  }
}

///|
fn StreamTerminalBridgeState::apply_kitty_color_report(
  self : StreamTerminalBridgeState,
  command : @osc.KittyColorOsc,
) -> Unit {
  for request in command.requests() {
    match request {
      KittyQuery(_) => ()
      KittySet(value) =>
        match value.key() {
          KittyPalette(index) => {
            self.colors.set_palette_color(index, value.color())
            self.palette_dirty = true
          }
          KittySpecial(special) =>
            match special {
              KittyForeground => self.colors.set_foreground(value.color())
              KittyBackground => self.colors.set_background(value.color())
              KittyCursor => self.colors.set_cursor(value.color())
              KittySelectionForeground
              | KittySelectionBackground
              | KittyCursorText
              | KittyVisualBell
              | KittySecondTransparentBackground => ()
            }
        }
      KittyReset(key) =>
        match key {
          KittyPalette(index) => {
            self.colors.reset_palette_color(index)
            self.palette_dirty = true
          }
          KittySpecial(special) =>
            match special {
              KittyForeground => self.colors.reset_foreground()
              KittyBackground => self.colors.reset_background()
              KittyCursor => self.colors.reset_cursor()
              KittySelectionForeground
              | KittySelectionBackground
              | KittyCursorText
              | KittyVisualBell
              | KittySecondTransparentBackground => ()
            }
        }
    }
  }
}

///|
fn StreamTerminalBridgeState::apply_color_set(
  self : StreamTerminalBridgeState,
  set : @osc.ColoredTarget,
) -> Unit {
  match set.target() {
    Palette(index) => {
      self.colors.set_palette_color(index, set.color())
      self.palette_dirty = true
    }
    Dynamic(dynamic) =>
      match dynamic {
        Foreground => self.colors.set_foreground(set.color())
        Background => self.colors.set_background(set.color())
        Cursor => self.colors.set_cursor(set.color())
        PointerForeground
        | PointerBackground
        | TektronixForeground
        | TektronixBackground
        | HighlightBackground
        | TektronixCursor
        | HighlightForeground => ()
      }
    Special(_) => ()
  }
}

///|
fn StreamTerminalBridgeState::apply_color_reset(
  self : StreamTerminalBridgeState,
  target : @osc.ColorTarget,
) -> Unit {
  match target {
    Palette(index) => {
      self.colors.reset_palette_color(index)
      self.palette_dirty = true
    }
    Dynamic(dynamic) =>
      match dynamic {
        Foreground => self.colors.reset_foreground()
        Background => self.colors.reset_background()
        Cursor => self.colors.reset_cursor()
        PointerForeground
        | PointerBackground
        | TektronixForeground
        | TektronixBackground
        | HighlightBackground
        | TektronixCursor
        | HighlightForeground => ()
      }
    Special(_) => ()
  }
}
