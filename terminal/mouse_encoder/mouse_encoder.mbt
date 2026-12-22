///|
#derive(Eq, Debug)
struct MouseEncoderSize {
  screen_width : UInt32
  screen_height : UInt32
  cell_width : UInt32
  cell_height : UInt32
  padding_top : UInt32
  padding_bottom : UInt32
  padding_right : UInt32
  padding_left : UInt32
}

///|
pub fn MouseEncoderSize::new(
  screen_width : UInt32,
  screen_height : UInt32,
  cell_width : UInt32,
  cell_height : UInt32,
  padding_top~ : UInt32 = 0U,
  padding_bottom~ : UInt32 = 0U,
  padding_right~ : UInt32 = 0U,
  padding_left~ : UInt32 = 0U,
) -> MouseEncoderSize? {
  if cell_width == 0U || cell_height == 0U {
    return None
  }

  Some({
    screen_width,
    screen_height,
    cell_width,
    cell_height,
    padding_top,
    padding_bottom,
    padding_right,
    padding_left,
  })
}

///|
pub fn MouseEncoderSize::screen_width(self : MouseEncoderSize) -> UInt32 {
  self.screen_width
}

///|
pub fn MouseEncoderSize::screen_height(self : MouseEncoderSize) -> UInt32 {
  self.screen_height
}

///|
pub fn MouseEncoderSize::cell_width(self : MouseEncoderSize) -> UInt32 {
  self.cell_width
}

///|
pub fn MouseEncoderSize::cell_height(self : MouseEncoderSize) -> UInt32 {
  self.cell_height
}

///|
pub fn MouseEncoderSize::padding_top(self : MouseEncoderSize) -> UInt32 {
  self.padding_top
}

///|
pub fn MouseEncoderSize::padding_bottom(self : MouseEncoderSize) -> UInt32 {
  self.padding_bottom
}

///|
pub fn MouseEncoderSize::padding_right(self : MouseEncoderSize) -> UInt32 {
  self.padding_right
}

///|
pub fn MouseEncoderSize::padding_left(self : MouseEncoderSize) -> UInt32 {
  self.padding_left
}

///|
#derive(Eq, Debug)
struct MouseEncoder {
  mut event : @input.MouseEvent
  mut format : @input.MouseFormat
  mut size : MouseEncoderSize
  mut any_button_pressed : Bool
  mut track_last_cell : Bool
  mut last_cell : @point.Coordinate?
}

///|
pub fn MouseEncoder::new() -> MouseEncoder {
  {
    event: None,
    format: X10,
    size: default_mouse_encoder_size(),
    any_button_pressed: false,
    track_last_cell: false,
    last_cell: None,
  }
}

///|
pub fn MouseEncoder::event(self : MouseEncoder) -> @input.MouseEvent {
  self.event
}

///|
pub fn MouseEncoder::set_event(
  self : MouseEncoder,
  value : @input.MouseEvent,
) -> Unit {
  if self.event != value {
    self.last_cell = None
  }
  self.event = value
}

///|
pub fn MouseEncoder::format(self : MouseEncoder) -> @input.MouseFormat {
  self.format
}

///|
pub fn MouseEncoder::set_format(
  self : MouseEncoder,
  value : @input.MouseFormat,
) -> Unit {
  if self.format != value {
    self.last_cell = None
  }
  self.format = value
}

///|
pub fn MouseEncoder::size(self : MouseEncoder) -> MouseEncoderSize {
  self.size
}

///|
pub fn MouseEncoder::set_size(
  self : MouseEncoder,
  value : MouseEncoderSize,
) -> Unit {
  self.size = value
  self.last_cell = None
}

///|
pub fn MouseEncoder::any_button_pressed(self : MouseEncoder) -> Bool {
  self.any_button_pressed
}

///|
pub fn MouseEncoder::set_any_button_pressed(
  self : MouseEncoder,
  value : Bool,
) -> Unit {
  self.any_button_pressed = value
}

///|
pub fn MouseEncoder::track_last_cell(self : MouseEncoder) -> Bool {
  self.track_last_cell
}

///|
pub fn MouseEncoder::set_track_last_cell(
  self : MouseEncoder,
  value : Bool,
) -> Unit {
  self.track_last_cell = value
  if !value {
    self.last_cell = None
  }
}

///|
/// Adopt the mouse reporting mode and format the host terminal currently has
/// active. The terminal-aware wrapper that reads those values off a
/// `StreamTerminal` lives in the hub package; this leaf encoder stays decoupled
/// from the terminal and takes the resolved values directly.
pub fn MouseEncoder::sync(
  self : MouseEncoder,
  event : @input.MouseEvent,
  format : @input.MouseFormat,
) -> Unit {
  self.event = event
  self.format = format
  self.last_cell = None
}

///|
pub fn MouseEncoder::reset(self : MouseEncoder) -> Unit {
  self.last_cell = None
}

///|
pub fn MouseEncoder::encode(
  self : MouseEncoder,
  event : @input.MouseInputEvent,
) -> Bytes {
  if !mouse_should_report(event, self.event) {
    return b""
  }

  if event.action() != Release &&
    mouse_position_out_of_viewport(event.position(), self.size) {
    if !@input.mouse_event_sends_motion(self.event) || !self.any_button_pressed {
      return b""
    }
  }

  let cell = mouse_position_to_cell(event.position(), self.size)
  if event.action() == Motion &&
    self.format != SgrPixels &&
    self.track_last_cell {
    if self.last_cell == Some(cell) {
      return b""
    }
  }

  if self.track_last_cell {
    self.last_cell = Some(cell)
  }

  let code = mouse_button_code(event, self.event, self.format)
  guard code is Some(button_code) else { return b"" }

  match self.format {
    X10 => encode_mouse_x10(button_code, cell)
    Utf8 => encode_mouse_utf8(button_code, cell)
    Sgr => encode_mouse_sgr(button_code, cell, event.action())
    Urxvt => encode_mouse_urxvt(button_code, cell)
    SgrPixels =>
      encode_mouse_sgr_pixels(
        button_code,
        mouse_position_to_pixels(event.position(), self.size),
        event.action(),
      )
  }
}

///|
fn default_mouse_encoder_size() -> MouseEncoderSize {
  {
    screen_width: 1U,
    screen_height: 1U,
    cell_width: 1U,
    cell_height: 1U,
    padding_top: 0U,
    padding_bottom: 0U,
    padding_right: 0U,
    padding_left: 0U,
  }
}

///|
fn mouse_should_report(
  event : @input.MouseInputEvent,
  mode : @input.MouseEvent,
) -> Bool {
  match mode {
    None => false
    X10 =>
      match (event.action(), event.button()) {
        (Press, Some(Left)) | (Press, Some(Middle)) | (Press, Some(Right)) =>
          true
        _ => false
      }
    Normal => event.action() != Motion
    Button => event.button() != None
    Any => true
  }
}

///|
fn mouse_button_code(
  event : @input.MouseInputEvent,
  mode : @input.MouseEvent,
  format : @input.MouseFormat,
) -> Int32? {
  let mut code = match event.button() {
    None => 3
    Some(button) =>
      if event.action() == Release && format != Sgr && format != SgrPixels {
        3
      } else {
        match button {
          Left => 0
          Middle => 1
          Right => 2
          Four => 64
          Five => 65
          Six => 66
          Seven => 67
          Eight => 128
          Nine => 129
          _ => return None
        }
      }
  }

  if mode != X10 {
    if event.mods().shift() {
      code += 4
    }
    if event.mods().alt() {
      code += 8
    }
    if event.mods().ctrl() {
      code += 16
    }
  }

  if event.action() == Motion {
    code += 32
  }

  Some(code)
}

///|
fn encode_mouse_x10(button_code : Int32, cell : @point.Coordinate) -> Bytes {
  if cell.x().to_int() > 222 || cell.y().reinterpret_as_int() > 222 {
    return b""
  }

  Bytes::from_array([
    b'\x1B',
    b'[',
    b'M',
    (32 + button_code).to_byte(),
    (33 + cell.x().to_int()).to_byte(),
    (33 + cell.y().reinterpret_as_int()).to_byte(),
  ])
}

///|
fn encode_mouse_utf8(button_code : Int32, cell : @point.Coordinate) -> Bytes {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[M")
  buffer.write_byte((32 + button_code).to_byte())
  write_codepoint_utf8(buffer, 33 + cell.x().to_int())
  write_codepoint_utf8(buffer, 33 + cell.y().reinterpret_as_int())
  buffer.contents()
}

///|
fn encode_mouse_sgr(
  button_code : Int32,
  cell : @point.Coordinate,
  action : @input.MouseAction,
) -> Bytes {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[<")
  @ascii.write_uint_ascii(buffer, button_code.to_uint64())
  buffer.write_byte(b';')
  @ascii.write_uint_ascii(buffer, (cell.x().to_int() + 1).to_uint64())
  buffer.write_byte(b';')
  @ascii.write_uint_ascii(
    buffer,
    (cell.y().reinterpret_as_int() + 1).to_uint64(),
  )
  buffer.write_byte(mouse_action_final_byte(action))
  buffer.contents()
}

///|
fn encode_mouse_urxvt(button_code : Int32, cell : @point.Coordinate) -> Bytes {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[")
  @ascii.write_uint_ascii(buffer, (32 + button_code).to_uint64())
  buffer.write_byte(b';')
  @ascii.write_uint_ascii(buffer, (cell.x().to_int() + 1).to_uint64())
  buffer.write_byte(b';')
  @ascii.write_uint_ascii(
    buffer,
    (cell.y().reinterpret_as_int() + 1).to_uint64(),
  )
  buffer.write_byte(b'M')
  buffer.contents()
}

///|
fn encode_mouse_sgr_pixels(
  button_code : Int32,
  pixels : MousePixelPoint,
  action : @input.MouseAction,
) -> Bytes {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[<")
  @ascii.write_uint_ascii(buffer, button_code.to_uint64())
  buffer.write_byte(b';')
  write_signed_ascii(buffer, pixels.x)
  buffer.write_byte(b';')
  write_signed_ascii(buffer, pixels.y)
  buffer.write_byte(mouse_action_final_byte(action))
  buffer.contents()
}

///|
fn mouse_action_final_byte(action : @input.MouseAction) -> Byte {
  match action {
    Release => b'm'
    _ => b'M'
  }
}

///|
fn write_codepoint_utf8(buffer : @buffer.Buffer, codepoint : Int32) -> Unit {
  let scalar = if codepoint > 0x10FFFF {
    0xFFFDU.reinterpret_as_int()
  } else {
    codepoint
  }
  buffer.write_char_utf8(scalar.to_char().unwrap())
}

///|
fn write_signed_ascii(buffer : @buffer.Buffer, value : Int32) -> Unit {
  if value < 0 {
    buffer.write_byte(b'-')
    @ascii.write_uint_ascii(buffer, (0 - value).to_uint64())
    return
  }
  @ascii.write_uint_ascii(buffer, value.to_uint64())
}

///|
priv struct MousePixelPoint {
  x : Int32
  y : Int32
}

///|
fn mouse_position_out_of_viewport(
  pos : @input.MousePosition,
  size : MouseEncoderSize,
) -> Bool {
  pos.x().to_double() < 0.0 ||
  pos.y().to_double() < 0.0 ||
  pos.x().to_double() > size.screen_width.to_double() ||
  pos.y().to_double() > size.screen_height.to_double()
}

///|
fn mouse_position_to_cell(
  pos : @input.MousePosition,
  size : MouseEncoderSize,
) -> @point.Coordinate {
  let content_columns = mouse_encoder_columns(size)
  let content_rows = mouse_encoder_rows(size)
  let x = clamp_mouse_cell_index(
    pos.x().to_double() - size.padding_left.to_double(),
    size.cell_width,
    content_columns,
  )
  let y = clamp_mouse_cell_index(
    pos.y().to_double() - size.padding_top.to_double(),
    size.cell_height,
    content_rows,
  )
  @point.Coordinate::new(x.to_uint16(), y.reinterpret_as_uint())
}

///|
fn mouse_position_to_pixels(
  pos : @input.MousePosition,
  size : MouseEncoderSize,
) -> MousePixelPoint {
  {
    x: (pos.x().to_double() - size.padding_left.to_double()).round().to_int(),
    y: (pos.y().to_double() - size.padding_top.to_double()).round().to_int(),
  }
}

///|
fn clamp_mouse_cell_index(
  position : Double,
  cell_size : UInt32,
  cells : UInt32,
) -> Int32 {
  if cells <= 1U {
    return 0
  }
  if position <= 0.0 {
    return 0
  }

  let scaled = (position / cell_size.to_double()).floor().to_int()
  let max_index = cells.reinterpret_as_int() - 1
  if scaled > max_index {
    max_index
  } else {
    scaled
  }
}

///|
fn mouse_encoder_columns(size : MouseEncoderSize) -> UInt32 {
  let content_width = saturated_sub_uint(
    size.screen_width,
    size.padding_left + size.padding_right,
  )
  max_uint(content_width / size.cell_width, 1U)
}

///|
fn mouse_encoder_rows(size : MouseEncoderSize) -> UInt32 {
  let content_height = saturated_sub_uint(
    size.screen_height,
    size.padding_top + size.padding_bottom,
  )
  max_uint(content_height / size.cell_height, 1U)
}

///|
fn saturated_sub_uint(value : UInt32, other : UInt32) -> UInt32 {
  if value > other {
    value - other
  } else {
    0U
  }
}

///|
fn max_uint(a : UInt32, b : UInt32) -> UInt32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
pub extend MouseEncoderSize with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend MouseEncoderSize with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend MouseEncoderSize with @debug.Debug::{to_repr}

///|
pub extend MouseEncoder with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend MouseEncoder with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend MouseEncoder with @debug.Debug::{to_repr}
