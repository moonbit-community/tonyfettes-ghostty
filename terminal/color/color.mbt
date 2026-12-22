///|
#derive(Eq, Debug)
pub suberror ColorParseError {
  InvalidFormat
}

///|
/// A 24-bit RGB color packed into a single `UInt`: bits 16-23 = r, 8-15 = g,
/// 0-7 = b. Abstract (constructor-only): build with `RGB::new`, read via
/// `r`/`g`/`b`. The newtype is a transparent scalar, so it stays unboxed and
/// flat inside `Array[RGB]`, and can be carried as a `#valtype` enum payload.
#derive(Eq, Debug)
struct RGB(UInt32)

///|
pub fn RGB::new(r : Byte, g : Byte, b : Byte) -> RGB {
  RGB((r.to_uint() << 16) | (g.to_uint() << 8) | b.to_uint())
}

///|
pub fn RGB::r(self : RGB) -> Byte {
  ((self.0 >> 16) & 0xFFU).to_byte()
}

///|
pub fn RGB::g(self : RGB) -> Byte {
  ((self.0 >> 8) & 0xFFU).to_byte()
}

///|
pub fn RGB::b(self : RGB) -> Byte {
  (self.0 & 0xFFU).to_byte()
}

///|
#derive(Eq, Debug)
pub(all) enum Name {
  Black
  Red
  Green
  Yellow
  Blue
  Magenta
  Cyan
  White
  BrightBlack
  BrightRed
  BrightGreen
  BrightYellow
  BrightBlue
  BrightMagenta
  BrightCyan
  BrightWhite
}

///|
pub fn Name::code(self : Name) -> Byte {
  match self {
    Black => 0
    Red => 1
    Green => 2
    Yellow => 3
    Blue => 4
    Magenta => 5
    Cyan => 6
    White => 7
    BrightBlack => 8
    BrightRed => 9
    BrightGreen => 10
    BrightYellow => 11
    BrightBlue => 12
    BrightMagenta => 13
    BrightCyan => 14
    BrightWhite => 15
  }
}

///|
pub fn Name::default_rgb(self : Name) -> RGB {
  match self {
    Black => RGB::new(0x1D, 0x1F, 0x21)
    Red => RGB::new(0xCC, 0x66, 0x66)
    Green => RGB::new(0xB5, 0xBD, 0x68)
    Yellow => RGB::new(0xF0, 0xC6, 0x74)
    Blue => RGB::new(0x81, 0xA2, 0xBE)
    Magenta => RGB::new(0xB2, 0x94, 0xBB)
    Cyan => RGB::new(0x8A, 0xBE, 0xB7)
    White => RGB::new(0xC5, 0xC8, 0xC6)
    BrightBlack => RGB::new(0x66, 0x66, 0x66)
    BrightRed => RGB::new(0xD5, 0x4E, 0x53)
    BrightGreen => RGB::new(0xB9, 0xCA, 0x4A)
    BrightYellow => RGB::new(0xE7, 0xC5, 0x47)
    BrightBlue => RGB::new(0x7A, 0xA6, 0xDA)
    BrightMagenta => RGB::new(0xC3, 0x97, 0xD8)
    BrightCyan => RGB::new(0x70, 0xC0, 0xB1)
    BrightWhite => RGB::new(0xEA, 0xEA, 0xEA)
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Special {
  Bold
  Underline
  Blink
  Reverse
  Italic
}

///|
const PaletteLength : UInt16 = 256

///|
pub fn Special::osc4(self : Special) -> UInt16 {
  match self {
    Bold => PaletteLength + 0
    Underline => PaletteLength + 1
    Blink => PaletteLength + 2
    Reverse => PaletteLength + 3
    Italic => PaletteLength + 4
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Dynamic {
  Foreground
  Background
  Cursor
  PointerForeground
  PointerBackground
  TektronixForeground
  TektronixBackground
  HighlightBackground
  TektronixCursor
  HighlightForeground
}

///|
pub fn Dynamic::code(self : Dynamic) -> UInt16 {
  match self {
    Foreground => 10
    Background => 11
    Cursor => 12
    PointerForeground => 13
    PointerBackground => 14
    TektronixForeground => 15
    TektronixBackground => 16
    HighlightBackground => 17
    TektronixCursor => 18
    HighlightForeground => 19
  }
}

///|
pub fn Dynamic::next(self : Dynamic) -> Dynamic? {
  match self {
    Foreground => Some(Background)
    Background => Some(Cursor)
    Cursor => Some(PointerForeground)
    PointerForeground => Some(PointerBackground)
    PointerBackground => Some(TektronixForeground)
    TektronixForeground => Some(TektronixBackground)
    TektronixBackground => Some(HighlightBackground)
    HighlightBackground => Some(TektronixCursor)
    TektronixCursor => Some(HighlightForeground)
    HighlightForeground => None
  }
}

///|
const PaletteLengthInt : Int32 = 256

///|
fn default_palette_value() -> Array[RGB] {
  [
    RGB::new(29, 31, 33),
    RGB::new(204, 102, 102),
    RGB::new(181, 189, 104),
    RGB::new(240, 198, 116),
    RGB::new(129, 162, 190),
    RGB::new(178, 148, 187),
    RGB::new(138, 190, 183),
    RGB::new(197, 200, 198),
    RGB::new(102, 102, 102),
    RGB::new(213, 78, 83),
    RGB::new(185, 202, 74),
    RGB::new(231, 197, 71),
    RGB::new(122, 166, 218),
    RGB::new(195, 151, 216),
    RGB::new(112, 192, 177),
    RGB::new(234, 234, 234),
    RGB::new(0, 0, 0),
    RGB::new(0, 0, 95),
    RGB::new(0, 0, 135),
    RGB::new(0, 0, 175),
    RGB::new(0, 0, 215),
    RGB::new(0, 0, 255),
    RGB::new(0, 95, 0),
    RGB::new(0, 95, 95),
    RGB::new(0, 95, 135),
    RGB::new(0, 95, 175),
    RGB::new(0, 95, 215),
    RGB::new(0, 95, 255),
    RGB::new(0, 135, 0),
    RGB::new(0, 135, 95),
    RGB::new(0, 135, 135),
    RGB::new(0, 135, 175),
    RGB::new(0, 135, 215),
    RGB::new(0, 135, 255),
    RGB::new(0, 175, 0),
    RGB::new(0, 175, 95),
    RGB::new(0, 175, 135),
    RGB::new(0, 175, 175),
    RGB::new(0, 175, 215),
    RGB::new(0, 175, 255),
    RGB::new(0, 215, 0),
    RGB::new(0, 215, 95),
    RGB::new(0, 215, 135),
    RGB::new(0, 215, 175),
    RGB::new(0, 215, 215),
    RGB::new(0, 215, 255),
    RGB::new(0, 255, 0),
    RGB::new(0, 255, 95),
    RGB::new(0, 255, 135),
    RGB::new(0, 255, 175),
    RGB::new(0, 255, 215),
    RGB::new(0, 255, 255),
    RGB::new(95, 0, 0),
    RGB::new(95, 0, 95),
    RGB::new(95, 0, 135),
    RGB::new(95, 0, 175),
    RGB::new(95, 0, 215),
    RGB::new(95, 0, 255),
    RGB::new(95, 95, 0),
    RGB::new(95, 95, 95),
    RGB::new(95, 95, 135),
    RGB::new(95, 95, 175),
    RGB::new(95, 95, 215),
    RGB::new(95, 95, 255),
    RGB::new(95, 135, 0),
    RGB::new(95, 135, 95),
    RGB::new(95, 135, 135),
    RGB::new(95, 135, 175),
    RGB::new(95, 135, 215),
    RGB::new(95, 135, 255),
    RGB::new(95, 175, 0),
    RGB::new(95, 175, 95),
    RGB::new(95, 175, 135),
    RGB::new(95, 175, 175),
    RGB::new(95, 175, 215),
    RGB::new(95, 175, 255),
    RGB::new(95, 215, 0),
    RGB::new(95, 215, 95),
    RGB::new(95, 215, 135),
    RGB::new(95, 215, 175),
    RGB::new(95, 215, 215),
    RGB::new(95, 215, 255),
    RGB::new(95, 255, 0),
    RGB::new(95, 255, 95),
    RGB::new(95, 255, 135),
    RGB::new(95, 255, 175),
    RGB::new(95, 255, 215),
    RGB::new(95, 255, 255),
    RGB::new(135, 0, 0),
    RGB::new(135, 0, 95),
    RGB::new(135, 0, 135),
    RGB::new(135, 0, 175),
    RGB::new(135, 0, 215),
    RGB::new(135, 0, 255),
    RGB::new(135, 95, 0),
    RGB::new(135, 95, 95),
    RGB::new(135, 95, 135),
    RGB::new(135, 95, 175),
    RGB::new(135, 95, 215),
    RGB::new(135, 95, 255),
    RGB::new(135, 135, 0),
    RGB::new(135, 135, 95),
    RGB::new(135, 135, 135),
    RGB::new(135, 135, 175),
    RGB::new(135, 135, 215),
    RGB::new(135, 135, 255),
    RGB::new(135, 175, 0),
    RGB::new(135, 175, 95),
    RGB::new(135, 175, 135),
    RGB::new(135, 175, 175),
    RGB::new(135, 175, 215),
    RGB::new(135, 175, 255),
    RGB::new(135, 215, 0),
    RGB::new(135, 215, 95),
    RGB::new(135, 215, 135),
    RGB::new(135, 215, 175),
    RGB::new(135, 215, 215),
    RGB::new(135, 215, 255),
    RGB::new(135, 255, 0),
    RGB::new(135, 255, 95),
    RGB::new(135, 255, 135),
    RGB::new(135, 255, 175),
    RGB::new(135, 255, 215),
    RGB::new(135, 255, 255),
    RGB::new(175, 0, 0),
    RGB::new(175, 0, 95),
    RGB::new(175, 0, 135),
    RGB::new(175, 0, 175),
    RGB::new(175, 0, 215),
    RGB::new(175, 0, 255),
    RGB::new(175, 95, 0),
    RGB::new(175, 95, 95),
    RGB::new(175, 95, 135),
    RGB::new(175, 95, 175),
    RGB::new(175, 95, 215),
    RGB::new(175, 95, 255),
    RGB::new(175, 135, 0),
    RGB::new(175, 135, 95),
    RGB::new(175, 135, 135),
    RGB::new(175, 135, 175),
    RGB::new(175, 135, 215),
    RGB::new(175, 135, 255),
    RGB::new(175, 175, 0),
    RGB::new(175, 175, 95),
    RGB::new(175, 175, 135),
    RGB::new(175, 175, 175),
    RGB::new(175, 175, 215),
    RGB::new(175, 175, 255),
    RGB::new(175, 215, 0),
    RGB::new(175, 215, 95),
    RGB::new(175, 215, 135),
    RGB::new(175, 215, 175),
    RGB::new(175, 215, 215),
    RGB::new(175, 215, 255),
    RGB::new(175, 255, 0),
    RGB::new(175, 255, 95),
    RGB::new(175, 255, 135),
    RGB::new(175, 255, 175),
    RGB::new(175, 255, 215),
    RGB::new(175, 255, 255),
    RGB::new(215, 0, 0),
    RGB::new(215, 0, 95),
    RGB::new(215, 0, 135),
    RGB::new(215, 0, 175),
    RGB::new(215, 0, 215),
    RGB::new(215, 0, 255),
    RGB::new(215, 95, 0),
    RGB::new(215, 95, 95),
    RGB::new(215, 95, 135),
    RGB::new(215, 95, 175),
    RGB::new(215, 95, 215),
    RGB::new(215, 95, 255),
    RGB::new(215, 135, 0),
    RGB::new(215, 135, 95),
    RGB::new(215, 135, 135),
    RGB::new(215, 135, 175),
    RGB::new(215, 135, 215),
    RGB::new(215, 135, 255),
    RGB::new(215, 175, 0),
    RGB::new(215, 175, 95),
    RGB::new(215, 175, 135),
    RGB::new(215, 175, 175),
    RGB::new(215, 175, 215),
    RGB::new(215, 175, 255),
    RGB::new(215, 215, 0),
    RGB::new(215, 215, 95),
    RGB::new(215, 215, 135),
    RGB::new(215, 215, 175),
    RGB::new(215, 215, 215),
    RGB::new(215, 215, 255),
    RGB::new(215, 255, 0),
    RGB::new(215, 255, 95),
    RGB::new(215, 255, 135),
    RGB::new(215, 255, 175),
    RGB::new(215, 255, 215),
    RGB::new(215, 255, 255),
    RGB::new(255, 0, 0),
    RGB::new(255, 0, 95),
    RGB::new(255, 0, 135),
    RGB::new(255, 0, 175),
    RGB::new(255, 0, 215),
    RGB::new(255, 0, 255),
    RGB::new(255, 95, 0),
    RGB::new(255, 95, 95),
    RGB::new(255, 95, 135),
    RGB::new(255, 95, 175),
    RGB::new(255, 95, 215),
    RGB::new(255, 95, 255),
    RGB::new(255, 135, 0),
    RGB::new(255, 135, 95),
    RGB::new(255, 135, 135),
    RGB::new(255, 135, 175),
    RGB::new(255, 135, 215),
    RGB::new(255, 135, 255),
    RGB::new(255, 175, 0),
    RGB::new(255, 175, 95),
    RGB::new(255, 175, 135),
    RGB::new(255, 175, 175),
    RGB::new(255, 175, 215),
    RGB::new(255, 175, 255),
    RGB::new(255, 215, 0),
    RGB::new(255, 215, 95),
    RGB::new(255, 215, 135),
    RGB::new(255, 215, 175),
    RGB::new(255, 215, 215),
    RGB::new(255, 215, 255),
    RGB::new(255, 255, 0),
    RGB::new(255, 255, 95),
    RGB::new(255, 255, 135),
    RGB::new(255, 255, 175),
    RGB::new(255, 255, 215),
    RGB::new(255, 255, 255),
    RGB::new(8, 8, 8),
    RGB::new(18, 18, 18),
    RGB::new(28, 28, 28),
    RGB::new(38, 38, 38),
    RGB::new(48, 48, 48),
    RGB::new(58, 58, 58),
    RGB::new(68, 68, 68),
    RGB::new(78, 78, 78),
    RGB::new(88, 88, 88),
    RGB::new(98, 98, 98),
    RGB::new(108, 108, 108),
    RGB::new(118, 118, 118),
    RGB::new(128, 128, 128),
    RGB::new(138, 138, 138),
    RGB::new(148, 148, 148),
    RGB::new(158, 158, 158),
    RGB::new(168, 168, 168),
    RGB::new(178, 178, 178),
    RGB::new(188, 188, 188),
    RGB::new(198, 198, 198),
    RGB::new(208, 208, 208),
    RGB::new(218, 218, 218),
    RGB::new(228, 228, 228),
    RGB::new(238, 238, 238),
  ]
}

///|
pub fn default_palette() -> Array[RGB] {
  default_palette_value()
}

///|
#derive(Eq, Debug)
struct DynamicRGB {
  mut override_ : RGB?
  mut default_ : RGB?
}

///|
pub fn DynamicRGB::unset() -> DynamicRGB {
  { override_: None, default_: None, }
}

///|
pub fn DynamicRGB::init(default_color : RGB) -> DynamicRGB {
  { override_: None, default_: Some(default_color), }
}

///|
pub fn DynamicRGB::get(self : DynamicRGB) -> RGB? {
  match self.override_ {
    Some(color) => Some(color)
    None => self.default_
  }
}

///|
fn DynamicRGB::default_color(self : DynamicRGB) -> RGB? {
  self.default_
}

///|
pub fn DynamicRGB::set(self : DynamicRGB, color : RGB) -> Unit {
  self.override_ = Some(color)
}

///|
pub fn DynamicRGB::reset(self : DynamicRGB) -> Unit {
  self.override_ = self.default_
}

///|
fn DynamicRGB::set_default(self : DynamicRGB, color : RGB?) -> Unit {
  self.default_ = color
}

///|
/// Abstract (no `pub`): the three arrays carry a 256-entry palette invariant
/// that `color`/`set`/`change_default` rely on when indexing. Callers go
/// through the constructor + accessor/mutator methods, so keep the storage
/// sealed rather than letting another package replace an array with the wrong
/// length.
#derive(Eq, Debug)
struct DynamicPalette {
  mut current : Array[RGB]
  mut original : Array[RGB]
  mut mask : Array[Bool]
}

///|
pub fn DynamicPalette::new() -> DynamicPalette {
  dynamic_palette_init(default_palette_value())
}

///|
pub fn DynamicPalette::color(self : DynamicPalette, idx : Byte) -> RGB {
  self.current[idx.to_int()]
}

///|
pub fn DynamicPalette::set(
  self : DynamicPalette,
  idx : Byte,
  color : RGB,
) -> Unit {
  let index = idx.to_int()
  self.current[index] = color
  self.mask[index] = true
}

///|
pub fn DynamicPalette::reset(self : DynamicPalette, idx : Byte) -> Unit {
  let index = idx.to_int()
  self.current[index] = self.original[index]
  self.mask[index] = false
}

///|
pub fn DynamicPalette::reset_all(self : DynamicPalette) -> Unit {
  self.current = self.original
  self.mask = empty_palette_mask()
}

///|
pub fn DynamicPalette::change_default(
  self : DynamicPalette,
  defaults : Array[RGB],
) -> Unit {
  let defaults_copy = clone_palette(defaults)
  self.original = defaults_copy
  if palette_mask_is_empty(self.mask) {
    self.current = clone_palette(defaults_copy)
    return
  }

  let current = clone_palette(defaults_copy)
  let mut i = 0
  while i < PaletteLengthInt {
    if self.mask[i] {
      current[i] = self.current[i]
    }
    i += 1
  }
  self.current = current
}

///|
/// Abstract (no `pub`): the terminal's dynamic color state, built via `new` and
/// driven through its accessor/mutator methods (`foreground`/`set_default_*`/
/// …). Its storage — including the invariant-bearing `DynamicPalette` — stays
/// sealed across the package boundary.
#derive(Eq, Debug)
struct TerminalColors {
  background : DynamicRGB
  foreground : DynamicRGB
  cursor : DynamicRGB
  palette : DynamicPalette
}

///|
pub fn TerminalColors::new() -> TerminalColors {
  {
    background: DynamicRGB::unset(),
    foreground: DynamicRGB::unset(),
    cursor: DynamicRGB::unset(),
    palette: DynamicPalette::new(),
  }
}

///|
pub fn TerminalColors::background(self : TerminalColors) -> RGB? {
  self.background.get()
}

///|
pub fn TerminalColors::foreground(self : TerminalColors) -> RGB? {
  self.foreground.get()
}

///|
pub fn TerminalColors::cursor(self : TerminalColors) -> RGB? {
  self.cursor.get()
}

///|
pub fn TerminalColors::default_background(self : TerminalColors) -> RGB? {
  self.background.default_color()
}

///|
pub fn TerminalColors::default_foreground(self : TerminalColors) -> RGB? {
  self.foreground.default_color()
}

///|
pub fn TerminalColors::default_cursor(self : TerminalColors) -> RGB? {
  self.cursor.default_color()
}

///|
pub fn TerminalColors::palette_color(self : TerminalColors, idx : Byte) -> RGB {
  self.palette.color(idx)
}

///|
pub fn TerminalColors::palette_snapshot(self : TerminalColors) -> Array[RGB] {
  clone_palette(self.palette.current)
}

///|
pub fn TerminalColors::default_palette_snapshot(
  self : TerminalColors,
) -> Array[RGB] {
  clone_palette(self.palette.original)
}

///|
pub fn TerminalColors::set_background(
  self : TerminalColors,
  color : RGB,
) -> Unit {
  self.background.set(color)
}

///|
pub fn TerminalColors::set_foreground(
  self : TerminalColors,
  color : RGB,
) -> Unit {
  self.foreground.set(color)
}

///|
pub fn TerminalColors::set_cursor(self : TerminalColors, color : RGB) -> Unit {
  self.cursor.set(color)
}

///|
pub fn TerminalColors::set_default_background(
  self : TerminalColors,
  color : RGB?,
) -> Unit {
  self.background.set_default(color)
}

///|
pub fn TerminalColors::set_default_foreground(
  self : TerminalColors,
  color : RGB?,
) -> Unit {
  self.foreground.set_default(color)
}

///|
pub fn TerminalColors::set_default_cursor(
  self : TerminalColors,
  color : RGB?,
) -> Unit {
  self.cursor.set_default(color)
}

///|
pub fn TerminalColors::reset_background(self : TerminalColors) -> Unit {
  self.background.reset()
}

///|
pub fn TerminalColors::reset_foreground(self : TerminalColors) -> Unit {
  self.foreground.reset()
}

///|
pub fn TerminalColors::reset_cursor(self : TerminalColors) -> Unit {
  self.cursor.reset()
}

///|
pub fn TerminalColors::set_palette_color(
  self : TerminalColors,
  idx : Byte,
  color : RGB,
) -> Unit {
  self.palette.set(idx, color)
}

///|
pub fn TerminalColors::reset_palette_color(
  self : TerminalColors,
  idx : Byte,
) -> Unit {
  self.palette.reset(idx)
}

///|
pub fn TerminalColors::reset_palette(self : TerminalColors) -> Unit {
  self.palette.reset_all()
}

///|
pub fn TerminalColors::change_default_palette(
  self : TerminalColors,
  defaults : Array[RGB],
) -> Unit {
  self.palette.change_default(defaults)
}

///|
pub fn TerminalColors::set_default_palette(
  self : TerminalColors,
  defaults : Array[RGB]?,
) -> Bool {
  match defaults {
    Some(value) => {
      if value.length() != PaletteLengthInt {
        return false
      }
      self.palette.change_default(value)
      true
    }
    None => {
      self.palette.change_default(default_palette_value())
      true
    }
  }
}

///|
pub fn TerminalColors::has_palette_changes(self : TerminalColors) -> Bool {
  self.palette.has_changes()
}

///|
fn dynamic_palette_init(defaults : Array[RGB]) -> DynamicPalette {
  {
    current: clone_palette(defaults),
    original: clone_palette(defaults),
    mask: empty_palette_mask(),
  }
}

///|
fn empty_palette_mask() -> Array[Bool] {
  let result : Array[Bool] = []
  for _ in 0..<PaletteLengthInt {
    result.push(false)
  }
  result
}

///|
fn DynamicPalette::has_changes(self : DynamicPalette) -> Bool {
  !palette_mask_is_empty(self.mask)
}

///|
fn palette_mask_is_empty(mask : Array[Bool]) -> Bool {
  let mut i = 0
  while i < mask.length() {
    if mask[i] {
      return false
    }
    i += 1
  }
  true
}

///|
fn clone_palette(source : Array[RGB]) -> Array[RGB] {
  let result : Array[RGB] = []
  for color in source {
    result.push(color)
  }
  result
}

///|
/// 256-entry lookup table mapping ASCII hex digits (`0-9`, `a-f`, `A-F`) to
/// `0..15` and every other byte to `0xFF`. Lets callers validate multiple hex
/// digits with a single bitwise OR (`(a | b | ...) >= 16`) and zero `Option`
/// boxing.
let hex_digit_table : ReadOnlyArray[Byte] = [
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 10, 11, 12, 13, 14, 15, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 10, 11, 12, 13, 14, 15, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
  0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
]

///|
#inline
fn hex_val(byte : Byte) -> Int32 {
  hex_digit_table[byte.to_int()].to_int()
}

///|
/// Exact floor scaling of a 16-bit color channel (`x / 257`) without division:
/// since `257 * hi = 256 * hi + hi`, `x / 257 == hi` when `lo >= hi`, else `hi - 1`.
#inline
fn scale_hex16(hi : Int32, lo : Int32) -> Byte {
  (if lo < hi { hi - 1 } else { hi }).to_byte()
}

///|
/// Parse a color spec (`#rgb`, `rgb:`/`rgbi:`, or an X11 name) from a byte view.
/// Takes a `BytesView` (matching upstream's `[]const u8`) so the OSC path parses
/// the capture in place without decoding it to a `String`.
pub fn RGB::parse(value : BytesView) -> RGB raise ColorParseError {
  if value.length() == 0 {
    raise InvalidFormat
  }

  match value {
    [b'#', ..] => parse_hash_rgb(value)
    // `rgb:R/G/B` and `rgbi:R/G/B` are the machine-emitted color formats; they
    // can never be X11 named colors, so route them straight to the spec parser
    // instead of first scanning the whole named-color table (the dominant cost
    // on color-heavy OSC streams).
    [b'r', b'g', b'b', b':', ..] => parse_rgb_hex_spec(value)
    [b'r', b'g', b'b', b'i', b':', ..] => parse_rgbi_spec(value)
    _ =>
      match x11_color_lookup(value) {
        Some(rgb) => rgb
        None => raise InvalidFormat
      }
  }
}

///|
fn parse_hash_rgb(value : BytesView) -> RGB raise ColorParseError {
  match value.length() {
    7 => {
      let r0 = hex_val(value[1])
      let r1 = hex_val(value[2])
      let g0 = hex_val(value[3])
      let g1 = hex_val(value[4])
      let b0 = hex_val(value[5])
      let b1 = hex_val(value[6])
      if (r0 | r1 | g0 | g1 | b0 | b1) >= 16 {
        raise InvalidFormat
      }
      RGB::new(
        ((r0 << 4) | r1).to_byte(),
        ((g0 << 4) | g1).to_byte(),
        ((b0 << 4) | b1).to_byte(),
      )
    }
    4 => {
      let r = hex_val(value[1])
      let g = hex_val(value[2])
      let b = hex_val(value[3])
      if (r | g | b) >= 16 {
        raise InvalidFormat
      }
      RGB::new(
        ((r << 4) | r).to_byte(),
        ((g << 4) | g).to_byte(),
        ((b << 4) | b).to_byte(),
      )
    }
    10 =>
      RGB::new(
        parse_hex_component(value, 1, 4),
        parse_hex_component(value, 4, 7),
        parse_hex_component(value, 7, 10),
      )
    13 =>
      RGB::new(
        parse_hex_component(value, 1, 5),
        parse_hex_component(value, 5, 9),
        parse_hex_component(value, 9, 13),
      )
    _ => raise InvalidFormat
  }
}

///|
/// Parse `rgb:R/G/B` where `value[0..4]` is already known to be `"rgb:"`.
fn parse_rgb_hex_spec(value : BytesView) -> RGB raise ColorParseError {
  let len = value.length()
  // Fast path for the canonical 16-bit-per-channel X11/OSC format
  // `rgb:RRRR/GGGG/BBBB` (18 bytes).
  if len == 18 && value[8] == b'/' && value[13] == b'/' {
    let r0 = hex_val(value[4])
    let r1 = hex_val(value[5])
    let r2 = hex_val(value[6])
    let r3 = hex_val(value[7])
    let g0 = hex_val(value[9])
    let g1 = hex_val(value[10])
    let g2 = hex_val(value[11])
    let g3 = hex_val(value[12])
    let b0 = hex_val(value[14])
    let b1 = hex_val(value[15])
    let b2 = hex_val(value[16])
    let b3 = hex_val(value[17])
    if (r0 | r1 | r2 | r3 | g0 | g1 | g2 | g3 | b0 | b1 | b2 | b3) >= 16 {
      raise InvalidFormat
    }
    return RGB::new(
      scale_hex16((r0 << 4) | r1, (r2 << 4) | r3),
      scale_hex16((g0 << 4) | g1, (g2 << 4) | g3),
      scale_hex16((b0 << 4) | b1, (b2 << 4) | b3),
    )
  }

  // General single-pass `rgb:R/G/B` with 1..4 hex digits per channel.
  if len < 9 {
    raise InvalidFormat
  }
  let mut i = 4
  let mut r_acc = 0
  let mut r_width = 0
  while i < len && value[i] != b'/' {
    let d = hex_val(value[i])
    if d >= 16 || r_width >= 4 {
      raise InvalidFormat
    }
    r_acc = (r_acc << 4) | d
    r_width += 1
    i += 1
  }
  if r_width == 0 || i >= len {
    raise InvalidFormat
  }
  i += 1

  let mut g_acc = 0
  let mut g_width = 0
  while i < len && value[i] != b'/' {
    let d = hex_val(value[i])
    if d >= 16 || g_width >= 4 {
      raise InvalidFormat
    }
    g_acc = (g_acc << 4) | d
    g_width += 1
    i += 1
  }
  if g_width == 0 || i >= len {
    raise InvalidFormat
  }
  i += 1

  let mut b_acc = 0
  let mut b_width = 0
  while i < len {
    let d = hex_val(value[i])
    if d >= 16 || b_width >= 4 {
      raise InvalidFormat
    }
    b_acc = (b_acc << 4) | d
    b_width += 1
    i += 1
  }
  if b_width == 0 {
    raise InvalidFormat
  }

  RGB::new(
    scale_hex_width(r_acc, r_width),
    scale_hex_width(g_acc, g_width),
    scale_hex_width(b_acc, b_width),
  )
}

///|
/// Parse `rgbi:R/G/B` where `value[0..5]` is already known to be `"rgbi:"`.
fn parse_rgbi_spec(value : BytesView) -> RGB raise ColorParseError {
  let len = value.length()
  if len < 10 {
    raise InvalidFormat
  }
  let index = 5
  let slash1 = find_char(value, index, b'/')
  let slash2 = if slash1 is Some(pos) {
    find_char(value, pos + 1, b'/')
  } else {
    None
  }
  guard slash1 is Some(first) && slash2 is Some(second) else {
    raise InvalidFormat
  }
  guard find_char(value, second + 1, b'/') == None else { raise InvalidFormat }
  RGB::new(
    parse_intensity_component(value, index, first),
    parse_intensity_component(value, first + 1, second),
    parse_intensity_component(value, second + 1, len),
  )
}

///|
#inline
fn scale_hex_width(value : Int32, width : Int32) -> Byte {
  if width == 1 {
    ((value << 4) | value).to_byte()
  } else if width == 2 {
    value.to_byte()
  } else if width == 3 {
    (value * 255 / 4095).to_byte()
  } else {
    scale_hex16(value >> 8, value & 0xFF)
  }
}

///|
fn parse_hex_component(
  value : BytesView,
  start : Int32,
  end_ : Int32,
) -> Byte raise ColorParseError {
  let width = end_ - start
  guard width >= 1 && width <= 4 else { raise InvalidFormat }

  let mut result = 0
  let mut i = start
  while i < end_ {
    let digit = hex_val(value[i])
    if digit >= 16 {
      raise InvalidFormat
    }
    result = (result << 4) | digit
    i += 1
  }

  scale_hex_width(result, width)
}

///|
fn parse_intensity_component(
  value : BytesView,
  start : Int32,
  end_ : Int32,
) -> Byte raise ColorParseError {
  guard start < end_ else { raise InvalidFormat }

  let mut i = start
  let mut saw_digit = false
  let mut saw_dot = false
  let mut integer = 0
  let mut fraction = 0
  let mut fraction_digits = 0

  while i < end_ {
    let char = value[i]
    if char >= b'0' && char <= b'9' {
      saw_digit = true
      let digit = char.to_int() - b'0'.to_int()
      if saw_dot {
        fraction = fraction * 10 + digit
        fraction_digits += 1
      } else {
        integer = integer * 10 + digit
      }
    } else if char == b'.' && !saw_dot {
      saw_dot = true
    } else {
      raise InvalidFormat
    }
    i += 1
  }

  guard saw_digit else { raise InvalidFormat }

  let mut denominator = 1
  for _ in 0..<fraction_digits {
    denominator = denominator * 10
  }
  let numerator = integer * denominator + fraction
  guard numerator <= denominator else { raise InvalidFormat }

  (numerator * 0xFF / denominator).to_byte()
}

///|
fn find_char(value : BytesView, start : Int32, target : Byte) -> Int32? {
  let mut i = start
  while i < value.length() {
    if value[i] == target {
      return Some(i)
    }
    i += 1
  }
  None
}
