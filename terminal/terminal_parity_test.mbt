///|
fn expect_parity_cell(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState {
  terminal.screen_cell_snapshot(row, col).unwrap()
}

///|
fn expect_ascii_text(
  terminal : @terminal.Terminal,
  row : @screen.CellCountInt,
  start_col : @screen.CellCountInt,
  expected : Bytes,
) -> Unit raise {
  for offset in 0..<expected.length() {
    let col = start_col + offset.to_uint16()
    guard expect_parity_cell(terminal, row, col).codepoint() ==
      expected[offset].to_uint() else {
      fail("expected ASCII text in screen cells")
    }
  }
}

///|
test "stream terminal parity/vt_write" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"Hello")
  assert_eq(terminal.take_effects(), [])

  expect_ascii_text(terminal, 0, 0, b"Hello")
  guard terminal.cursor_x() == 5 && terminal.cursor_y() == 0 else {
    fail("expected printable write parity")
  }
}

///|
test "stream terminal parity/vt_write split escape sequence" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"Hello \x1B")
  stream.next_slice(b"[1mBold\x1B[0m")
  assert_eq(terminal.take_effects(), [])

  expect_ascii_text(terminal, 0, 0, b"Hello Bold")
  let row = terminal.screen_row_snapshot(0).unwrap()
  guard row.styled() &&
    terminal.screen_cell_style_snapshot(0, 6).unwrap().bold() else {
    fail("expected split escape sequence parity")
  }
}

///|
test "stream terminal parity/write_pty effect" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[?7$p")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B[?7;1$y")])
}

///|
test "stream terminal parity/ring_bell effect" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x07")
  assert_eq(terminal.take_effects(), [RingBell])
  stream.next_slice(b"\x07\x07")
  assert_eq(terminal.take_effects(), [RingBell, RingBell])
}

///|
test "stream terminal parity/enquiry config" {
  let terminal = @terminal.Terminal::new(enquiry=b"OK")
  let stream = terminal.vt_stream()

  stream.next(0x05)
  assert_eq(terminal.take_effects(), [WritePty(b"OK")])
}

///|
test "stream terminal parity/xtversion config" {
  let terminal = @terminal.Terminal::new(xtversion="myterm 1.0")
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[>q")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1BP>|myterm 1.0\x1B\\")])
}

///|
test "stream terminal parity/xtversion without config reports default" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[>q")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1BP>|libghostty\x1B\\")])
}

///|
test "stream terminal parity/set_title effect" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B]2;Hello\x1B\\")
  assert_eq(terminal.take_effects(), [SetTitle("Hello")])
  stream.next_slice(b"\x1B]2;World\x1B\\")
  assert_eq(terminal.take_effects(), [SetTitle("World")])
  guard terminal.title() == Some("World") else {
    fail("expected title state parity")
  }
}

///|
test "stream terminal parity/replaces host config with default fallback paths" {
  let attributes = @vt.DeviceAttributes::new(
    @vt.PrimaryDeviceAttributes::new(Vt220, [AnsiColor]),
    @vt.SecondaryDeviceAttributes::new(Vt220, 10, 0),
    @vt.TertiaryDeviceAttributes::new(0U),
  )
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  terminal.set_enquiry(b"OK")
  terminal.set_xtversion("myterm 1.0")
  terminal.resize(columns=80, rows=24, cell_width_px=8U, cell_height_px=16U)
  terminal.set_color_scheme(Some(Light))
  terminal.set_device_attributes(Some(attributes))
  stream.next_slice(b"\x05\x1B[>q\x1B[18t\x1B[?996n\x1B[c")
  assert_eq(terminal.take_effects(), [
    WritePty(b"OK"),
    WritePty(b"\x1BP>|myterm 1.0\x1B\\"),
    WritePty(b"\x1B[8;24;80t"),
    WritePty(b"\x1B[?997;2n"),
    WritePty(b"\x1B[?62;22c"),
  ])

  terminal.set_enquiry(b"")
  terminal.set_xtversion("")
  terminal.set_color_scheme(None)
  terminal.set_device_attributes(None)
  stream.next_slice(b"\x05\x1B[>q\x1B[18t\x1B[?996n\x1B[c")
  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1BP>|libghostty\x1B\\"),
    WritePty(b"\x1B[8;24;80t"),
    WritePty(b"\x1B[?62;22c"),
  ])
}

///|
test "stream terminal parity/size reports follow terminal geometry" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=8U, cell_height_px=16U)

  stream.next_slice(b"\x1B[14t\x1B[16t\x1B[18t")
  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B[4;384;640t"),
    WritePty(b"\x1B[6;16;8t"),
    WritePty(b"\x1B[8;24;80t"),
  ])
}

///|
test "stream terminal parity/metadata mode and reset controls" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  terminal.set_title("Hello")
  terminal.set_pwd("/workspace")
  terminal.set_pwd("")
  guard terminal.pwd() == None else {
    fail("expected empty pwd to clear state")
  }
  terminal.set_pwd("/workspace")
  terminal.mode_set(CursorVisible, false)
  terminal.mode_set(BracketedPaste, true)
  stream.next_slice(b"Hello")
  assert_eq(terminal.take_effects(), [])

  guard terminal.title() == Some("Hello") &&
    terminal.pwd() == Some("/workspace") &&
    !terminal.mode_get(CursorVisible) &&
    terminal.mode_get(BracketedPaste) &&
    terminal.cursor_x() == 5 else {
    fail("expected metadata and mode controls before reset")
  }

  terminal.reset()
  guard terminal.title() == None else { fail("expected reset title default") }
  guard terminal.pwd() == None else { fail("expected reset pwd default") }
  guard terminal.mode_get(CursorVisible) else {
    fail("expected reset cursor-visible mode default")
  }
  guard !terminal.mode_get(BracketedPaste) else {
    fail("expected reset bracketed-paste mode default")
  }
  guard terminal.cursor_x() == 0 else { fail("expected reset cursor x") }
  guard terminal.cursor_y() == 0 else { fail("expected reset cursor y") }
}

///|
test "stream terminal parity/device_attributes config primary" {
  let attributes = @vt.DeviceAttributes::new(
    @vt.PrimaryDeviceAttributes::new(Vt420, [AnsiColor, Clipboard]),
    @vt.SecondaryDeviceAttributes::new(Vt220, 10, 0),
    @vt.TertiaryDeviceAttributes::new(0U),
  )
  let terminal = @terminal.Terminal::new(device_attributes=attributes)
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[c")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B[?64;22;52c")])
}

///|
test "stream terminal parity/device_attributes config secondary" {
  let attributes = @vt.DeviceAttributes::new(
    @vt.PrimaryDeviceAttributes::new(Vt220, [AnsiColor]),
    @vt.SecondaryDeviceAttributes::new(Vt220, 10, 0),
    @vt.TertiaryDeviceAttributes::new(0U),
  )
  let terminal = @terminal.Terminal::new(device_attributes=attributes)
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[>c")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B[>1;10;0c")])
}

///|
test "stream terminal parity/device_attributes config tertiary" {
  let attributes = @vt.DeviceAttributes::new(
    @vt.PrimaryDeviceAttributes::new(Vt220, []),
    @vt.SecondaryDeviceAttributes::new(Vt220, 0, 0),
    @vt.TertiaryDeviceAttributes::new(0xAABBCCDDU),
  )
  let terminal = @terminal.Terminal::new(device_attributes=attributes)
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[=c")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1BP!|AABBCCDD\x1B\\")])
}

///|
test "stream terminal parity/device_attributes without config uses default" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B[c")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B[?62;22c")])
}

///|
test "stream terminal parity/get title set via vt_write" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B]2;VT Title\x1B\\")
  assert_eq(terminal.take_effects(), [SetTitle("VT Title")])

  guard terminal.title() == Some("VT Title") else {
    fail("expected title snapshot parity")
  }
}

///|
test "stream terminal parity/print_slice matches byte-by-byte next" {
  let payload = b"abcdefghij1234567890" +
    b"\x1B[1;32mstyled span\x1B[0m plain\x1B[3b\r\n" +
    b"\xE4\xB8\xAD\xE6\x96\x87\xE7\xBB\x88\xE7\xAB\xAF\xE6\xB5\x8B\xE8\xAF\x95!\r\n" +
    b"\x1B[1;1Hoverwrite\x1B[2;2H\xE4\xB8\xADXY\r\n" +
    b"e\xCC\x81\xF0\x9F\x91\x8D\xF0\x9F\x8F\xBD ok\r\n" +
    b"\x1B]8;;https://example.com\x07linked\x1B]8;;\x07 clear\r\n" +
    b"\x1B[4hINS\x1B[4l\x1B[?7lZZZZZZZZZZZZ\x1B[?7h\r\n" +
    b"\x1B]133;A\x07prompt>\x1B]133;B\x07cmd\x1B]133;C\x07out\r\n"

  let slice_term = @terminal.Terminal::new()
  slice_term.resize(columns=12, rows=6, cell_width_px=8U, cell_height_px=16U)
  slice_term.vt_stream().next_slice(payload)

  let byte_term = @terminal.Terminal::new()
  byte_term.resize(columns=12, rows=6, cell_width_px=8U, cell_height_px=16U)
  let byte_stream = byte_term.vt_stream()
  for b in payload {
    byte_stream.next(b)
  }

  let vt_opts = @terminal.FormatterOptions::new(
    Vt,
    trim=false,
    extra=@terminal.FormatterTerminalExtra::all(),
  )
  let slice_vt = @terminal.Formatter::new(slice_term, vt_opts).format()
  let byte_vt = @terminal.Formatter::new(byte_term, vt_opts).format()
  assert_eq(slice_vt, byte_vt)
  assert_eq(slice_term.cursor_x(), byte_term.cursor_x())
  assert_eq(slice_term.cursor_y(), byte_term.cursor_y())
  assert_eq(slice_term.cursor_pending_wrap(), byte_term.cursor_pending_wrap())
  assert_eq(slice_term.scrollback_rows(), byte_term.scrollback_rows())
}

///|
test "stream terminal parity/same-size resize updates pixels and modes without rebuilding grid" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"hello")
  terminal.mode_set(SynchronizedOutput, true)
  terminal.mode_set(InBandSizeReports, true)
  ignore(terminal.take_effects())

  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)
  assert_eq(terminal.cursor_x(), 5)
  assert_eq(terminal.cursor_y(), 0)
  assert_eq(terminal.width_px(), 800U)
  assert_eq(terminal.height_px(), 480U)
  assert_eq(terminal.mode_get(SynchronizedOutput), false)
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B[48;24;80;480;800t")])
}
