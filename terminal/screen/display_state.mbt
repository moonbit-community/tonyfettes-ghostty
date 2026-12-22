///|
#derive(Eq, Debug)
struct TerminalDisplayState {
  mut status_display : @vt.StatusDisplay
  mut mouse_shape : @vt.MouseShape
}

///|
pub fn TerminalDisplayState::new() -> TerminalDisplayState {
  { status_display: Main, mouse_shape: Text, }
}

///|
pub fn TerminalDisplayState::status_display(
  self : TerminalDisplayState,
) -> @vt.StatusDisplay {
  self.status_display
}

///|
pub fn TerminalDisplayState::mouse_shape(
  self : TerminalDisplayState,
) -> @vt.MouseShape {
  self.mouse_shape
}

///|
pub fn TerminalDisplayState::set_status_display(
  self : TerminalDisplayState,
  status_display : @vt.StatusDisplay,
) -> Unit {
  self.status_display = status_display
}

///|
pub fn TerminalDisplayState::set_mouse_shape(
  self : TerminalDisplayState,
  mouse_shape : @vt.MouseShape,
) -> Unit {
  self.mouse_shape = mouse_shape
}

///|
pub fn TerminalDisplayState::full_reset(self : TerminalDisplayState) -> Unit {
  self.status_display = Main
}
