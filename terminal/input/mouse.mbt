///|
#derive(Eq, Debug)
pub(all) enum MouseEvent {
  None
  X10
  Normal
  Button
  Any
}

///|
pub fn MouseEvent::sends_motion(self : MouseEvent) -> Bool {
  self == Button || self == Any
}

///|
#derive(Eq, Debug)
pub(all) enum MouseFormat {
  X10
  Utf8
  Sgr
  Urxvt
  SgrPixels
}
