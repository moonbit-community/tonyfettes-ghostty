///|
/// A single loaded glyph positioned in a future atlas.
#derive(Eq, Debug)
pub(all) struct Glyph {
  width : UInt32
  height : UInt32
  offset_x : Int32
  offset_y : Int32
  atlas_x : UInt32
  atlas_y : UInt32
}
