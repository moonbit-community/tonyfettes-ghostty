///|
#derive(Eq, Debug)
struct TerminalScrollbar {
  total : UInt32
  offset : UInt32
  len : UInt32
}

///|
pub fn TerminalScrollbar::new(
  total : UInt32,
  offset : UInt32,
  len : UInt32,
) -> TerminalScrollbar {
  { total, offset, len, }
}

///|
pub fn TerminalScrollbar::total(self : TerminalScrollbar) -> UInt32 {
  self.total
}

///|
pub fn TerminalScrollbar::offset(self : TerminalScrollbar) -> UInt32 {
  self.offset
}

///|
pub fn TerminalScrollbar::len(self : TerminalScrollbar) -> UInt32 {
  self.len
}
