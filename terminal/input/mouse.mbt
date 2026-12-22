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
pub fn mouse_event_sends_motion(event : MouseEvent) -> Bool {
  event == Button || event == Any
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
