///|
/// A single loaded glyph positioned in a future atlas.
#derive(Eq, Debug)
struct Glyph {
  width : UInt32
  height : UInt32
  offset_x : Int32
  offset_y : Int32
  atlas_x : UInt32
  atlas_y : UInt32
}

///|
pub fn Glyph::new(
  width~ : UInt32,
  height~ : UInt32,
  offset_x~ : Int32,
  offset_y~ : Int32,
  atlas_x~ : UInt32,
  atlas_y~ : UInt32,
) -> Glyph {
  { width, height, offset_x, offset_y, atlas_x, atlas_y, }
}

///|
pub fn Glyph::width(self : Glyph) -> UInt32 {
  self.width
}

///|
pub fn Glyph::height(self : Glyph) -> UInt32 {
  self.height
}

///|
pub fn Glyph::offset_x(self : Glyph) -> Int32 {
  self.offset_x
}

///|
pub fn Glyph::offset_y(self : Glyph) -> Int32 {
  self.offset_y
}

///|
pub fn Glyph::atlas_x(self : Glyph) -> UInt32 {
  self.atlas_x
}

///|
pub fn Glyph::atlas_y(self : Glyph) -> UInt32 {
  self.atlas_y
}
