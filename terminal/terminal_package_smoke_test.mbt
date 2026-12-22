///|
#derive(Eq, Debug)
struct PackageSurfaceLogRecorder {
  mut call_count : Int32
  levels : Array[@terminal.SystemLogLevel]
  messages : Array[Bytes]
}

///|
fn PackageSurfaceLogRecorder::new() -> PackageSurfaceLogRecorder {
  { call_count: 0, levels: [], messages: [], }
}

///|
fn PackageSurfaceLogRecorder::record(
  self : PackageSurfaceLogRecorder,
  level : @terminal.SystemLogLevel,
  message : Bytes,
) -> Unit {
  self.call_count += 1
  self.levels.push(level)
  self.messages.push(message)
}

///|
fn package_smoke_key_event(
  key : @input.Key,
  mods~ : @input.KeyMods = @input.KeyMods::new(),
  utf8~ : Bytes = b"",
) -> @input.KeyEvent {
  let event = @input.KeyEvent::new()
  event.set_key(key)
  event.set_mods(mods)
  event.set_utf8(utf8)
  event
}

///|
fn package_smoke_mouse_event(
  action : @input.MouseAction,
  button : @input.MouseButton?,
  x : Float,
  y : Float,
) -> @input.MouseInputEvent {
  let event = @input.MouseInputEvent::new()
  event.set_action(action)
  match button {
    Some(value) => event.set_button(value)
    None => event.clear_button()
  }
  event.set_position(@input.MousePosition::new(x, y))
  event
}

///|
test "terminal package smoke/metadata registry and system hooks" {
  let info = @terminal.build_info()
  guard info.version_string().length() > 0 else {
    fail("expected build info version string")
  }

  let entries = @terminal.terminal_surface_types()
  guard entries.length() == 22 else {
    fail("expected the translated types.zig registry to stay complete")
  }

  let string_info = @terminal.terminal_surface_type("GhosttyString").unwrap()
  guard string_info.mapping() == Native &&
    string_info.moonbit_surface() == "String / Bytes" &&
    string_info.note() != None else {
    fail("expected GhosttyString native replacement metadata")
  }

  let recorder = PackageSurfaceLogRecorder::new()
  @terminal.terminal_system_clear_log()
  @terminal.terminal_system_set_log(fn(level, _scope, message) {
    recorder.record(level, message)
  })
  @terminal.terminal_system_emit_log(Info, b"pkg", b"surface smoke")
  @terminal.terminal_system_clear_log()

  guard recorder.call_count == 1 &&
    recorder.levels == [Info] &&
    recorder.messages == [b"surface smoke"] else {
    fail("expected package log hook smoke path")
  }
}

///|
test "terminal package smoke/terminal render formatter and graphics surface" {
  let terminal = @terminal.StreamTerminal::new()
  guard terminal.resize(4, 2, 8U, 16U) == Success else {
    fail("expected resize before package smoke terminal snapshot")
  }

  terminal.next_slice(b"AB\r\nCD")

  let selection = terminal
    .selection(
      Active(@point.Coordinate::new(1, 0U)),
      Active(@point.Coordinate::new(1, 1U)),
      true,
    )
    .unwrap()

  guard terminal.screen_cell_snapshot(0, 1).unwrap().codepoint() ==
    b'B'.to_uint() &&
    terminal.screen_cell_style_snapshot(0, 1).unwrap().is_default() else {
    fail("expected terminal cell query surface")
  }

  let formatter = @terminal.Formatter::new_terminal(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection=Some(selection),
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard formatter.format() == b"B\nD" else {
    fail("expected formatter package smoke path")
  }

  let render = @terminal.RenderState::new()
  render.update(terminal)
  let rows = render.row_iterator()
  guard render.rows() == 2 &&
    render.columns() == 4 &&
    rows.next() &&
    rows.y() == Some(0) &&
    rows.row() != None else {
    fail("expected render state package smoke path")
  }

  let cells = rows.cells().unwrap()
  guard cells.next() &&
    cells.x() == Some(0) &&
    cells.cell().unwrap().codepoint() == b'A'.to_uint() else {
    fail("expected render row iterator package smoke path")
  }

  let graphics = terminal.kitty_graphics()
  let placements = graphics.placement_iterator()
  let empty_placements = match placements.next() {
    None => true
    Some(_) => false
  }
  guard graphics.image(1U) == None else {
    fail("expected kitty graphics image lookup to stay empty")
  }
  guard empty_placements else {
    fail("expected kitty graphics package smoke defaults")
  }

  terminal.deinit()
}

///|
test "terminal package smoke/input helpers and encoders" {
  guard @focus.FocusEvent::Gained.encode() == b"\x1B[I" &&
    @paste.paste_is_safe(b"abc") &&
    @paste.PasteOptions::new(true).encode(b"abc") == b"\x1B[200~abc\x1B[201~" else {
    fail("expected focus and paste helper smoke path")
  }

  let terminal = @terminal.StreamTerminal::new()
  terminal.mode_set(CursorKeys, true)
  terminal.mode_set(MouseEventAny, true)
  terminal.mode_set(MouseFormatSgr, true)

  let key_encoder = @key_encoder.KeyEncoder::new()
  terminal.sync_key_encoder(key_encoder)
  guard key_encoder.cursor_key_application() &&
    key_encoder.encode(package_smoke_key_event(KeyC, utf8=b"c")) == b"c" else {
    fail("expected key encoder package smoke path")
  }

  let mouse_encoder = @mouse_encoder.MouseEncoder::new()
  terminal.sync_mouse_encoder(mouse_encoder)
  mouse_encoder.set_size(
    @mouse_encoder.MouseEncoderSize::new(80U, 24U, 8U, 16U).unwrap(),
  )
  let mouse_bytes = mouse_encoder.encode(
    package_smoke_mouse_event(Press, Some(Left), 0.0F, 0.0F),
  )
  guard mouse_encoder.event() == Any &&
    mouse_encoder.format() == Sgr &&
    mouse_bytes == b"\x1B[<0;1;1M" else {
    fail("expected mouse encoder package smoke path")
  }

  terminal.deinit()
}
