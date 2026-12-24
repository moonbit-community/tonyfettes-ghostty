///|
const DefaultRows : @screen.CellCountInt = 24

///|
const DefaultColumns : @screen.CellCountInt = 80

///|
const DefaultMaxScrollback : Int32 = 10_000

///|
struct Terminal {
  host : TerminalHostConfig
  mut pending_effects : Array[Effect]?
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
  mut cell_width_px : UInt32
  mut cell_height_px : UInt32
  mut width_px : UInt32
  mut height_px : UInt32
  mut cached_csi14t : Bytes?
  mut cached_csi16t : Bytes?
  mut cached_csi18t : Bytes?
  mut scrollback_cleared : Bool
  mut graphics_epoch : UInt64
}

///|
pub fn Terminal::new(
  color_scheme? : @vt.ColorScheme,
  device_attributes? : @vt.DeviceAttributes,
  enquiry~ : Bytes = b"",
  xtversion~ : String = "",
  kitty_mediums~ : @kitty.MediumSupport = @kitty.MediumSupport::none(),
) -> Terminal {
  let host = TerminalHostConfig::new(
    color_scheme?,
    device_attributes?,
    enquiry~,
    xtversion~,
    kitty_mediums~,
  )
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
    host,
    pending_effects: None,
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
    cell_width_px: 0U,
    cell_height_px: 0U,
    width_px: 0U,
    height_px: 0U,
    cached_csi14t: None,
    cached_csi16t: None,
    cached_csi18t: None,
    scrollback_cleared: false,
    graphics_epoch: 0UL,
  }
}

///|
fn Terminal::screen_storage(
  self : Terminal,
  screen : @screen.TerminalScreen,
) -> TerminalScreenStorage {
  match screen {
    Primary => self.primary_storage
    Alternate => self.alternate_storage
  }
}

///|
pub fn Terminal::palette_dirty(self : Terminal) -> Bool {
  self.palette_dirty
}

///|
pub fn Terminal::clear_palette_dirty(self : Terminal) -> Unit {
  self.palette_dirty = false
}

///|
pub fn Terminal::take_scrollback_cleared(self : Terminal) -> Bool {
  let value = self.scrollback_cleared
  self.scrollback_cleared = false
  value
}

///|
fn Terminal::mode_enabled(self : Terminal, mode : @vt.Mode) -> Bool {
  self.modes.get(mode)
}

///|
pub fn Terminal::cursor_x(self : Terminal) -> @screen.CellCountInt {
  self.screen.cursor.x()
}

///|
pub fn Terminal::cursor_y(self : Terminal) -> @screen.CellCountInt {
  self.screen.cursor.y()
}

///|
pub fn Terminal::cursor_visual_style(
  self : Terminal,
) -> @screen.CursorVisualStyle {
  self.screen.cursor.visual_style()
}

///|
pub fn Terminal::cursor_visible(self : Terminal) -> Bool {
  self.modes.get(CursorVisible)
}

///|
pub fn Terminal::cursor_pending_wrap(self : Terminal) -> Bool {
  self.screen.cursor.pending_wrap()
}

///|
pub fn Terminal::cursor_top_margin(self : Terminal) -> @screen.CellCountInt {
  self.screen.cursor.top_margin()
}

///|
pub fn Terminal::cursor_bottom_margin(self : Terminal) -> @screen.CellCountInt {
  self.screen.cursor.bottom_margin()
}

///|
pub fn Terminal::cursor_left_margin(self : Terminal) -> @screen.CellCountInt {
  self.screen.cursor.left_margin()
}

///|
pub fn Terminal::cursor_right_margin(self : Terminal) -> @screen.CellCountInt {
  self.screen.cursor.right_margin()
}

///|
fn Terminal::modify_other_keys_2(self : Terminal) -> Bool {
  self.input_flags.modify_other_keys_2()
}

///|
pub fn Terminal::kitty_keyboard_flags(
  self : Terminal,
) -> @vt.KittyKeyboardFlags {
  self.kitty_keyboard.current()
}

///|
fn Terminal::mouse_event(self : Terminal) -> @input.MouseEvent {
  self.mouse_event
}

///|
fn Terminal::mouse_format(self : Terminal) -> @input.MouseFormat {
  self.mouse_format
}

///|
pub fn Terminal::mouse_tracking(self : Terminal) -> Bool {
  self.mouse_event != None
}

///|
pub fn Terminal::mouse_shift_capture(self : Terminal) -> Bool? {
  self.input_flags.mouse_shift_capture
}

///|
fn Terminal::current_style_snapshot(self : Terminal) -> @screen.CellStyle {
  self.current_style
}

///|
pub fn Terminal::title(self : Terminal) -> String? {
  self.metadata.title()
}

///|
pub fn Terminal::set_title(self : Terminal, title : String) -> Unit {
  self.metadata.set_title(title)
}

///|
pub fn Terminal::pwd(self : Terminal) -> String? {
  self.metadata.pwd()
}

///|
pub fn Terminal::set_pwd(self : Terminal, pwd : String) -> Unit {
  self.metadata.set_pwd(pwd)
}

///|
pub fn Terminal::set_default_foreground_color(
  self : Terminal,
  color : @color.RGB?,
) -> Unit {
  self.colors.set_default_foreground(color)
  self.palette_dirty = true
}

///|
pub fn Terminal::set_default_background_color(
  self : Terminal,
  color : @color.RGB?,
) -> Unit {
  self.colors.set_default_background(color)
  self.palette_dirty = true
}

///|
pub fn Terminal::set_default_cursor_color(
  self : Terminal,
  color : @color.RGB?,
) -> Unit {
  self.colors.set_default_cursor(color)
  self.palette_dirty = true
}

///|
pub fn Terminal::set_default_palette(
  self : Terminal,
  palette : ArrayView[@color.RGB],
) -> Unit raise @color.PaletteError {
  self.colors.set_default_palette(palette)
  self.palette_dirty = true
}

///|
pub fn Terminal::reset_default_palette(self : Terminal) -> Unit {
  self.colors.reset_default_palette()
  self.palette_dirty = true
}

///|
pub fn Terminal::screen_row_snapshot(
  self : Terminal,
  row : @screen.CellCountInt,
) -> @screen.PageRowState? {
  self.screen.scrollback.row(self.screen.grid, row)
}

///|
pub fn Terminal::screen_cell_snapshot(
  self : Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.PageCellState? {
  self.screen.scrollback.cell(self.screen.grid, row, col)
}

///|
pub fn Terminal::screen_cell_hyperlink_snapshot(
  self : Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.CellHyperlink? {
  self.screen.scrollback.cell_hyperlink(self.screen.grid, row, col)
}

///|
fn Terminal::screen_cell_hyperlink_id_snapshot(
  self : Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.HyperlinkId {
  self.screen.scrollback.cell_hyperlink_id(self.screen.grid, row, col)
}

///|
#derive(Eq, Debug)
struct RowRange {
  start : @screen.CellCountInt
  end : @screen.CellCountInt
}

///|
pub fn RowRange::new(
  start~ : @screen.CellCountInt,
  end~ : @screen.CellCountInt,
) -> RowRange {
  { start, end, }
}

///|
pub fn RowRange::start(self : RowRange) -> @screen.CellCountInt {
  self.start
}

///|
pub fn RowRange::end(self : RowRange) -> @screen.CellCountInt {
  self.end
}

///|
// Return the [start, end] viewport row range of the semantic zone containing
// `row`. A semantic zone is a maximal run of rows with compatible prompt state:
//   - None rows form an output zone
//   - A Prompt row followed by zero or more PromptContinuation rows form a
//     prompt zone
// Returns None when no OSC 133 sequences have been seen yet.
pub fn Terminal::semantic_prompt_row_range(
  self : Terminal,
  row : @screen.CellCountInt,
) -> RowRange? {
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
  Some({ start, end, })
}

///|
fn Terminal::point_from_point(
  self : Terminal,
  point : @screen.Point,
  tag : @screen.Tag,
) -> @screen.Coordinate? {
  self.screen.scrollback.point_from_point(self.screen.grid, point, tag)
}

///|
pub fn Terminal::pin(self : Terminal, point : @screen.Point) -> @screen.Pin? {
  match self.screen.scrollback.pin(self.screen.grid, point) {
    Some(pin) => Some(@screen.Pin::new(screen=self.active_screen, pin~))
    None => None
  }
}

///|
pub fn Terminal::untrack_pin(self : Terminal, pin : @screen.Pin) -> Unit {
  match pin.screen() {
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
pub fn Terminal::point_from_pin(
  self : Terminal,
  pin : @screen.Pin,
  tag : @screen.Tag,
) -> @screen.Coordinate? {
  if pin.screen() != self.active_screen {
    return None
  }
  self.screen.scrollback.point_from_pin_ref(self.screen.grid, pin, tag)
}

///|
fn Terminal::cell_at_point(
  self : Terminal,
  point : @screen.Point,
) -> @screen.PageCellState? {
  self.screen.scrollback.cell_at_point(self.screen.grid, point)
}

///|
pub fn Terminal::rows(self : Terminal) -> @screen.CellCountInt {
  self.screen.grid.rows()
}

///|
pub fn Terminal::columns(self : Terminal) -> @screen.CellCountInt {
  self.screen.grid.cols()
}

///|
pub fn Terminal::active_screen(self : Terminal) -> @screen.TerminalScreen {
  self.active_screen
}

///|
pub fn Terminal::total_rows(self : Terminal) -> UInt32 {
  self.screen.scrollback.total_rows(self.screen.grid.rows())
}

///|
pub fn Terminal::scrollback_rows(self : Terminal) -> UInt32 {
  self.screen.scrollback.scrollback_rows()
}

///|
pub fn Terminal::scrollbar(self : Terminal) -> @screen.TerminalScrollbar {
  self.screen.scrollback.scrollbar(self.screen.grid.rows())
}

///|
pub fn Terminal::width_px(self : Terminal) -> UInt32 {
  self.width_px
}

///|
pub fn Terminal::height_px(self : Terminal) -> UInt32 {
  self.height_px
}

///|
pub fn Terminal::foreground_color(self : Terminal) -> @color.RGB? {
  self.colors.foreground()
}

///|
pub fn Terminal::background_color(self : Terminal) -> @color.RGB? {
  self.colors.background()
}

///|
pub fn Terminal::cursor_color(self : Terminal) -> @color.RGB? {
  self.colors.cursor()
}

///|
pub fn Terminal::default_foreground_color(self : Terminal) -> @color.RGB? {
  self.colors.default_foreground()
}

///|
pub fn Terminal::default_background_color(self : Terminal) -> @color.RGB? {
  self.colors.default_background()
}

///|
pub fn Terminal::default_cursor_color(self : Terminal) -> @color.RGB? {
  self.colors.default_cursor()
}

///|
pub fn Terminal::palette(self : Terminal) -> Array[@color.RGB] {
  self.colors.palette_snapshot()
}

///|
pub fn Terminal::default_palette(self : Terminal) -> Array[@color.RGB] {
  self.colors.default_palette_snapshot()
}

///|
pub fn Terminal::reset(self : Terminal) -> Unit {
  self.full_reset()
  self.pending_effects = None
}

///|
pub fn Terminal::mode_get(self : Terminal, mode : @vt.Mode) -> Bool {
  self.mode_enabled(mode)
}

///|
pub fn Terminal::mode_set(
  self : Terminal,
  mode : @vt.Mode,
  enabled : Bool,
) -> Unit {
  self.set_mode(mode, enabled)
}

///|
fn Terminal::emit_effect(self : Terminal, effect : Effect) -> Unit {
  match self.pending_effects {
    Some(effects) => effects.push(effect)
    None => self.pending_effects = Some([effect])
  }
}

///|
pub fn Terminal::take_effects(self : Terminal) -> Array[Effect] {
  match self.pending_effects {
    Some(effects) => {
      self.pending_effects = None
      effects
    }
    None => []
  }
}

///|
pub fn Terminal::size(self : Terminal) -> @vt.Size {
  @vt.Size::new(
    rows=self.screen.grid.rows(),
    columns=self.screen.grid.cols(),
    cell_width=self.cell_width_px,
    cell_height=self.cell_height_px,
  )
}

///|
pub fn Terminal::set_color_scheme(
  self : Terminal,
  color_scheme : @vt.ColorScheme?,
) -> Unit {
  self.host.color_scheme = color_scheme
}

///|
pub fn Terminal::set_device_attributes(
  self : Terminal,
  device_attributes : @vt.DeviceAttributes?,
) -> Unit {
  self.host.device_attributes = device_attributes
}

///|
pub fn Terminal::set_enquiry(self : Terminal, enquiry : Bytes) -> Unit {
  self.host.enquiry = enquiry
}

///|
pub fn Terminal::set_xtversion(self : Terminal, xtversion : String) -> Unit {
  self.host.xtversion_response = build_xtversion_response(xtversion)
}

///|
pub fn Terminal::set_kitty_mediums(
  self : Terminal,
  mediums : @kitty.MediumSupport,
) -> Unit {
  self.host.kitty_mediums = mediums
}

///|
pub fn Terminal::resize(
  self : Terminal,
  columns~ : @screen.CellCountInt,
  rows~ : @screen.CellCountInt,
  cell_width_px~ : UInt32 = 0U,
  cell_height_px~ : UInt32 = 0U,
) -> Unit raise ResizeError {
  if columns == 0 || rows == 0 {
    raise InvalidDimensions(columns~, rows~)
  }

  let grid_changed = columns != self.screen.grid.cols() ||
    rows != self.screen.grid.rows()
  if grid_changed {
    ignore(self.primary_storage.resize(rows, columns))
    ignore(self.alternate_storage.resize(rows, columns))
    self.tabstops = @screen.TerminalTabstopsState::new(columns)
  }
  if grid_changed ||
    cell_width_px != self.cell_width_px ||
    cell_height_px != self.cell_height_px {
    self.cached_csi14t = None
    self.cached_csi16t = None
    self.cached_csi18t = None
  }
  self.cell_width_px = cell_width_px
  self.cell_height_px = cell_height_px
  self.width_px = saturated_dimension(columns, cell_width_px)
  self.height_px = saturated_dimension(rows, cell_height_px)
  self.modes = self.modes.set(SynchronizedOutput, false)
  if self.modes.get(InBandSizeReports) {
    self.write_pty(
      @vt.SizeReportFormat::Mode2048.encode(
        @vt.Size::new(
          rows~,
          columns~,
          cell_width=cell_width_px,
          cell_height=cell_height_px,
        ),
      ),
    )
  }
}

///|
pub fn Terminal::scroll_viewport_top(self : Terminal) -> Unit {
  self.screen.scrollback.scroll_top()
}

///|
pub fn Terminal::scroll_viewport_bottom(self : Terminal) -> Unit {
  self.screen.scrollback.scroll_bottom()
}

///|
pub fn Terminal::scroll_viewport_delta(self : Terminal, delta : Int32) -> Unit {
  self.screen.scrollback.scroll_delta(delta)
}

///|
fn Terminal::set_attribute(
  self : Terminal,
  attribute : @vt.SgrAttribute,
) -> Unit {
  self.current_style = self.current_style.apply_attribute(attribute)
}

///|
fn Terminal::save_cursor(self : Terminal) -> Unit {
  self.screen.saved_cursor.save(
    self.screen.cursor,
    self.current_style,
    self.protected_state.cursor_protected(),
    self.modes.get(Origin),
    self.charset,
  )
}

///|
fn Terminal::restore_cursor(self : Terminal) -> Unit {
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
fn Terminal::full_reset(self : Terminal) -> Unit {
  let rows = self.screen.grid.rows()
  let cols = self.screen.grid.cols()
  self.graphics_epoch += 1UL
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

///|
/// Sync a mouse encoder to this terminal's active reporting mode and format.
pub fn Terminal::sync_mouse_encoder(
  self : Terminal,
  encoder : @input.MouseEncoder,
) -> Unit {
  encoder.sync(event=self.mouse_event(), format=self.mouse_format())
}

///|
/// Sync a key encoder to this terminal's active key-encoding modes and flags.
pub fn Terminal::sync_key_encoder(
  self : Terminal,
  encoder : @input.KeyEncoder,
) -> Unit {
  encoder.sync(
    cursor_key_application=self.mode_get(CursorKeys),
    keypad_key_application=self.mode_get(KeypadKeys),
    ignore_keypad_with_numlock=self.mode_get(IgnoreKeypadWithNumlock),
    alt_esc_prefix=self.mode_get(AltEscPrefix),
    modify_other_keys_state_2=self.modify_other_keys_2(),
    kitty_flags=self.kitty_keyboard_flags(),
    backarrow_key_mode=self.mode_get(BackarrowKeyMode),
  )
}

///|
pub fn Terminal::selection(
  self : Terminal,
  start~ : @screen.Point,
  end~ : @screen.Point,
  rectangle~ : Bool = false,
) -> Selection? {
  match self.pin(start) {
    None => None
    Some(start_pin) =>
      match self.pin(end) {
        Some(end_pin) => Some(Selection::new(start_pin, end_pin, rectangle))
        None => {
          self.untrack_pin(start_pin)
          None
        }
      }
  }
}

///|
pub fn Terminal::untrack_selection(
  self : Terminal,
  selection : Selection,
) -> Unit {
  self.untrack_pin(selection.start())
  self.untrack_pin(selection.end())
}

///|
// Resolve the style of the snapshot cell at (row, col) through the active screen's
// table. Cells store only a `StyleId`, so callers that want the full `CellStyle`
// (color, attributes) go through here rather than the cell directly.
pub fn Terminal::screen_cell_style_snapshot(
  self : Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> @screen.CellStyle? {
  match self.screen_cell_snapshot(row, col) {
    Some(cell) => Some(self.active_style_table().get(cell.style_id()))
    None => None
  }
}

///|
// Resolve the combining codepoints of the snapshot cell at (row, col), empty if
// the cell is absent or not a grapheme cluster. Cells store only a `@screen.GraphemeId`.
pub fn Terminal::screen_cell_grapheme_codepoints_snapshot(
  self : Terminal,
  row : @screen.CellCountInt,
  col : @screen.CellCountInt,
) -> ReadOnlyArray[UInt32] {
  match self.screen_cell_snapshot(row, col) {
    Some(cell) => self.active_grapheme_table().get(cell.grapheme_id())
    None => []
  }
}

///|
// The active screen's style intern table. Snapshotted cells carry `StyleId`s
// minted from it, so renderers/formatters resolve their styles through it. The
// active grid shares its `PageList`'s table, which also covers scrollback rows.
fn Terminal::active_style_table(self : Terminal) -> @screen.StyleTable {
  self.screen.grid.style_table()
}

///|
// The active screen's grapheme intern table (see `active_style_table`).
fn Terminal::active_grapheme_table(self : Terminal) -> @screen.GraphemeTable {
  self.screen.grid.grapheme_table()
}

///|
// The active screen's hyperlink intern table (see `active_style_table`). Captured
// by `RenderState` so a render-snapshot-driven renderer can resolve a cell's OSC 8
// uri from the snapshot alone, the same way it resolves styles and graphemes.
fn Terminal::active_hyperlink_table(self : Terminal) -> @screen.HyperlinkTable {
  self.screen.grid.hyperlink_table()
}
