///|
#derive(Eq, Debug)
pub(all) enum MouseAction {
  Press
  Release
  Motion
}

///|
#derive(Eq, Debug)
pub(all) enum MouseButton {
  Unknown
  Left
  Right
  Middle
  Four
  Five
  Six
  Seven
  Eight
  Nine
  Ten
  Eleven
}

///|
#derive(Eq, Debug)
pub(all) struct MousePosition {
  x : Float
  y : Float
}

///|
/// Abstract (no `pub`): an immutable host mouse event consumed by
/// `MouseEncoder`. Construct via `MouseInputEvent::new(...)` and read through
/// the getters.
#derive(Eq, Debug)
struct MouseInputEvent {
  action : MouseAction
  button : MouseButton?
  mods : KeyMods
  position : MousePosition
}

///|
pub fn MousePosition::new(x : Float, y : Float) -> MousePosition {
  { x, y, }
}

///|
pub fn MousePosition::x(self : MousePosition) -> Float {
  self.x
}

///|
pub fn MousePosition::y(self : MousePosition) -> Float {
  self.y
}

///|
pub fn MouseInputEvent::new(
  action~ : MouseAction = Press,
  button? : MouseButton,
  mods~ : KeyMods = KeyMods::new(),
  position~ : MousePosition = MousePosition::new(0.0F, 0.0F),
) -> MouseInputEvent {
  { action, button, mods, position, }
}

///|
pub fn MouseInputEvent::action(self : MouseInputEvent) -> MouseAction {
  self.action
}

///|
pub fn MouseInputEvent::button(self : MouseInputEvent) -> MouseButton? {
  self.button
}

///|
pub fn MouseInputEvent::mods(self : MouseInputEvent) -> KeyMods {
  self.mods
}

///|
pub fn MouseInputEvent::position(self : MouseInputEvent) -> MousePosition {
  self.position
}
