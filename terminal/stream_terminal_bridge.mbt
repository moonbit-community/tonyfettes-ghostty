///|
const DefaultRows : @screen.CellCountInt = 24

///|
const DefaultColumns : @screen.CellCountInt = 80

///|
const DefaultMaxScrollback : Int32 = 10_000

///|
priv struct StreamTerminalBridgeState {
  effects : StreamTerminalBridgeEffects
  apc_handler : ApcHandler
  protected_state : @screen.ScreenProtectedState
  display_state : @screen.TerminalDisplayState
  colors : @color.TerminalColors
  mut modes : @vt.ModeState
  input_flags : TerminalInputFlags
  kitty_keyboard : KittyKeyboardState
  mut tabstops : @screen.TerminalTabstopsState
  hyperlink : @screen.ScreenHyperlinkState
  metadata : @screen.TerminalMetadataState
  mut primary_storage : TerminalScreenStorage
  mut alternate_storage : TerminalScreenStorage
  mut screen : TerminalScreenStorage
  mut charset : @screen.ScreenCharsetState
  mut current_style : @screen.CellStyle
  mut previous_char : UInt32?
  mut mouse_event : @input.MouseEvent
  mut mouse_format : @input.MouseFormat
  mut palette_dirty : Bool
  mut active_screen : @screen.TerminalScreen
  mut width_px : UInt32
  mut height_px : UInt32
  mut scrollback_cleared : Bool
}

///|
fn StreamTerminalBridgeState::with_effects(
  effects : StreamTerminalBridgeEffects,
) -> StreamTerminalBridgeState {
  let primary_storage = TerminalScreenStorage::new(
    DefaultRows,
    DefaultColumns,
    DefaultMaxScrollback,
  )
  let alternate_storage = TerminalScreenStorage::new(
    DefaultRows,
    DefaultColumns,
    0,
  )
  {
    effects,
    apc_handler: ApcHandler::new(),
    protected_state: @screen.ScreenProtectedState::new(),
    display_state: @screen.TerminalDisplayState::new(),
    colors: @color.TerminalColors::new(),
    modes: @vt.ModeState::new(),
    input_flags: TerminalInputFlags::new(),
    kitty_keyboard: KittyKeyboardState::new(),
    tabstops: @screen.TerminalTabstopsState::new(DefaultColumns),
    hyperlink: @screen.ScreenHyperlinkState::new(),
    metadata: @screen.TerminalMetadataState::new(),
    primary_storage,
    alternate_storage,
    screen: primary_storage,
    charset: @screen.ScreenCharsetState::new(),
    current_style: @screen.CellStyle::new(),
    previous_char: None,
    mouse_event: None,
    mouse_format: X10,
    palette_dirty: false,
    active_screen: Primary,
    width_px: 0U,
    height_px: 0U,
    scrollback_cleared: false,
  }
}

///|
fn StreamTerminalBridgeState::screen_storage(
  self : StreamTerminalBridgeState,
  screen : @screen.TerminalScreen,
) -> TerminalScreenStorage {
  match screen {
    Primary => self.primary_storage
    Alternate => self.alternate_storage
  }
}

///|
fn StreamTerminalBridgeState::palette_dirty(
  self : StreamTerminalBridgeState,
) -> Bool {
  self.palette_dirty
}

///|
fn StreamTerminalBridgeState::clear_palette_dirty(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.palette_dirty = false
}

///|
fn StreamTerminalBridgeState::take_scrollback_cleared(
  self : StreamTerminalBridgeState,
) -> Bool {
  let value = self.scrollback_cleared
  self.scrollback_cleared = false
  value
}

///|
fn StreamTerminalBridgeState::mode_enabled(
  self : StreamTerminalBridgeState,
  mode : @vt.Mode,
) -> Bool {
  self.modes.get(mode)
}

///|
fn StreamTerminalBridgeState::cursor_x(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.cursor.x()
}

///|
fn StreamTerminalBridgeState::cursor_y(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.cursor.y()
}

///|
fn StreamTerminalBridgeState::cursor_visual_style(
  self : StreamTerminalBridgeState,
) -> @screen.CursorVisualStyle {
  self.screen.cursor.visual_style()
}

///|
fn StreamTerminalBridgeState::cursor_visible(
  self : StreamTerminalBridgeState,
) -> Bool {
  self.modes.get(CursorVisible)
}

///|
fn StreamTerminalBridgeState::cursor_pending_wrap(
  self : StreamTerminalBridgeState,
) -> Bool {
  self.screen.cursor.pending_wrap()
}

///|
fn StreamTerminalBridgeState::cursor_top_margin(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.cursor.top_margin()
}

///|
fn StreamTerminalBridgeState::cursor_bottom_margin(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.cursor.bottom_margin()
}

///|
fn StreamTerminalBridgeState::cursor_left_margin(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.cursor.left_margin()
}

///|
fn StreamTerminalBridgeState::cursor_right_margin(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.cursor.right_margin()
}

///|
fn StreamTerminalBridgeState::modify_other_keys_2(
  self : StreamTerminalBridgeState,
) -> Bool {
  self.input_flags.modify_other_keys_2()
}

///|
fn StreamTerminalBridgeState::kitty_keyboard_flags(
  self : StreamTerminalBridgeState,
) -> @vt.KittyKeyboardFlags {
  self.kitty_keyboard.current()
}

///|
fn StreamTerminalBridgeState::mouse_event(
  self : StreamTerminalBridgeState,
) -> @input.MouseEvent {
  self.mouse_event
}

///|
fn StreamTerminalBridgeState::mouse_format(
  self : StreamTerminalBridgeState,
) -> @input.MouseFormat {
  self.mouse_format
}

///|
fn StreamTerminalBridgeState::mouse_tracking(
  self : StreamTerminalBridgeState,
) -> Bool {
  self.mouse_event != None
}

///|
fn StreamTerminalBridgeState::current_style_snapshot(
  self : StreamTerminalBridgeState,
) -> @screen.CellStyle {
  self.current_style
}

///|
fn StreamTerminalBridgeState::title(
  self : StreamTerminalBridgeState,
) -> String? {
  self.metadata.title()
}

///|
fn StreamTerminalBridgeState::set_title(
  self : StreamTerminalBridgeState,
  title : String,
) -> Unit {
  self.metadata.set_title(title)
}

///|
fn StreamTerminalBridgeState::pwd(self : StreamTerminalBridgeState) -> String? {
  self.metadata.pwd()
}

///|
fn StreamTerminalBridgeState::set_pwd(
  self : StreamTerminalBridgeState,
  pwd : String,
) -> Unit {
  self.metadata.set_pwd(pwd)
}

///|
fn StreamTerminalBridgeState::set_default_foreground_color(
  self : StreamTerminalBridgeState,
  color : @color.RGB?,
) -> Unit {
  self.colors.set_default_foreground(color)
  self.palette_dirty = true
}

///|
fn StreamTerminalBridgeState::set_default_background_color(
  self : StreamTerminalBridgeState,
  color : @color.RGB?,
) -> Unit {
  self.colors.set_default_background(color)
  self.palette_dirty = true
}

///|
fn StreamTerminalBridgeState::set_default_cursor_color(
  self : StreamTerminalBridgeState,
  color : @color.RGB?,
) -> Unit {
  self.colors.set_default_cursor(color)
  self.palette_dirty = true
}

///|
fn StreamTerminalBridgeState::set_default_palette(
  self : StreamTerminalBridgeState,
  palette : Array[@color.RGB]?,
) -> Bool {
  if !self.colors.set_default_palette(palette) {
    return false
  }
  self.palette_dirty = true
  true
}

///|
fn StreamTerminalBridgeState::screen_row_snapshot(
  self : StreamTerminalBridgeState,
  row : @screen.CellCountInt,
) -> @screen.PageRowState? {
  self.screen.scrollback.row(self.screen.grid, row)
}

///|
fn StreamTerminalBridgeState::screen_cell_snapshot(
  self : StreamTerminalBridgeState,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState? {
  self.screen.scrollback.cell(self.screen.grid, row, col)
}

///|
fn StreamTerminalBridgeState::screen_cell_hyperlink_snapshot(
  self : StreamTerminalBridgeState,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.CellHyperlink? {
  self.screen.scrollback.cell_hyperlink(self.screen.grid, row, col)
}

///|
fn StreamTerminalBridgeState::screen_cell_hyperlink_id_snapshot(
  self : StreamTerminalBridgeState,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.HyperlinkId {
  self.screen.scrollback.cell_hyperlink_id(self.screen.grid, row, col)
}

///|
// Return the [start, end] viewport row range of the semantic zone containing
// `row`. A semantic zone is a maximal run of rows with compatible prompt state:
//   - None rows form an output zone
//   - A Prompt row followed by zero or more PromptContinuation rows form a
//     prompt zone
// Returns None when no OSC 133 sequences have been seen yet.
fn StreamTerminalBridgeState::semantic_prompt_row_range(
  self : StreamTerminalBridgeState,
  row : @screen.CellCountInt,
) -> (@screen.CellCountInt, @screen.CellCountInt)? {
  guard self.screen.semantic.seen() else { return None }
  let prompt = match self.screen.scrollback.row(self.screen.grid, row) {
    None => return None
    Some(r) => r.semantic_prompt()
  }
  let total = self.rows()
  // Walk backward to find start of zone.
  let mut start = row
  while start.to_int() > 0 {
    let prev = (start.to_int() - 1).to_uint16()
    let prev_prompt = match self.screen.scrollback.row(self.screen.grid, prev) {
      None => break
      Some(r) => r.semantic_prompt()
    }
    let cont = match (prompt, prev_prompt) {
      (None, None) => true
      (PromptContinuation, Prompt) | (PromptContinuation, PromptContinuation) =>
        true
      _ => false
    }
    if !cont {
      break
    }
    start = prev
  }
  // Walk forward to find end of zone.
  let mut end = row
  while end.to_int() + 1 < total.to_int() {
    let next = (end.to_int() + 1).to_uint16()
    let next_prompt = match self.screen.scrollback.row(self.screen.grid, next) {
      None => break
      Some(r) => r.semantic_prompt()
    }
    let cont = match (prompt, next_prompt) {
      (None, None) => true
      (Prompt, PromptContinuation) | (PromptContinuation, PromptContinuation) =>
        true
      _ => false
    }
    if !cont {
      break
    }
    end = next
  }
  Some((start, end))
}

///|
fn StreamTerminalBridgeState::point_from_point(
  self : StreamTerminalBridgeState,
  point : @screen.Point,
  tag : @screen.Tag,
) -> @screen.Coordinate? {
  self.screen.scrollback.point_from_point(self.screen.grid, point, tag)
}

///|
fn StreamTerminalBridgeState::pin(
  self : StreamTerminalBridgeState,
  point : @screen.Point,
) -> @screen.Pin? {
  match self.screen.scrollback.pin(self.screen.grid, point) {
    Some(pin) => Some({ screen: self.active_screen, pin, })
    None => None
  }
}

///|
fn StreamTerminalBridgeState::untrack_pin(
  self : StreamTerminalBridgeState,
  pin : @screen.Pin,
) -> Unit {
  match pin.screen {
    Primary =>
      if self.active_screen == Primary {
        self.screen.scrollback.untrack_pin_ref(pin)
      } else {
        self.primary_storage.scrollback.untrack_pin_ref(pin)
      }
    Alternate =>
      if self.active_screen == Alternate {
        self.screen.scrollback.untrack_pin_ref(pin)
      } else {
        self.alternate_storage.scrollback.untrack_pin_ref(pin)
      }
  }
}

///|
fn StreamTerminalBridgeState::point_from_pin(
  self : StreamTerminalBridgeState,
  pin : @screen.Pin,
  tag : @screen.Tag,
) -> @screen.Coordinate? {
  if pin.screen != self.active_screen {
    return None
  }
  self.screen.scrollback.point_from_pin_ref(self.screen.grid, pin, tag)
}

///|
fn StreamTerminalBridgeState::cell_at_point(
  self : StreamTerminalBridgeState,
  point : @screen.Point,
) -> @screen.PageCellState? {
  self.screen.scrollback.cell_at_point(self.screen.grid, point)
}

///|
fn StreamTerminalBridgeState::rows(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.grid.rows
}

///|
fn StreamTerminalBridgeState::columns(
  self : StreamTerminalBridgeState,
) -> @screen.CellCountInt {
  self.screen.grid.cols
}

///|
fn StreamTerminalBridgeState::active_screen(
  self : StreamTerminalBridgeState,
) -> @screen.TerminalScreen {
  self.active_screen
}

///|
fn StreamTerminalBridgeState::total_rows(
  self : StreamTerminalBridgeState,
) -> UInt32 {
  self.screen.scrollback.total_rows(self.screen.grid.rows)
}

///|
fn StreamTerminalBridgeState::scrollback_rows(
  self : StreamTerminalBridgeState,
) -> UInt32 {
  self.screen.scrollback.scrollback_rows()
}

///|
fn StreamTerminalBridgeState::scrollbar(
  self : StreamTerminalBridgeState,
) -> @screen.TerminalScrollbar {
  self.screen.scrollback.scrollbar(self.screen.grid.rows)
}

///|
fn StreamTerminalBridgeState::width_px(
  self : StreamTerminalBridgeState,
) -> UInt32 {
  self.width_px
}

///|
fn StreamTerminalBridgeState::height_px(
  self : StreamTerminalBridgeState,
) -> UInt32 {
  self.height_px
}

///|
fn StreamTerminalBridgeState::foreground_color(
  self : StreamTerminalBridgeState,
) -> @color.RGB? {
  self.colors.foreground()
}

///|
fn StreamTerminalBridgeState::background_color(
  self : StreamTerminalBridgeState,
) -> @color.RGB? {
  self.colors.background()
}

///|
fn StreamTerminalBridgeState::cursor_color(
  self : StreamTerminalBridgeState,
) -> @color.RGB? {
  self.colors.cursor()
}

///|
fn StreamTerminalBridgeState::default_foreground_color(
  self : StreamTerminalBridgeState,
) -> @color.RGB? {
  self.colors.default_foreground()
}

///|
fn StreamTerminalBridgeState::default_background_color(
  self : StreamTerminalBridgeState,
) -> @color.RGB? {
  self.colors.default_background()
}

///|
fn StreamTerminalBridgeState::default_cursor_color(
  self : StreamTerminalBridgeState,
) -> @color.RGB? {
  self.colors.default_cursor()
}

///|
fn StreamTerminalBridgeState::palette(
  self : StreamTerminalBridgeState,
) -> Array[@color.RGB] {
  self.colors.palette_snapshot()
}

///|
fn StreamTerminalBridgeState::default_palette(
  self : StreamTerminalBridgeState,
) -> Array[@color.RGB] {
  self.colors.default_palette_snapshot()
}

///|
fn StreamTerminalBridgeState::reset(self : StreamTerminalBridgeState) -> Unit {
  self.full_reset()
}

///|
fn StreamTerminalBridgeState::mode_get(
  self : StreamTerminalBridgeState,
  mode : @vt.Mode,
) -> Bool {
  self.mode_enabled(mode)
}

///|
fn StreamTerminalBridgeState::mode_set(
  self : StreamTerminalBridgeState,
  mode : @vt.Mode,
  enabled : Bool,
) -> Unit {
  self.set_mode(mode, enabled)
}

///|
fn StreamTerminalBridgeState::set_write_pty(
  self : StreamTerminalBridgeState,
  callback : (Bytes) -> Unit,
) -> Unit {
  self.effects.set_write_pty(callback)
}

///|
fn StreamTerminalBridgeState::clear_write_pty(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_write_pty()
}

///|
fn StreamTerminalBridgeState::set_bell(
  self : StreamTerminalBridgeState,
  callback : () -> Unit,
) -> Unit {
  self.effects.set_bell(callback)
}

///|
fn StreamTerminalBridgeState::clear_bell(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_bell()
}

///|
fn StreamTerminalBridgeState::set_color_scheme(
  self : StreamTerminalBridgeState,
  callback : () -> @vt.ColorScheme?,
) -> Unit {
  self.effects.set_color_scheme(callback)
}

///|
fn StreamTerminalBridgeState::clear_color_scheme(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_color_scheme()
}

///|
fn StreamTerminalBridgeState::set_device_attributes(
  self : StreamTerminalBridgeState,
  callback : () -> @vt.DeviceAttributes?,
) -> Unit {
  self.effects.set_device_attributes(callback)
}

///|
fn StreamTerminalBridgeState::clear_device_attributes(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_device_attributes()
}

///|
fn StreamTerminalBridgeState::set_enquiry(
  self : StreamTerminalBridgeState,
  callback : () -> Bytes,
) -> Unit {
  self.effects.set_enquiry(callback)
}

///|
fn StreamTerminalBridgeState::clear_enquiry(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_enquiry()
}

///|
fn StreamTerminalBridgeState::set_size(
  self : StreamTerminalBridgeState,
  callback : () -> @vt.Size?,
) -> Unit {
  self.effects.set_size(callback)
}

///|
fn StreamTerminalBridgeState::clear_size(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_size()
}

///|
fn StreamTerminalBridgeState::set_title_changed(
  self : StreamTerminalBridgeState,
  callback : () -> Unit,
) -> Unit {
  self.effects.set_title_changed(callback)
}

///|
fn StreamTerminalBridgeState::clear_title_changed(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_title_changed()
}

///|
fn StreamTerminalBridgeState::set_xtversion(
  self : StreamTerminalBridgeState,
  callback : () -> String,
) -> Unit {
  self.effects.set_xtversion(callback)
}

///|
fn StreamTerminalBridgeState::clear_xtversion(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_xtversion()
}

///|
fn StreamTerminalBridgeState::set_decode_png(
  self : StreamTerminalBridgeState,
  callback : (Bytes) -> DecodedImage?,
) -> Unit {
  self.effects.set_decode_png(callback)
}

///|
fn StreamTerminalBridgeState::clear_decode_png(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.effects.clear_decode_png()
}

///|
fn StreamTerminalBridgeState::resize(
  self : StreamTerminalBridgeState,
  columns : @screen.CellCountInt,
  rows : @screen.CellCountInt,
  cell_width_px : UInt32,
  cell_height_px : UInt32,
) -> Bool {
  if columns == 0 || rows == 0 {
    return false
  }

  ignore(self.primary_storage.resize(rows, columns))
  ignore(self.alternate_storage.resize(rows, columns))
  self.tabstops = @screen.TerminalTabstopsState::new(columns)
  self.width_px = saturated_dimension(columns, cell_width_px)
  self.height_px = saturated_dimension(rows, cell_height_px)
  self.modes = self.modes.set(SynchronizedOutput, false)
  if self.modes.get(InBandSizeReports) {
    self.write_pty(
      @vt.encode(
        Mode2048,
        @vt.Size::new(rows, columns, cell_width_px, cell_height_px),
      ),
    )
  }
  true
}

///|
fn StreamTerminalBridgeState::scroll_viewport_top(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.screen.scrollback.scroll_top()
}

///|
fn StreamTerminalBridgeState::scroll_viewport_bottom(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.screen.scrollback.scroll_bottom()
}

///|
fn StreamTerminalBridgeState::scroll_viewport_delta(
  self : StreamTerminalBridgeState,
  delta : Int32,
) -> Unit {
  self.screen.scrollback.scroll_delta(delta)
}

///|
fn StreamTerminalBridgeState::set_attribute(
  self : StreamTerminalBridgeState,
  attribute : @vt.SgrAttribute,
) -> Unit {
  self.current_style = self.current_style.apply_attribute(attribute)
}

///|
fn StreamTerminalBridgeState::save_cursor(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.screen.saved_cursor.save(
    self.screen.cursor,
    self.current_style,
    self.protected_state.cursor_protected(),
    self.modes.get(Origin),
    self.charset,
  )
}

///|
fn StreamTerminalBridgeState::restore_cursor(
  self : StreamTerminalBridgeState,
) -> Unit {
  let saved = self.screen.saved_cursor.restore()
  self.current_style = saved.style()
  self.charset = saved.charset()
  self.modes = self.modes.set(Origin, saved.origin())
  self.screen.cursor.set_pending_wrap(saved.pending_wrap())
  self.protected_state.set_cursor_protected(saved.cursor_protected())
  self.screen.cursor.set_cursor_pos(saved.y() + 1, saved.x() + 1, false)
  self.screen.cursor.set_pending_wrap(saved.pending_wrap())
}

///|
fn StreamTerminalBridgeState::full_reset(
  self : StreamTerminalBridgeState,
) -> Unit {
  let rows = self.screen.grid.rows
  let cols = self.screen.grid.cols
  self.primary_storage = TerminalScreenStorage::new(
    rows,
    cols,
    DefaultMaxScrollback,
  )
  self.alternate_storage = TerminalScreenStorage::new(rows, cols, 0)
  self.active_screen = Primary
  self.load_active_screen(Primary)
  self.protected_state.reset()
  self.display_state.full_reset()
  self.modes = @vt.ModeState::new()
  self.input_flags.full_reset()
  self.kitty_keyboard.reset()
  self.tabstops = @screen.TerminalTabstopsState::new(cols)
  self.hyperlink.full_reset()
  self.screen.semantic.full_reset()
  self.metadata.full_reset()
  self.charset.reset()
  self.current_style = @screen.CellStyle::new()
  self.previous_char = None
  self.mouse_event = None
  self.mouse_format = X10
  self.palette_dirty = false
  self.scrollback_cleared = true
}
