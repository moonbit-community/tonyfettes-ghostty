///|
#derive(Eq, Debug)
pub(all) enum Slots {
  G0
  G1
  G2
  G3
}

///|
#derive(Eq, Debug)
pub(all) enum ActiveSlot {
  Gl
  Gr
}

///|
#derive(Eq, Debug)
pub(all) enum Charset {
  Utf8
  Ascii
  British
  DecSpecial
}

///|
pub type CharsetTable = ReadOnlyArray[UInt16]

///|
pub fn Charset::table(self : Charset) -> CharsetTable? {
  match self {
    British => Some(british_table)
    DecSpecial => Some(dec_special_table)
    Ascii => Some(ascii_table)
    Utf8 => None
  }
}
