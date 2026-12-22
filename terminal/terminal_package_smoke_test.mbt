///|
test "terminal package smoke/terminal render formatter and graphics surface" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=4, rows=2, cell_width_px=8U, cell_height_px=16U)

  stream.next_slice(b"AB\r\nCD")

  let selection = terminal
    .selection(
      start=Active(@screen.Coordinate::new(1, 0U)),
      end=Active(@screen.Coordinate::new(1, 1U)),
      rectangle=true,
    )
    .unwrap()

  guard terminal.screen_cell_snapshot(0, 1).unwrap().codepoint() ==
    b'B'.to_uint() &&
    terminal.screen_cell_style_snapshot(0, 1).unwrap().is_default() else {
    fail("expected terminal cell query surface")
  }

  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection~,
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
}

///|
test "terminal package smoke/input helpers and encoders" {
  guard @input.FocusEvent::Gained.encode() == b"\x1B[I" &&
    @input.paste_is_safe(b"abc") &&
    @input.PasteOptions::new(true).encode(b"abc") == b"\x1B[200~abc\x1B[201~" else {
    fail("expected focus and paste helper smoke path")
  }

  let terminal = @terminal.Terminal::new()
  terminal.mode_set(CursorKeys, true)
  terminal.mode_set(MouseEventAny, true)
  terminal.mode_set(MouseFormatSgr, true)

  let key_encoder = @input.KeyEncoder::new()
  terminal.sync_key_encoder(key_encoder)
  guard key_encoder.cursor_key_application() &&
    key_encoder.encode(@input.KeyEvent::new(key=KeyC, utf8=b"c")) == b"c" else {
    fail("expected key encoder package smoke path")
  }

  let mouse_encoder = @input.MouseEncoder::new()
  terminal.sync_mouse_encoder(mouse_encoder)
  mouse_encoder.set_size(
    @input.MouseEncoderSize::new(
      screen_width=80U,
      screen_height=24U,
      cell_width=8U,
      cell_height=16U,
    ).unwrap(),
  )
  let mouse_bytes = mouse_encoder.encode(
    @input.MouseInputEvent::new(action=Press, button=Left),
  )
  guard mouse_encoder.event() == Any &&
    mouse_encoder.format() == Sgr &&
    mouse_bytes == b"\x1B[<0;1;1M" else {
    fail("expected mouse encoder package smoke path")
  }
}
