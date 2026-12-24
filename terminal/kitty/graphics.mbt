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
/// Snapshot of a Kitty graphics placement paired with its backing `Image`.
///
/// Geometry queries take explicit screen geometry (`grid`, `scrollback`,
/// `width_px`, `height_px`) so `terminal/kitty` stays free of back-references
/// to `Terminal`.
struct Placement {
  image_snapshot : Image
  placement : KittyGraphicsPlacement
}

///|
pub fn State::image_storage_limit(self : State) -> UInt32 {
  ignore(self)
  DefaultImageStorageLimit
}

///|
pub fn State::image(self : State, image_id : UInt32) -> Image? {
  self.image_by_id(image_id)
}

///|
pub fn State::placements(
  self : State,
  layer~ : PlacementLayer = All,
) -> Array[Placement] {
  let result : Array[Placement] = []
  for placement in self.placements {
    if !layer.matches(placement.z) {
      continue
    }
    match self.image_by_id(placement.image_id) {
      Some(image) => result.push({ image_snapshot: image, placement, })
      None => ()
    }
  }
  result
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
pub fn Placement::rect(
  self : Placement,
  screen~ : @screen.TerminalScreen,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> @screen.Selection? {
  let placement_pin = match self.placement.location {
    Pin(pin) => pin
    Virtual => return None
  }
  let size = self.grid_size(grid~, width_px~, height_px~)
  if size.cols() == 0U || size.rows() == 0U {
    return None
  }

  let top_left_point = match
    scrollback.point_from_pin(grid, placement_pin, Screen) {
    Some(value) => value
    None => return None
  }
  let pin_x = match scrollback.pin_x(placement_pin) {
    Some(value) => value
    None => return None
  }
  let total_rows = scrollback.total_rows(grid.rows()).reinterpret_as_int()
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
    grid.cols().to_int() - 1,
  )
  let bottom_right = match
    scrollback.pin(
      grid,
      Screen(
        @screen.Coordinate::new(end_x.to_uint16(), end_y.reinterpret_as_uint()),
      ),
    ) {
    Some(value) => value
    None => return None
  }
  let top_left = match scrollback.pin_from_tracked_pin(placement_pin) {
    Some(value) => value
    None => {
      scrollback.untrack_pin(bottom_right)
      return None
    }
  }
  Some(
    @screen.Selection::new(
      @screen.Pin::new(screen~, pin=top_left),
      @screen.Pin::new(screen~, pin=bottom_right),
      true,
    ),
  )
}

///|
pub fn Placement::pixel_size(
  self : Placement,
  grid~ : @screen.ScreenGridState,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> PixelSize {
  self.placement.pixel_size(
    self.image_snapshot,
    grid.cols(),
    grid.rows(),
    width_px,
    height_px,
  )
}

///|
pub fn Placement::grid_size(
  self : Placement,
  grid~ : @screen.ScreenGridState,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> GridSize {
  self.placement.grid_size(
    self.image_snapshot,
    grid.cols(),
    grid.rows(),
    width_px,
    height_px,
  )
}

///|
pub fn Placement::viewport_position(
  self : Placement,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> ViewportPosition? {
  let placement_pin = match self.placement.location {
    Pin(pin) => pin
    Virtual => return None
  }
  let screen_point = scrollback.point_from_pin(grid, placement_pin, Screen)
  let pin_x = match scrollback.pin_x(placement_pin) {
    Some(value) => value
    None => return None
  }
  match screen_point {
    None => None
    Some(screen_coord) => {
      let size = self.grid_size(grid~, width_px~, height_px~)
      let row = screen_coord.y().reinterpret_as_int() -
        scrollback.viewport_row_offset()
      let bottom = row + size.rows().reinterpret_as_int()
      if bottom <= 0 || row >= grid.rows().to_int() {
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
pub fn Placement::render_info(
  self : Placement,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> RenderInfo {
  {
    pixel_size: self.pixel_size(grid~, width_px~, height_px~),
    grid_size: self.grid_size(grid~, width_px~, height_px~),
    viewport_position: self.viewport_position(
      grid~,
      scrollback~,
      width_px~,
      height_px~,
    ),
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
