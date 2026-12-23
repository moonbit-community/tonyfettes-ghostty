///|
const KittyGraphicsMaxDimension : UInt32 = 10_000U

///|
const KittyGraphicsNextImageIdStart : UInt32 = 2147483647U

///|
priv suberror KittyGraphicsValidationError {
  InvalidData
  DimensionsRequired
  DimensionsTooLarge
  DataTooLarge
  UnsupportedMedium
}

///|
fn kitty_graphics_error_message(error : KittyGraphicsValidationError) -> Bytes {
  match error {
    InvalidData => b"EINVAL: invalid data"
    DimensionsRequired => b"EINVAL: dimensions required"
    DimensionsTooLarge => b"EINVAL: dimensions too large"
    DataTooLarge => b"EFBIG: image data too large"
    UnsupportedMedium => b"EINVAL: unsupported medium"
  }
}

///|
priv enum PendingKittyKind {
  Query
  Transmit(KittyImageDisplay?)
}

///|
priv enum KittyGraphicsPlacementLocation {
  Pin(@screen.PageListPin)
  Virtual
}

///|
#derive(Eq, Debug)
struct Image {
  mut id : UInt32
  number : UInt32
  width : UInt32
  height : UInt32
  format : Format
  compression : Compression
  data : Bytes
  mut implicit_id : Bool
  transmit_seq : UInt64
}

///|
priv struct KittyGraphicsLoadingImage {
  image : Image
  explicit_id : Bool
  placement_id : UInt32
  data : Buffer
  display : KittyImageDisplay?
  mut quiet : KittyGraphicsQuiet
}

///|
fn KittyGraphicsLoadingImage::new(
  transmission : KittyImageTransmission,
  data : Bytes,
  quiet : KittyGraphicsQuiet,
  display : KittyImageDisplay?,
) -> KittyGraphicsLoadingImage {
  let buf = Buffer(capacity=data.length())
  buf.write_bytesview(data)
  {
    image: {
      id: transmission.image_id,
      number: transmission.image_number,
      width: transmission.width,
      height: transmission.height,
      format: transmission.format,
      compression: transmission.compression,
      data: b"",
      implicit_id: false,
      transmit_seq: 0UL,
    },
    explicit_id: transmission.image_id > 0U,
    placement_id: transmission.placement_id,
    data: buf,
    display,
    quiet,
  }
}

///|
fn KittyGraphicsLoadingImage::append(
  self : KittyGraphicsLoadingImage,
  data : Bytes,
) -> Unit {
  self.data.write_bytesview(data)
}

///|
priv struct KittyGraphicsPlacement {
  image_id : UInt32
  placement_id : UInt32
  external : Bool
  location : KittyGraphicsPlacementLocation
  x_offset : UInt32
  y_offset : UInt32
  source_x : UInt32
  source_y : UInt32
  source_width : UInt32
  source_height : UInt32
  columns : UInt32
  rows : UInt32
  z : Int32
}

///|
#derive(Eq, Debug)
struct SourceRect {
  x : UInt32
  y : UInt32
  width : UInt32
  height : UInt32
}

///|
#derive(Eq, Debug)
struct PixelSize {
  width : UInt32
  height : UInt32
}

///|
#derive(Eq, Debug)
struct GridSize {
  cols : UInt32
  rows : UInt32
}

///|
fn KittyGraphicsPlacement::is_virtual(self : KittyGraphicsPlacement) -> Bool {
  match self.location {
    Pin(_) => false
    Virtual => true
  }
}

///|
fn KittyGraphicsPlacement::untrack(
  self : KittyGraphicsPlacement,
  scrollback : @screen.PageList,
) -> Unit {
  match self.location {
    Pin(pin) => scrollback.untrack_pin(pin)
    Virtual => ()
  }
}

///|
fn KittyGraphicsPlacement::source_rect(
  self : KittyGraphicsPlacement,
  image : Image,
) -> SourceRect {
  let x = kitty_graphics_min_uint(self.source_x, image.width)
  let y = kitty_graphics_min_uint(self.source_y, image.height)
  let width = kitty_graphics_min_uint(
    if self.source_width > 0U {
      self.source_width
    } else {
      image.width
    },
    image.width - x,
  )
  let height = kitty_graphics_min_uint(
    if self.source_height > 0U {
      self.source_height
    } else {
      image.height
    },
    image.height - y,
  )
  { x, y, width, height, }
}

///|
fn KittyGraphicsPlacement::pixel_size(
  self : KittyGraphicsPlacement,
  image : Image,
  terminal_cols : @screen.CellCountInt,
  terminal_rows : @screen.CellCountInt,
  width_px : UInt32,
  height_px : UInt32,
) -> PixelSize {
  let source = self.source_rect(image)
  if self.columns == 0U && self.rows == 0U {
    return { width: source.width, height: source.height, }
  }

  let cell_width = if terminal_cols.to_uint() == 0U {
    0U
  } else {
    width_px / terminal_cols.to_uint()
  }
  let cell_height = if terminal_rows.to_uint() == 0U {
    0U
  } else {
    height_px / terminal_rows.to_uint()
  }

  if self.columns > 0U && self.rows > 0U {
    return {
      width: cell_width * self.columns,
      height: cell_height * self.rows,
    }
  }

  if source.width == 0U || source.height == 0U {
    return { width: 0U, height: 0U, }
  }

  if self.columns > 0U {
    let width = cell_width * self.columns
    let aspect = source.height.to_double() / source.width.to_double()
    let height = (width.to_double() * aspect).round().to_uint()
    return { width, height, }
  }

  let height = cell_height * self.rows
  let aspect = source.width.to_double() / source.height.to_double()
  let width = (height.to_double() * aspect).round().to_uint()
  { width, height, }
}

///|
fn KittyGraphicsPlacement::grid_size(
  self : KittyGraphicsPlacement,
  image : Image,
  terminal_cols : @screen.CellCountInt,
  terminal_rows : @screen.CellCountInt,
  width_px : UInt32,
  height_px : UInt32,
) -> GridSize {
  if self.columns > 0U && self.rows > 0U {
    return { cols: self.columns, rows: self.rows, }
  }

  let pixel_size = self.pixel_size(
    image, terminal_cols, terminal_rows, width_px, height_px,
  )
  let cell_width = if terminal_cols.to_uint() == 0U {
    0U
  } else {
    width_px / terminal_cols.to_uint()
  }
  let cell_height = if terminal_rows.to_uint() == 0U {
    0U
  } else {
    height_px / terminal_rows.to_uint()
  }

  let cols = if cell_width == 0U {
    0U
  } else {
    div_ceil_uint(pixel_size.width + self.x_offset, cell_width)
  }
  let rows = if cell_height == 0U {
    0U
  } else {
    div_ceil_uint(pixel_size.height + self.y_offset, cell_height)
  }
  { cols, rows, }
}

///|
struct State {
  mut next_image_id : UInt32
  mut lowest_free_explicit_id : UInt32
  mut next_internal_placement_id : UInt32
  mut next_transmit_seq : UInt64
  mut total_bytes : UInt64
  mut images : Array[Image]
  image_ids : Set[UInt32]
  mut placements : Array[KittyGraphicsPlacement]
  mut loading : KittyGraphicsLoadingImage?
}

///|
pub fn State::new() -> State {
  {
    next_image_id: KittyGraphicsNextImageIdStart,
    lowest_free_explicit_id: 1U,
    next_internal_placement_id: 0U,
    next_transmit_seq: 0UL,
    total_bytes: 0UL,
    images: [],
    image_ids: Set([]),
    placements: [],
    loading: None,
  }
}

///|
pub fn State::full_reset(self : State, scrollback : @screen.PageList) -> Unit {
  self.next_image_id = KittyGraphicsNextImageIdStart
  self.lowest_free_explicit_id = 1U
  self.next_internal_placement_id = 0U
  self.next_transmit_seq = 0UL
  self.total_bytes = 0UL
  self.images = []
  self.image_ids.clear()
  self.clear_placements(scrollback)
  self.loading = None
}

///|
fn State::placements(self : State) -> Array[KittyGraphicsPlacement] {
  self.placements
}

///|
fn State::image_by_id(self : State, image_id : UInt32) -> Image? {
  let mut index = 0
  while index < self.images.length() {
    if self.images[index].id == image_id {
      return Some(self.images[index])
    }
    index += 1
  }
  None
}

///|
fn State::image_by_number(self : State, image_number : UInt32) -> Image? {
  let mut newest : Image? = None
  for image in self.images {
    if image.number == image_number {
      match newest {
        Some(current) =>
          if image.transmit_seq > current.transmit_seq {
            newest = Some(image)
          }
        None => newest = Some(image)
      }
    }
  }
  newest
}

///|
fn State::allocate_explicit_image_id(self : State) -> UInt32 {
  let mut candidate = self.lowest_free_explicit_id
  while candidate < 0xFFFF_FFFFU && self.image_ids.contains(candidate) {
    candidate += 1U
  }
  self.lowest_free_explicit_id = candidate
  candidate
}

///|
fn State::allocate_implicit_image_id(self : State) -> UInt32 {
  let start = self.next_image_id
  let mut candidate = start
  while true {
    let next = if candidate == 0xFFFF_FFFFU { 1U } else { candidate + 1U }
    if candidate != 0U && !self.image_ids.contains(candidate) {
      self.next_image_id = next
      return candidate
    }
    if next == start {
      self.next_image_id = next
      return candidate
    }
    candidate = next
  }
  start
}

///|
fn State::reserve_transmit_seq(self : State) -> UInt64 {
  let seq = self.next_transmit_seq
  self.next_transmit_seq += 1UL
  seq
}

///|
fn State::add_image(
  self : State,
  scrollback : @screen.PageList,
  image : Image,
  limit~ : UInt64 = DefaultImageStorageLimit.to_uint64(),
) -> Unit {
  if self.image_ids.contains(image.id) {
    let next : Array[Image] = []
    for existing in self.images {
      if existing.id == image.id {
        self.total_bytes -= existing.data.length().to_uint64()
      } else {
        next.push(existing)
      }
    }
    self.images = next
    self.image_ids.remove(image.id)
  }

  let new_bytes = image.data.length().to_uint64()
  if self.total_bytes + new_bytes > limit && self.images.length() > 0 {
    let placed_ids : Set[UInt32] = Set([])
    for placement in self.placements {
      placed_ids.insert(placement.image_id)
    }
    while self.total_bytes + new_bytes > limit && self.images.length() > 0 {
      let mut victim : Image? = None
      let mut victim_placed = true
      for existing in self.images {
        let is_placed = placed_ids.contains(existing.id)
        let better = match victim {
          None => true
          Some(current) =>
            if victim_placed && !is_placed {
              true
            } else if victim_placed == is_placed {
              existing.transmit_seq < current.transmit_seq
            } else {
              false
            }
        }
        if better {
          victim = Some(existing)
          victim_placed = is_placed
        }
      }
      match victim {
        Some(chosen) => {
          self.delete_by_id(scrollback, chosen.id, 0U, true)
          placed_ids.remove(chosen.id)
        }
        None => break
      }
    }
  }

  self.images.push(image)
  self.image_ids.insert(image.id)
  self.total_bytes += new_bytes
}

///|
fn State::add_placement(
  self : State,
  scrollback : @screen.PageList,
  image_id : UInt32,
  requested_id : UInt32,
  location : KittyGraphicsPlacementLocation,
  display : KittyImageDisplay,
) -> KittyGraphicsPlacement {
  let external = requested_id != 0U
  let placement_id = if external {
    requested_id
  } else {
    let id = self.next_internal_placement_id
    self.next_internal_placement_id += 1U
    id
  }

  let placement : KittyGraphicsPlacement = {
    image_id,
    placement_id,
    external,
    location,
    x_offset: display.x_offset,
    y_offset: display.y_offset,
    source_x: display.x,
    source_y: display.y,
    source_width: display.width,
    source_height: display.height,
    columns: display.columns,
    rows: display.rows,
    z: display.z,
  }

  let next : Array[KittyGraphicsPlacement] = []
  for existing in self.placements {
    if external &&
      existing.image_id == image_id &&
      existing.external &&
      existing.placement_id == placement_id {
      existing.untrack(scrollback)
    } else {
      next.push(existing)
    }
  }
  next.push(placement)
  self.placements = next
  placement
}

///|
fn State::delete_all(
  self : State,
  scrollback : @screen.PageList,
  delete_images : Bool,
) -> Unit {
  if self.placements.length() == 0 &&
    (!delete_images || self.images.length() == 0) {
    return
  }
  self.clear_placements(scrollback)
  if delete_images {
    self.images = []
    self.image_ids.clear()
    self.total_bytes = 0UL
    self.lowest_free_explicit_id = 1U
  }
}

///|
fn State::delete_by_id(
  self : State,
  scrollback : @screen.PageList,
  image_id : UInt32,
  placement_id : UInt32,
  delete_unused : Bool,
) -> Unit {
  let next : Array[KittyGraphicsPlacement] = []
  for placement in self.placements {
    let matches = if placement_id == 0U {
      placement.image_id == image_id
    } else {
      placement.image_id == image_id &&
      placement.external &&
      placement.placement_id == placement_id
    }
    if matches {
      placement.untrack(scrollback)
    } else {
      next.push(placement)
    }
  }
  self.placements = next
  if delete_unused {
    self.delete_image_if_unused(image_id)
  }
}

///|
fn State::delete_newest(
  self : State,
  scrollback : @screen.PageList,
  image_number : UInt32,
  placement_id : UInt32,
  delete_unused : Bool,
) -> Unit {
  match self.image_by_number(image_number) {
    Some(image) =>
      self.delete_by_id(scrollback, image.id, placement_id, delete_unused)
    None => ()
  }
}

///|
fn State::clear_placements(self : State, scrollback : @screen.PageList) -> Unit {
  for placement in self.placements {
    placement.untrack(scrollback)
  }
  self.placements = []
}

///|
fn State::delete_image_if_unused(self : State, image_id : UInt32) -> Unit {
  for placement in self.placements {
    if placement.image_id == image_id {
      return
    }
  }

  let next : Array[Image] = []
  for image in self.images {
    if image.id == image_id {
      self.total_bytes -= image.data.length().to_uint64()
    } else {
      next.push(image)
    }
  }
  self.images = next
  self.image_ids.remove(image_id)
  if image_id > 0U && image_id < self.lowest_free_explicit_id {
    self.lowest_free_explicit_id = image_id
  }
}

///|
fn kitty_graphics_validate_transmission_header(
  transmission : KittyImageTransmission,
) -> Unit raise KittyGraphicsValidationError {
  if transmission.medium != Direct {
    raise UnsupportedMedium
  }
}

///|
fn kitty_png_image_to_rgba(decoded : @images.Image) -> Bytes {
  match decoded {
    NRGBA(img) => Bytes::from_array(img.pix)
    // `bobzhang/images/png` emits `RGBA` only for opaque 8-bit RGB without
    // `tRNS` (alpha = 0xFF), where premultiplied and straight RGBA are identical.
    RGBA(img) => Bytes::from_array(img.pix)
    NRGBA64({ pix, .. }) | RGBA64({ pix, .. }) => {
      let pixel_count = pix.length() / 8
      let out = FixedArray::make(pixel_count * 4, b'\x00')
      for i = 0; i < pixel_count; i = i + 1 {
        let s = i * 8
        let d = i * 4
        out[d] = pix[s]
        out[d + 1] = pix[s + 2]
        out[d + 2] = pix[s + 4]
        out[d + 3] = pix[s + 6]
      }
      Bytes::from_array(out)
    }
    _ => Bytes::from_array(decoded.to_nrgba().pix)
  }
}

///|
fn decode_kitty_png(
  png_bytes : Bytes,
) -> (UInt32, UInt32, Bytes) raise KittyGraphicsValidationError {
  let config = @png.decode_config(png_bytes) catch { _ => raise InvalidData }
  if config.width <= 0 || config.height <= 0 {
    raise DimensionsRequired
  }
  let width = config.width.reinterpret_as_uint()
  let height = config.height.reinterpret_as_uint()
  if width > KittyGraphicsMaxDimension || height > KittyGraphicsMaxDimension {
    raise DimensionsTooLarge
  }
  let rgba_bytes = width.to_uint64() * height.to_uint64() * 4UL
  if rgba_bytes > DefaultImageStorageLimit.to_uint64() {
    raise DimensionsTooLarge
  }
  let max_pixels = (DefaultImageStorageLimit / 4U).reinterpret_as_int()
  let decoded = @png.decode(png_bytes, max_pixels~) catch {
    _ => raise InvalidData
  }
  (width, height, kitty_png_image_to_rgba(decoded))
}

///|
fn prepare_external_medium_request(
  transmission : KittyImageTransmission,
  medium : Medium,
  path : Bytes,
  mediums : MediumSupport,
) -> MediumRequest raise KittyGraphicsValidationError {
  if !mediums.supports(medium) {
    raise UnsupportedMedium
  }
  if transmission.format != Png {
    if transmission.width == 0U || transmission.height == 0U {
      raise DimensionsRequired
    }
    if transmission.width > KittyGraphicsMaxDimension ||
      transmission.height > KittyGraphicsMaxDimension {
      raise DimensionsTooLarge
    }
    let expected = transmission.width.to_uint64() *
      transmission.height.to_uint64() *
      transmission.format.bytes_per_pixel().to_uint64()
    if expected > DefaultImageStorageLimit.to_uint64() {
      raise DimensionsTooLarge
    }
  }
  if transmission.size > DefaultImageStorageLimit {
    raise DataTooLarge
  }
  if !validate_medium_path(path) {
    raise InvalidData
  }
  let effective_size = if transmission.size > 0U {
    transmission.size
  } else if medium == SharedMemory &&
    transmission.compression == None &&
    transmission.format != Png {
    (transmission.width.to_uint64() *
    transmission.height.to_uint64() *
    transmission.format.bytes_per_pixel().to_uint64()).to_uint()
  } else {
    0U
  }
  {
    medium,
    path,
    offset: transmission.offset,
    size: effective_size,
    max_bytes: DefaultImageStorageLimit,
  }
}

///|
fn finalize_kitty_graphics_bytes(
  image : Image,
  payload : Bytes,
  transmit_seq : UInt64,
) -> Image raise KittyGraphicsValidationError {
  let mut width = image.width
  let mut height = image.height
  let mut format = image.format
  let mut data = payload

  if format != Png {
    if width == 0U || height == 0U {
      raise DimensionsRequired
    }
    if width > KittyGraphicsMaxDimension || height > KittyGraphicsMaxDimension {
      raise DimensionsTooLarge
    }
    let expected = width.to_uint64() *
      height.to_uint64() *
      format.bytes_per_pixel().to_uint64()
    if expected > DefaultImageStorageLimit.to_uint64() {
      raise DimensionsTooLarge
    }
  }

  if image.compression == ZlibDeflate {
    let max_output_bytes = if format == Png {
      DefaultImageStorageLimit.reinterpret_as_int()
    } else {
      (width.to_uint64() *
      height.to_uint64() *
      format.bytes_per_pixel().to_uint64()).to_int()
    }
    data = @zlib.decompress(data, max_output_bytes~) catch {
      _ => raise InvalidData
    }
  }

  if format == Png {
    let (decoded_width, decoded_height, decoded_rgba) = decode_kitty_png(data)
    width = decoded_width
    height = decoded_height
    format = Rgba
    data = decoded_rgba
  }

  if width == 0U || height == 0U {
    raise DimensionsRequired
  }
  if width > KittyGraphicsMaxDimension || height > KittyGraphicsMaxDimension {
    raise DimensionsTooLarge
  }

  let expected_len = width.to_uint64() *
    height.to_uint64() *
    format.bytes_per_pixel().to_uint64()
  if expected_len > DefaultImageStorageLimit.to_uint64() ||
    data.length().to_uint64() > DefaultImageStorageLimit.to_uint64() {
    raise InvalidData
  }
  if data.length().to_uint64() != expected_len {
    raise InvalidData
  }

  {
    id: image.id,
    number: image.number,
    width,
    height,
    format,
    compression: None,
    data,
    implicit_id: image.implicit_id,
    transmit_seq,
  }
}

///|
fn finalize_kitty_graphics_loading(
  loading : KittyGraphicsLoadingImage,
  transmit_seq : UInt64,
) -> Image raise KittyGraphicsValidationError {
  finalize_kitty_graphics_bytes(
    loading.image,
    loading.data.to_bytes(),
    transmit_seq,
  )
}

///|
fn kitty_graphics_image_header(transmission : KittyImageTransmission) -> Image {
  {
    id: transmission.image_id,
    number: transmission.image_number,
    width: transmission.width,
    height: transmission.height,
    format: transmission.format,
    compression: transmission.compression,
    data: b"",
    implicit_id: false,
    transmit_seq: 0UL,
  }
}

///|
fn div_ceil_uint(value : UInt32, divisor : UInt32) -> UInt32 {
  if divisor == 0U {
    return 0U
  }
  (value + divisor - 1U) / divisor
}

///|
fn kitty_graphics_min_uint(left : UInt32, right : UInt32) -> UInt32 {
  if left <= right {
    left
  } else {
    right
  }
}

///|
pub fn Image::id(self : Image) -> UInt32 {
  self.id
}

///|
pub fn Image::number(self : Image) -> UInt32 {
  self.number
}

///|
pub fn Image::width(self : Image) -> UInt32 {
  self.width
}

///|
pub fn Image::height(self : Image) -> UInt32 {
  self.height
}

///|
pub fn Image::format(self : Image) -> Format {
  self.format
}

///|
pub fn Image::compression(self : Image) -> Compression {
  self.compression
}

///|
pub fn Image::data(self : Image) -> Bytes {
  self.data
}

///|
pub fn PixelSize::width(self : PixelSize) -> UInt32 {
  self.width
}

///|
pub fn PixelSize::height(self : PixelSize) -> UInt32 {
  self.height
}

///|
pub fn GridSize::cols(self : GridSize) -> UInt32 {
  self.cols
}

///|
pub fn GridSize::rows(self : GridSize) -> UInt32 {
  self.rows
}

///|
pub fn SourceRect::x(self : SourceRect) -> UInt32 {
  self.x
}

///|
pub fn SourceRect::y(self : SourceRect) -> UInt32 {
  self.y
}

///|
pub fn SourceRect::width(self : SourceRect) -> UInt32 {
  self.width
}

///|
pub fn SourceRect::height(self : SourceRect) -> UInt32 {
  self.height
}
