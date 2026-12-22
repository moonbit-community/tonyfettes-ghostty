///|
#derive(Eq, Debug)
pub(all) enum Style {
  Mode2048
  Csi14t
  Csi16t
  Csi18t
}

///|
#derive(Eq, Debug)
struct Size {
  rows : @size.CellCountInt
  columns : @size.CellCountInt
  cell_width : UInt32
  cell_height : UInt32
}

///|
pub fn Size::new(
  rows : @size.CellCountInt,
  columns : @size.CellCountInt,
  cell_width : UInt32,
  cell_height : UInt32,
) -> Size {
  { rows, columns, cell_width, cell_height, }
}

///|
pub fn Size::rows(self : Size) -> @size.CellCountInt {
  self.rows
}

///|
pub fn Size::columns(self : Size) -> @size.CellCountInt {
  self.columns
}

///|
pub fn Size::cell_width(self : Size) -> UInt32 {
  self.cell_width
}

///|
pub fn Size::cell_height(self : Size) -> UInt32 {
  self.cell_height
}

///|
fn width_pixels(size : Size) -> UInt64 {
  size.columns.to_uint64() * size.cell_width.to_uint64()
}

///|
fn height_pixels(size : Size) -> UInt64 {
  size.rows.to_uint64() * size.cell_height.to_uint64()
}

///|
pub fn encode(style : Style, size : Size) -> Bytes {
  let buffer = Buffer()
  buffer.write_bytesview(b"\x1B[")
  match style {
    Mode2048 => {
      buffer.write_bytesview(b"48;")
      @ascii.write_uint_ascii(buffer, size.rows.to_uint64())
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, size.columns.to_uint64())
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, height_pixels(size))
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, width_pixels(size))
      buffer.write_byte(b't')
    }
    Csi14t => {
      buffer.write_bytesview(b"4;")
      @ascii.write_uint_ascii(buffer, height_pixels(size))
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, width_pixels(size))
      buffer.write_byte(b't')
    }
    Csi16t => {
      buffer.write_bytesview(b"6;")
      @ascii.write_uint_ascii(buffer, size.cell_height.to_uint64())
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, size.cell_width.to_uint64())
      buffer.write_byte(b't')
    }
    Csi18t => {
      buffer.write_bytesview(b"8;")
      @ascii.write_uint_ascii(buffer, size.rows.to_uint64())
      buffer.write_byte(b';')
      @ascii.write_uint_ascii(buffer, size.columns.to_uint64())
      buffer.write_byte(b't')
    }
  }
  buffer.contents()
}

///|
pub extend Style with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend Style with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend Style with @debug.Debug::{to_repr}

///|
pub extend Size with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend Size with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend Size with @debug.Debug::{to_repr}
