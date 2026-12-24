///|
#derive(Eq)
priv enum KittyGraphicsQuiet {
  No
  Ok
  Failures
}

///|
#derive(Eq, Debug)
pub(all) enum Format {
  Rgb
  Rgba
  Png
}

///|
fn Format::bytes_per_pixel(self : Format) -> UInt32 {
  match self {
    Rgb => 3U
    Rgba => 4U
    Png => 0U
  }
}

///|
#derive(Eq)
priv enum KittyImageMedium {
  Direct
  File
  TemporaryFile
  SharedMemory
}

///|
#derive(Eq, Debug)
pub(all) enum Compression {
  None
  ZlibDeflate
}

///|
priv struct KittyImageTransmission {
  mut format : Format
  mut medium : KittyImageMedium
  mut width : UInt32
  mut height : UInt32
  mut size : UInt32
  mut offset : UInt32
  mut image_id : UInt32
  mut image_number : UInt32
  mut placement_id : UInt32
  mut compression : Compression
  mut more_chunks : Bool
}

///|
fn KittyImageTransmission::new() -> KittyImageTransmission {
  {
    format: Rgba,
    medium: Direct,
    width: 0U,
    height: 0U,
    size: 0U,
    offset: 0U,
    image_id: 0U,
    image_number: 0U,
    placement_id: 0U,
    compression: None,
    more_chunks: false,
  }
}

///|
#derive(Eq)
priv enum KittyImageCursorMovement {
  After
  None
}

///|
priv struct KittyImageDisplay {
  mut image_id : UInt32
  mut image_number : UInt32
  mut placement_id : UInt32
  mut x : UInt32
  mut y : UInt32
  mut width : UInt32
  mut height : UInt32
  mut x_offset : UInt32
  mut y_offset : UInt32
  mut columns : UInt32
  mut rows : UInt32
  mut cursor_movement : KittyImageCursorMovement
  mut virtual_placement : Bool
  mut parent_id : UInt32
  mut parent_placement_id : UInt32
  mut horizontal_offset : Int32
  mut vertical_offset : Int32
  mut z : Int32
}

///|
fn KittyImageDisplay::new() -> KittyImageDisplay {
  {
    image_id: 0U,
    image_number: 0U,
    placement_id: 0U,
    x: 0U,
    y: 0U,
    width: 0U,
    height: 0U,
    x_offset: 0U,
    y_offset: 0U,
    columns: 0U,
    rows: 0U,
    cursor_movement: After,
    virtual_placement: false,
    parent_id: 0U,
    parent_placement_id: 0U,
    horizontal_offset: 0,
    vertical_offset: 0,
    z: 0,
  }
}

///|
priv struct KittyGraphicsDeleteById {
  delete : Bool
  image_id : UInt32
  placement_id : UInt32
}

///|
priv struct KittyGraphicsDeleteByNumber {
  delete : Bool
  image_number : UInt32
  placement_id : UInt32
}

///|
priv struct KittyGraphicsDeleteIntersectCell {
  delete : Bool
  x : UInt32
  y : UInt32
}

///|
priv struct KittyGraphicsDeleteIntersectCellZ {
  delete : Bool
  x : UInt32
  y : UInt32
  z : Int32
}

///|
priv struct KittyGraphicsDeleteRange {
  delete : Bool
  first : UInt32
  last : UInt32
}

///|
priv struct KittyGraphicsDeleteColumn {
  delete : Bool
  x : UInt32
}

///|
priv struct KittyGraphicsDeleteRow {
  delete : Bool
  y : UInt32
}

///|
priv struct KittyGraphicsDeleteZ {
  delete : Bool
  z : Int32
}

///|
priv enum KittyGraphicsDelete {
  All(Bool)
  Id(KittyGraphicsDeleteById)
  Newest(KittyGraphicsDeleteByNumber)
  IntersectCursor(Bool)
  AnimationFrames(Bool)
  IntersectCell(KittyGraphicsDeleteIntersectCell)
  IntersectCellZ(KittyGraphicsDeleteIntersectCellZ)
  Range(KittyGraphicsDeleteRange)
  Column(KittyGraphicsDeleteColumn)
  Row(KittyGraphicsDeleteRow)
  Z(KittyGraphicsDeleteZ)
}

///|
priv struct KittyGraphicsTransmitAndDisplay {
  transmission : KittyImageTransmission
  display : KittyImageDisplay
}

///|
priv enum KittyGraphicsControl {
  Query(KittyImageTransmission)
  Transmit(KittyImageTransmission)
  TransmitAndDisplay(KittyGraphicsTransmitAndDisplay)
  Display(KittyImageDisplay)
  Delete(KittyGraphicsDelete)
  Unsupported(Byte)
}

///|
struct Command {
  control : KittyGraphicsControl
  quiet : KittyGraphicsQuiet
  data : Bytes
}

///|
priv struct KittyGraphicsResponse {
  mut id : UInt32
  image_number : UInt32
  placement_id : UInt32
  mut message : Bytes
}

///|
fn KittyGraphicsResponse::new(
  id~ : UInt32 = 0U,
  image_number~ : UInt32 = 0U,
  placement_id~ : UInt32 = 0U,
  message~ : Bytes = b"OK",
) -> KittyGraphicsResponse {
  { id, image_number, placement_id, message, }
}

///|
fn KittyGraphicsResponse::ok(self : KittyGraphicsResponse) -> Bool {
  self.message == b"OK"
}

///|
fn KittyGraphicsResponse::empty(self : KittyGraphicsResponse) -> Bool {
  self.id == 0U && self.image_number == 0U
}

///|
fn KittyGraphicsResponse::encode(self : KittyGraphicsResponse) -> Bytes {
  if self.empty() {
    return b""
  }

  let buffer = Buffer()
  let mut prior = false
  buffer.write_bytesview(b"\x1B_G")
  if self.id > 0U {
    prior = true
    buffer.write_byte(b'i')
    buffer.write_byte(b'=')
    @ascii.write_uint_ascii(buffer, self.id.to_uint64())
  }
  if self.image_number > 0U {
    if prior {
      buffer.write_byte(b',')
    } else {
      prior = true
    }
    buffer.write_byte(b'I')
    buffer.write_byte(b'=')
    @ascii.write_uint_ascii(buffer, self.image_number.to_uint64())
  }
  if self.placement_id > 0U {
    if prior {
      buffer.write_byte(b',')
    }
    buffer.write_byte(b'p')
    buffer.write_byte(b'=')
    @ascii.write_uint_ascii(buffer, self.placement_id.to_uint64())
  }
  buffer.write_byte(b';')
  buffer.write_bytesview(self.message)
  buffer.write_bytesview(b"\x1B\\")
  buffer.contents()
}

///|
#derive(Eq)
priv enum KittyGraphicsParseState {
  ControlKey
  ControlKeyIgnore
  ControlValue
  ControlValueIgnore
  Data
}

///|
/// Dense key-value table for Kitty graphics control parameters, mirroring
/// upstream `graphics_command.zig::KV`. Recognized keys are single ASCII
/// letters (`a`..`z` -> 0..25, `A`..`Z` -> 26..51); lookup is a single bit
/// test on `present` plus an indexed load from `values`.
priv struct KittyGraphicsKv {
  values : FixedArray[UInt32]
  mut present : UInt64
}

///|
fn KittyGraphicsKv::new() -> KittyGraphicsKv {
  { values: FixedArray::make(52, 0U), present: 0UL, }
}

///|
fn KittyGraphicsKv::clear(self : KittyGraphicsKv) -> Unit {
  self.present = 0UL
}

///|
fn kitty_kv_index(key : Byte) -> Int32 {
  if key >= b'a' && key <= b'z' {
    key.to_int() - b'a'.to_int()
  } else if key >= b'A' && key <= b'Z' {
    26 + key.to_int() - b'A'.to_int()
  } else {
    -1
  }
}

///|
fn KittyGraphicsKv::put(
  self : KittyGraphicsKv,
  key : Byte,
  value : UInt32,
) -> Unit {
  let idx = kitty_kv_index(key)
  if idx >= 0 {
    self.values[idx] = value
    self.present = self.present | (1UL << idx)
  }
}

///|
fn KittyGraphicsKv::get(self : KittyGraphicsKv, key : Byte) -> UInt32? {
  let idx = kitty_kv_index(key)
  if idx < 0 || (self.present & (1UL << idx)) == 0UL {
    None
  } else {
    Some(self.values[idx])
  }
}

///|
fn KittyGraphicsKv::get_u32_or(
  self : KittyGraphicsKv,
  key : Byte,
  fallback : UInt32,
) -> UInt32 {
  let idx = kitty_kv_index(key)
  if idx < 0 || (self.present & (1UL << idx)) == 0UL {
    fallback
  } else {
    self.values[idx]
  }
}

///|
fn KittyGraphicsKv::get_i32_or(
  self : KittyGraphicsKv,
  key : Byte,
  fallback : Int32,
) -> Int32 {
  let idx = kitty_kv_index(key)
  if idx < 0 || (self.present & (1UL << idx)) == 0UL {
    fallback
  } else {
    self.values[idx].reinterpret_as_int()
  }
}

///|
/// Return `Some(fallback)` when `key` is omitted, `Some(byte)` when `key`
/// fits in `Byte`, and `None` when `key` is present with a value > 255.
fn KittyGraphicsKv::get_byte_or(
  self : KittyGraphicsKv,
  key : Byte,
  fallback : Byte,
) -> Byte? {
  let idx = kitty_kv_index(key)
  if idx < 0 || (self.present & (1UL << idx)) == 0UL {
    Some(fallback)
  } else {
    let value = self.values[idx]
    if value <= 255U {
      Some(value.to_byte())
    } else {
      None
    }
  }
}

///|
fn parse_command_bytes(
  buffer : BytesView,
  kv~ : KittyGraphicsKv = KittyGraphicsKv::new(),
) -> Command? {
  kv.clear()
  let mut state = KittyGraphicsParseState::ControlKey
  let mut current_key : Byte = 0
  let mut token_start = 0
  let mut data_start = buffer.length()

  for index, byte in buffer {
    match state {
      ControlKey =>
        if byte == b'=' {
          if index - token_start != 1 {
            state = ControlValueIgnore
          } else {
            current_key = buffer[token_start]
            token_start = index + 1
            state = ControlValue
          }
        } else if byte == b';' {
          state = Data
          data_start = index + 1
          break
        } else if index - token_start + 1 > 11 {
          state = ControlKeyIgnore
        }
      ControlKeyIgnore => if byte == b'=' { state = ControlValueIgnore }
      ControlValue =>
        if byte == b',' {
          guard finish_kitty_graphics_kv(
            kv, current_key, buffer, token_start, index,
          ) else {
            return None
          }
          token_start = index + 1
          state = ControlKey
        } else if byte == b';' {
          guard finish_kitty_graphics_kv(
            kv, current_key, buffer, token_start, index,
          ) else {
            return None
          }
          state = Data
          data_start = index + 1
          break
        } else if index - token_start + 1 > 11 {
          state = ControlValueIgnore
        }
      ControlValueIgnore =>
        if byte == b',' {
          token_start = index + 1
          state = ControlKey
        } else if byte == b';' {
          state = Data
          data_start = index + 1
          break
        }
      Data => break
    }
  }

  if state == ControlKey || state == ControlKeyIgnore {
    return None
  }
  if state == ControlValue &&
    !finish_kitty_graphics_kv(
      kv,
      current_key,
      buffer,
      token_start,
      buffer.length(),
    ) {
    return None
  }

  let control = match build_kitty_graphics_control(kv) {
    Some(value) => value
    None => return None
  }
  let quiet = match build_kitty_graphics_quiet(kv) {
    Some(value) => value
    None => return None
  }
  let payload = match decode_kitty_graphics_base64(buffer[data_start:]) {
    Some(value) => value
    None => return None
  }
  Some({ control, quiet, data: payload, })
}

///|
fn finish_kitty_graphics_kv(
  kv : KittyGraphicsKv,
  key : Byte,
  buffer : BytesView,
  start : Int32,
  end_ : Int32,
) -> Bool {
  if end_ <= start {
    return false
  }
  match key {
    b'z' | b'H' | b'V' =>
      match @ascii.parse_i32_ascii(buffer, start, end_) {
        Some(value) => {
          kv.put(key, value.reinterpret_as_uint())
          true
        }
        None => false
      }
    b'f'
    | b's'
    | b'v'
    | b'S'
    | b'O'
    | b'i'
    | b'I'
    | b'p'
    | b'm'
    | b'q'
    | b'x'
    | b'y'
    | b'w'
    | b'h'
    | b'X'
    | b'Y'
    | b'c'
    | b'r'
    | b'C'
    | b'U'
    | b'P'
    | b'Q' =>
      match @ascii.parse_u32_ascii(buffer, start, end_) {
        Some(value) => {
          kv.put(key, value)
          true
        }
        None => false
      }
    _ => {
      if end_ - start == 1 {
        let byte = buffer[start]
        if byte < b'0' || byte > b'9' {
          kv.put(key, byte.to_uint())
          return true
        }
      }
      match @ascii.parse_u32_ascii(buffer, start, end_) {
        Some(value) => {
          kv.put(key, value)
          true
        }
        None => false
      }
    }
  }
}

///|
fn build_kitty_graphics_control(kv : KittyGraphicsKv) -> KittyGraphicsControl? {
  guard kv.get_byte_or(b'a', b't') is Some(action) else { return None }
  match action {
    b'q' =>
      match parse_kitty_graphics_transmission(kv) {
        Some(value) => Some(Query(value))
        None => None
      }
    b't' =>
      match parse_kitty_graphics_transmission(kv) {
        Some(value) => Some(Transmit(value))
        None => None
      }
    b'T' =>
      match parse_kitty_graphics_transmission(kv) {
        Some(transmission) =>
          match parse_kitty_graphics_display(kv) {
            Some(display) =>
              Some(TransmitAndDisplay({ transmission, display, }))
            None => None
          }
        None => None
      }
    b'p' =>
      match parse_kitty_graphics_display(kv) {
        Some(value) => Some(Display(value))
        None => None
      }
    b'd' =>
      match parse_kitty_graphics_delete(kv) {
        Some(value) => Some(Delete(value))
        None => None
      }
    b'f' | b'a' | b'c' => Some(Unsupported(action))
    _ => None
  }
}

///|
fn build_kitty_graphics_quiet(kv : KittyGraphicsKv) -> KittyGraphicsQuiet? {
  match kv.get(b'q') {
    None => Some(No)
    Some(0U) => Some(No)
    Some(1U) => Some(Ok)
    Some(2U) => Some(Failures)
    Some(_) => None
  }
}

///|
fn parse_kitty_graphics_transmission(
  kv : KittyGraphicsKv,
) -> KittyImageTransmission? {
  let result = KittyImageTransmission::new()

  match kv.get_u32_or(b'f', 32U) {
    24U => result.format = Rgb
    32U => result.format = Rgba
    100U => result.format = Png
    _ => return None
  }

  guard kv.get_byte_or(b't', b'd') is Some(medium) else { return None }
  match medium {
    b'd' => result.medium = Direct
    b'f' => result.medium = File
    b't' => result.medium = TemporaryFile
    b's' => result.medium = SharedMemory
    _ => return None
  }

  result.width = kv.get_u32_or(b's', 0U)
  result.height = kv.get_u32_or(b'v', 0U)
  result.size = kv.get_u32_or(b'S', 0U)
  result.offset = kv.get_u32_or(b'O', 0U)
  result.image_id = kv.get_u32_or(b'i', 0U)
  result.image_number = kv.get_u32_or(b'I', 0U)
  result.placement_id = kv.get_u32_or(b'p', 0U)

  if kv.get(b'o') is Some(compression) {
    if compression == b'z'.to_uint() {
      result.compression = ZlibDeflate
    } else {
      return None
    }
  }

  if result.medium == Direct {
    result.more_chunks = kv.get_u32_or(b'm', 0U) > 0U
  }

  Some(result)
}

///|
fn parse_kitty_graphics_display(kv : KittyGraphicsKv) -> KittyImageDisplay? {
  let result = KittyImageDisplay::new()

  result.image_id = kv.get_u32_or(b'i', 0U)
  result.image_number = kv.get_u32_or(b'I', 0U)
  result.placement_id = kv.get_u32_or(b'p', 0U)
  result.x = kv.get_u32_or(b'x', 0U)
  result.y = kv.get_u32_or(b'y', 0U)
  result.width = kv.get_u32_or(b'w', 0U)
  result.height = kv.get_u32_or(b'h', 0U)
  result.x_offset = kv.get_u32_or(b'X', 0U)
  result.y_offset = kv.get_u32_or(b'Y', 0U)
  result.columns = kv.get_u32_or(b'c', 0U)
  result.rows = kv.get_u32_or(b'r', 0U)
  match kv.get_u32_or(b'C', 0U) {
    0U => result.cursor_movement = After
    1U => result.cursor_movement = None
    _ => return None
  }
  match kv.get_u32_or(b'U', 0U) {
    0U => result.virtual_placement = false
    1U => result.virtual_placement = true
    _ => return None
  }
  result.z = kv.get_i32_or(b'z', 0)
  result.parent_id = kv.get_u32_or(b'P', 0U)
  result.parent_placement_id = kv.get_u32_or(b'Q', 0U)
  result.horizontal_offset = kv.get_i32_or(b'H', 0)
  result.vertical_offset = kv.get_i32_or(b'V', 0)

  Some(result)
}

///|
fn parse_kitty_graphics_delete(kv : KittyGraphicsKv) -> KittyGraphicsDelete? {
  guard kv.get_byte_or(b'd', b'a') is Some(selector) else { return None }
  match selector {
    b'a' => Some(All(false))
    b'A' => Some(All(true))
    b'i' =>
      Some(
        Id({
          delete: false,
          image_id: kv.get_u32_or(b'i', 0U),
          placement_id: kv.get_u32_or(b'p', 0U),
        }),
      )
    b'I' =>
      Some(
        Id({
          delete: true,
          image_id: kv.get_u32_or(b'i', 0U),
          placement_id: kv.get_u32_or(b'p', 0U),
        }),
      )
    b'n' =>
      Some(
        Newest({
          delete: false,
          image_number: kv.get_u32_or(b'I', 0U),
          placement_id: kv.get_u32_or(b'p', 0U),
        }),
      )
    b'N' =>
      Some(
        Newest({
          delete: true,
          image_number: kv.get_u32_or(b'I', 0U),
          placement_id: kv.get_u32_or(b'p', 0U),
        }),
      )
    b'c' => Some(IntersectCursor(false))
    b'C' => Some(IntersectCursor(true))
    b'f' => Some(AnimationFrames(false))
    b'F' => Some(AnimationFrames(true))
    b'p' =>
      Some(
        IntersectCell({
          delete: false,
          x: kv.get_u32_or(b'x', 0U),
          y: kv.get_u32_or(b'y', 0U),
        }),
      )
    b'P' =>
      Some(
        IntersectCell({
          delete: true,
          x: kv.get_u32_or(b'x', 0U),
          y: kv.get_u32_or(b'y', 0U),
        }),
      )
    b'q' =>
      Some(
        IntersectCellZ({
          delete: false,
          x: kv.get_u32_or(b'x', 0U),
          y: kv.get_u32_or(b'y', 0U),
          z: kv.get_i32_or(b'z', 0),
        }),
      )
    b'Q' =>
      Some(
        IntersectCellZ({
          delete: true,
          x: kv.get_u32_or(b'x', 0U),
          y: kv.get_u32_or(b'y', 0U),
          z: kv.get_i32_or(b'z', 0),
        }),
      )
    b'r' | b'R' => {
      let first = match kv.get(b'x') {
        Some(value) => value
        None => return None
      }
      let last = match kv.get(b'y') {
        Some(value) => value
        None => return None
      }
      if first > last {
        return None
      }
      Some(Range({ delete: selector == b'R', first, last, }))
    }
    b'x' => Some(Column({ delete: false, x: kv.get_u32_or(b'x', 0U), }))
    b'X' => Some(Column({ delete: true, x: kv.get_u32_or(b'x', 0U), }))
    b'y' => Some(Row({ delete: false, y: kv.get_u32_or(b'y', 0U), }))
    b'Y' => Some(Row({ delete: true, y: kv.get_u32_or(b'y', 0U), }))
    b'z' => Some(Z({ delete: false, z: kv.get_i32_or(b'z', 0), }))
    b'Z' => Some(Z({ delete: true, z: kv.get_i32_or(b'z', 0), }))
    _ => None
  }
}

///|
fn decode_kitty_graphics_base64(data : BytesView) -> Bytes? {
  if data.length() == 0 {
    return Some(b"")
  }
  let text = @utf8.decode(data) catch { _ => return None }
  let decoded = @base64.decode(text) catch { _ => return None }
  Some(decoded)
}
