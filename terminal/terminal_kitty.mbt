///|
/// Live read-only view of one screen's Kitty graphics state on a `Terminal`.
struct KittyGraphics {
  terminal : Terminal
  screen : @screen.TerminalScreen
}

///|
/// Live Kitty graphics placement handle bound to a `Terminal` screen.
struct KittyPlacement {
  terminal : Terminal
  screen : @screen.TerminalScreen
  entry : @kitty.Placement
}

///|
/// Iterator over `KittyPlacement` handles snapshotted from a `KittyGraphics` view.
struct KittyPlacementIterator {
  entries : Array[KittyPlacement]
  mut index : Int32
}

///|
pub fn Terminal::kitty_graphics(self : Terminal) -> KittyGraphics {
  { terminal: self, screen: self.active_screen(), }
}

///|
pub fn KittyGraphics::image_storage_limit(self : KittyGraphics) -> UInt32 {
  self.terminal.screen_storage(self.screen).kitty_graphics.image_storage_limit()
}

///|
pub fn KittyGraphics::supports_file_medium(self : KittyGraphics) -> Bool {
  self.terminal.host.kitty_mediums.file()
}

///|
pub fn KittyGraphics::supports_temporary_file_medium(
  self : KittyGraphics,
) -> Bool {
  self.terminal.host.kitty_mediums.temporary_file()
}

///|
pub fn KittyGraphics::supports_shared_memory_medium(
  self : KittyGraphics,
) -> Bool {
  self.terminal.host.kitty_mediums.shared_memory()
}

///|
pub fn KittyGraphics::image(
  self : KittyGraphics,
  image_id : UInt32,
) -> @kitty.Image? {
  self.terminal.screen_storage(self.screen).kitty_graphics.image(image_id)
}

///|
pub fn KittyGraphics::placement_iterator(
  self : KittyGraphics,
  layer~ : @kitty.PlacementLayer = All,
) -> KittyPlacementIterator {
  let state = self.terminal.screen_storage(self.screen).kitty_graphics
  let entries : Array[KittyPlacement] = []
  for entry in state.placements(layer~) {
    entries.push({ terminal: self.terminal, screen: self.screen, entry, })
  }
  { entries, index: 0, }
}

///|
pub fn KittyPlacementIterator::next(
  self : KittyPlacementIterator,
) -> KittyPlacement? {
  if self.index < 0 || self.index >= self.entries.length() {
    None
  } else {
    let current = self.entries[self.index]
    self.index += 1
    Some(current)
  }
}

///|
pub fn KittyPlacement::image(self : KittyPlacement) -> @kitty.Image {
  self.entry.image()
}

///|
pub fn KittyPlacement::image_id(self : KittyPlacement) -> UInt32 {
  self.entry.image_id()
}

///|
pub fn KittyPlacement::placement_id(self : KittyPlacement) -> UInt32 {
  self.entry.placement_id()
}

///|
pub fn KittyPlacement::is_virtual(self : KittyPlacement) -> Bool {
  self.entry.is_virtual()
}

///|
pub fn KittyPlacement::x_offset(self : KittyPlacement) -> UInt32 {
  self.entry.x_offset()
}

///|
pub fn KittyPlacement::y_offset(self : KittyPlacement) -> UInt32 {
  self.entry.y_offset()
}

///|
pub fn KittyPlacement::source_x(self : KittyPlacement) -> UInt32 {
  self.entry.source_x()
}

///|
pub fn KittyPlacement::source_y(self : KittyPlacement) -> UInt32 {
  self.entry.source_y()
}

///|
pub fn KittyPlacement::source_width(self : KittyPlacement) -> UInt32 {
  self.entry.source_width()
}

///|
pub fn KittyPlacement::source_height(self : KittyPlacement) -> UInt32 {
  self.entry.source_height()
}

///|
pub fn KittyPlacement::columns(self : KittyPlacement) -> UInt32 {
  self.entry.columns()
}

///|
pub fn KittyPlacement::rows(self : KittyPlacement) -> UInt32 {
  self.entry.rows()
}

///|
pub fn KittyPlacement::z(self : KittyPlacement) -> Int32 {
  self.entry.z()
}

///|
pub fn KittyPlacement::rect(self : KittyPlacement) -> Selection? {
  let live = self.terminal.screen_storage(self.screen)
  self.entry.rect(
    screen=self.screen,
    grid=live.grid,
    scrollback=live.scrollback,
    width_px=self.terminal.width_px,
    height_px=self.terminal.height_px,
  )
}

///|
pub fn KittyPlacement::pixel_size(self : KittyPlacement) -> @kitty.PixelSize {
  let live = self.terminal.screen_storage(self.screen)
  self.entry.pixel_size(
    grid=live.grid,
    width_px=self.terminal.width_px,
    height_px=self.terminal.height_px,
  )
}

///|
pub fn KittyPlacement::grid_size(self : KittyPlacement) -> @kitty.GridSize {
  let live = self.terminal.screen_storage(self.screen)
  self.entry.grid_size(
    grid=live.grid,
    width_px=self.terminal.width_px,
    height_px=self.terminal.height_px,
  )
}

///|
pub fn KittyPlacement::viewport_position(
  self : KittyPlacement,
) -> @kitty.ViewportPosition? {
  let live = self.terminal.screen_storage(self.screen)
  self.entry.viewport_position(
    grid=live.grid,
    scrollback=live.scrollback,
    width_px=self.terminal.width_px,
    height_px=self.terminal.height_px,
  )
}

///|
pub fn KittyPlacement::source_rect(self : KittyPlacement) -> @kitty.SourceRect {
  self.entry.source_rect()
}

///|
pub fn KittyPlacement::render_info(self : KittyPlacement) -> @kitty.RenderInfo {
  let live = self.terminal.screen_storage(self.screen)
  self.entry.render_info(
    grid=live.grid,
    scrollback=live.scrollback,
    width_px=self.terminal.width_px,
    height_px=self.terminal.height_px,
  )
}

///|
fn Terminal::apply_kitty_exec_result(
  self : Terminal,
  result : @kitty.ExecResult,
) -> Unit {
  if result.response() is Some(encoded) {
    self.write_pty(encoded)
  }
  if result.cursor_advance() is Some(advance) {
    for _ in 0..<advance.index_rows() {
      self.index()
    }
    if self.screen.scrollback.pin_x(advance.pin()) is Some(x) {
      let target_col = (x.to_int() + advance.cols().reinterpret_as_int() + 1).to_uint16()
      self.screen.cursor.set_cursor_pos(
        self.screen.cursor.y() + 1,
        target_col,
        false,
      )
    }
  }
}

///|
fn Terminal::handle_apc_command(
  self : Terminal,
  command : @kitty.ApcCommand?,
  allow_suspend~ : Bool = false,
) -> @kitty.PendingMedium? {
  match command {
    Some(Kitty(command)) => {
      let mediums = if allow_suspend {
        self.host.kitty_mediums
      } else {
        @kitty.MediumSupport::none()
      }
      match
        self.screen.kitty_graphics.execute_step(
          command,
          grid=self.screen.grid,
          scrollback=self.screen.scrollback,
          cursor_x=self.screen.cursor.x(),
          cursor_y=self.screen.cursor.y(),
          width_px=self.width_px,
          height_px=self.height_px,
          mediums~,
        ) {
        Done(result) => {
          self.apply_kitty_exec_result(result)
          None
        }
        NeedMedium(pending) => Some(pending)
      }
    }
    None => None
  }
}

///|
fn Terminal::complete_kitty_medium(
  self : Terminal,
  pending : @kitty.PendingMedium,
  data : Bytes,
) -> Unit {
  let result = self.screen.kitty_graphics.complete_medium(
    pending,
    data,
    grid=self.screen.grid,
    scrollback=self.screen.scrollback,
    cursor_x=self.screen.cursor.x(),
    cursor_y=self.screen.cursor.y(),
    width_px=self.width_px,
    height_px=self.height_px,
  )
  self.apply_kitty_exec_result(result)
}

///|
fn Terminal::fail_kitty_medium(
  self : Terminal,
  pending : @kitty.PendingMedium,
  error : @kitty.MediumError,
) -> Unit {
  let result = self.screen.kitty_graphics.fail_medium(
    pending,
    error,
    scrollback=self.screen.scrollback,
  )
  self.apply_kitty_exec_result(result)
}
