///|
#derive(Eq, Debug)
struct ScreenProtectedState {
  mut mode : @ansi.ProtectedMode
  mut cursor_protected : Bool
}

///|
pub fn ScreenProtectedState::new() -> ScreenProtectedState {
  { mode: Off, cursor_protected: false, }
}

///|
pub fn ScreenProtectedState::mode(
  self : ScreenProtectedState,
) -> @ansi.ProtectedMode {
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
  mode : @ansi.ProtectedMode,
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

///|
pub extend ScreenProtectedState with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ScreenProtectedState with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ScreenProtectedState with @debug.Debug::{to_repr}
