///|
const DefaultImageStorageLimit : UInt32 = 320_000_000U

///|
const PlacementBelowBackgroundThreshold : Int32 = -1_073_741_824

///|
#derive(Eq, Debug)
pub(all) enum PlacementLayer {
  All
  BelowBackground
  BelowText
  AboveText
}

///|
#derive(Eq, Debug)
struct ViewportPosition {
  col : Int32
  row : Int32
}

///|
#derive(Eq, Debug)
struct RenderInfo {
  pixel_size : PixelSize
  grid_size : GridSize
  viewport_position : ViewportPosition?
  source_rect : SourceRect
}

///|
/// Live screen geometry snapshot queried by `Graphics` and `Placement` views.
struct ScreenMetrics {
  grid : @screen.ScreenGridState
  scrollback : @screen.PageList
  width_px : UInt32
  height_px : UInt32
}

///|
pub fn ScreenMetrics::new(
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> ScreenMetrics {
  { grid, scrollback, width_px, height_px, }
}

///|
struct Graphics {
  state : State
  screen : @screen.TerminalScreen
  metrics : () -> ScreenMetrics
  mediums : MediumSupport
}

///|
struct Placement {
  screen : @screen.TerminalScreen
  metrics : () -> ScreenMetrics
  image_snapshot : Image
  placement : KittyGraphicsPlacement
}

///|
struct PlacementIterator {
  entries : Array[Placement]
  mut index : Int32
}

///|
pub fn State::view(
  self : State,
  screen~ : @screen.TerminalScreen,
  metrics~ : () -> ScreenMetrics,
  mediums~ : MediumSupport = MediumSupport::none(),
) -> Graphics {
  { state: self, screen, metrics, mediums, }
}

///|
pub fn Graphics::image_storage_limit(self : Graphics) -> UInt32 {
  ignore(self)
  DefaultImageStorageLimit
}

///|
pub fn Graphics::supports_file_medium(self : Graphics) -> Bool {
  self.mediums.file()
}

///|
pub fn Graphics::supports_temporary_file_medium(self : Graphics) -> Bool {
  self.mediums.temporary_file()
}

///|
pub fn Graphics::supports_shared_memory_medium(self : Graphics) -> Bool {
  self.mediums.shared_memory()
}

///|
pub fn Graphics::image(self : Graphics, image_id : UInt32) -> Image? {
  self.state.image_by_id(image_id)
}

///|
pub fn Graphics::placement_iterator(
  self : Graphics,
  layer~ : PlacementLayer = All,
) -> PlacementIterator {
  { entries: public_placements(self, layer), index: 0, }
}

///|
pub fn PlacementIterator::next(self : PlacementIterator) -> Placement? {
  if self.index < 0 || self.index >= self.entries.length() {
    None
  } else {
    let current = self.entries[self.index]
    self.index += 1
    Some(current)
  }
}

///|
pub fn Placement::image(self : Placement) -> Image {
  self.image_snapshot
}

///|
pub fn Placement::image_id(self : Placement) -> UInt32 {
  self.placement.image_id
}

///|
pub fn Placement::placement_id(self : Placement) -> UInt32 {
  self.placement.placement_id
}

///|
pub fn Placement::is_virtual(self : Placement) -> Bool {
  self.placement.is_virtual()
}

///|
pub fn Placement::x_offset(self : Placement) -> UInt32 {
  self.placement.x_offset
}

///|
pub fn Placement::y_offset(self : Placement) -> UInt32 {
  self.placement.y_offset
}

///|
pub fn Placement::source_x(self : Placement) -> UInt32 {
  self.placement.source_x
}

///|
pub fn Placement::source_y(self : Placement) -> UInt32 {
  self.placement.source_y
}

///|
pub fn Placement::source_width(self : Placement) -> UInt32 {
  self.placement.source_width
}

///|
pub fn Placement::source_height(self : Placement) -> UInt32 {
  self.placement.source_height
}

///|
pub fn Placement::columns(self : Placement) -> UInt32 {
  self.placement.columns
}

///|
pub fn Placement::rows(self : Placement) -> UInt32 {
  self.placement.rows
}

///|
pub fn Placement::z(self : Placement) -> Int32 {
  self.placement.z
}

///|
pub fn Placement::rect(self : Placement) -> @screen.Selection? {
  let placement_pin = match self.placement.location {
    Pin(pin) => pin
    Virtual => return None
  }
  let m = (self.metrics)()
  let size = self.grid_size()
  if size.cols() == 0U || size.rows() == 0U {
    return None
  }

  let top_left_point = match
    m.scrollback.point_from_pin(m.grid, placement_pin, Screen) {
    Some(value) => value
    None => return None
  }
  let pin_x = match m.scrollback.pin_x(placement_pin) {
    Some(value) => value
    None => return None
  }
  let total_rows = m.scrollback.total_rows(m.grid.rows()).reinterpret_as_int()
  if total_rows <= 0 {
    return None
  }

  let end_y = kitty_min_int(
    top_left_point.y().reinterpret_as_int() +
    size.rows().reinterpret_as_int() -
    1,
    total_rows - 1,
  )
  let end_x = kitty_min_int(
    pin_x.to_int() + size.cols().reinterpret_as_int() - 1,
    m.grid.cols().to_int() - 1,
  )
  let bottom_right = match
    m.scrollback.pin(
      m.grid,
      Screen(
        @screen.Coordinate::new(end_x.to_uint16(), end_y.reinterpret_as_uint()),
      ),
    ) {
    Some(value) => value
    None => return None
  }
  let top_left = match m.scrollback.pin_from_tracked_pin(placement_pin) {
    Some(value) => value
    None => {
      m.scrollback.untrack_pin(bottom_right)
      return None
    }
  }
  Some(
    @screen.Selection::new(
      @screen.Pin::new(screen=self.screen, pin=top_left),
      @screen.Pin::new(screen=self.screen, pin=bottom_right),
      true,
    ),
  )
}

///|
pub fn Placement::pixel_size(self : Placement) -> PixelSize {
  let m = (self.metrics)()
  self.placement.pixel_size(
    self.image_snapshot,
    m.grid.cols(),
    m.grid.rows(),
    m.width_px,
    m.height_px,
  )
}

///|
pub fn Placement::grid_size(self : Placement) -> GridSize {
  let m = (self.metrics)()
  self.placement.grid_size(
    self.image_snapshot,
    m.grid.cols(),
    m.grid.rows(),
    m.width_px,
    m.height_px,
  )
}

///|
pub fn Placement::viewport_position(self : Placement) -> ViewportPosition? {
  let placement_pin = match self.placement.location {
    Pin(pin) => pin
    Virtual => return None
  }
  let m = (self.metrics)()
  let screen = m.scrollback.point_from_pin(m.grid, placement_pin, Screen)
  let pin_x = match m.scrollback.pin_x(placement_pin) {
    Some(value) => value
    None => return None
  }
  match screen {
    None => None
    Some(screen_coord) => {
      let size = self.grid_size()
      let row = screen_coord.y().reinterpret_as_int() -
        m.scrollback.viewport_row_offset()
      let bottom = row + size.rows().reinterpret_as_int()
      if bottom <= 0 || row >= m.grid.rows().to_int() {
        None
      } else {
        Some({ col: pin_x.to_int(), row, })
      }
    }
  }
}

///|
pub fn Placement::source_rect(self : Placement) -> SourceRect {
  self.placement.source_rect(self.image_snapshot)
}

///|
pub fn Placement::render_info(self : Placement) -> RenderInfo {
  {
    pixel_size: self.pixel_size(),
    grid_size: self.grid_size(),
    viewport_position: self.viewport_position(),
    source_rect: self.source_rect(),
  }
}

///|
pub fn ViewportPosition::col(self : ViewportPosition) -> Int32 {
  self.col
}

///|
pub fn ViewportPosition::row(self : ViewportPosition) -> Int32 {
  self.row
}

///|
pub fn RenderInfo::pixel_size(self : RenderInfo) -> PixelSize {
  self.pixel_size
}

///|
pub fn RenderInfo::grid_size(self : RenderInfo) -> GridSize {
  self.grid_size
}

///|
pub fn RenderInfo::viewport_position(self : RenderInfo) -> ViewportPosition? {
  self.viewport_position
}

///|
pub fn RenderInfo::source_rect(self : RenderInfo) -> SourceRect {
  self.source_rect
}

///|
fn public_placements(
  owner : Graphics,
  layer : PlacementLayer,
) -> Array[Placement] {
  let result : Array[Placement] = []
  for placement in owner.state.placements() {
    if !layer.matches(placement.z) {
      continue
    }
    match owner.state.image_by_id(placement.image_id) {
      Some(image) =>
        result.push({
          screen: owner.screen,
          metrics: owner.metrics,
          image_snapshot: image,
          placement,
        })
      None => ()
    }
  }
  result
}

///|
fn PlacementLayer::matches(self : PlacementLayer, z : Int32) -> Bool {
  match self {
    All => true
    BelowBackground => z < PlacementBelowBackgroundThreshold
    BelowText => z >= PlacementBelowBackgroundThreshold && z < 0
    AboveText => z >= 0
  }
}

///|
fn kitty_min_int(left : Int32, right : Int32) -> Int32 {
  if left <= right {
    left
  } else {
    right
  }
}
