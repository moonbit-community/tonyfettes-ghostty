///|
#derive(Eq, Debug)
struct ScreenProtectedState {
  mut mode : @vt.ProtectedMode
  mut cursor_protected : Bool
}

///|
pub fn ScreenProtectedState::new() -> ScreenProtectedState {
  { mode: Off, cursor_protected: false, }
}

///|
pub fn ScreenProtectedState::mode(
  self : ScreenProtectedState,
) -> @vt.ProtectedMode {
  self.mode
}

///|
pub fn ScreenProtectedState::cursor_protected(
  self : ScreenProtectedState,
) -> Bool {
  self.cursor_protected
}

///|
pub fn ScreenProtectedState::set(
  self : ScreenProtectedState,
  mode : @vt.ProtectedMode,
) -> Unit {
  match mode {
    Off => self.cursor_protected = false
    Iso => {
      self.cursor_protected = true
      self.mode = Iso
    }
    Dec => {
      self.cursor_protected = true
      self.mode = Dec
    }
  }
}

///|
pub fn ScreenProtectedState::reset(self : ScreenProtectedState) -> Unit {
  self.mode = Off
  self.cursor_protected = false
}

///|
pub fn ScreenProtectedState::set_cursor_protected(
  self : ScreenProtectedState,
  value : Bool,
) -> Unit {
  self.cursor_protected = value
}
