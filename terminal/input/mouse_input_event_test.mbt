///|
test "mouse input event/defaults and constructor roundtrip" {
  let defaults = @input.MouseInputEvent::new()
  guard defaults.action() == Press else {
    fail("mouse events should default to press")
  }
  guard defaults.button() == None else {
    fail("mouse events should start without a button")
  }
  guard defaults.mods() == @input.KeyMods::new() else {
    fail("mouse events should start with empty modifiers")
  }
  guard defaults.position() == @input.MousePosition::new(0.0F, 0.0F) else {
    fail("mouse events should start at the origin")
  }

  let mods = @input.KeyMods::new(shift=true, ctrl=true)
  let position = @input.MousePosition::new(12.5F, -4.0F)
  let event = @input.MouseInputEvent::new(
    action=Motion,
    button=Left,
    mods~,
    position~,
  )

  guard event.action() == Motion else { fail("expected motion action") }
  guard event.button() == Some(Left) else {
    fail("expected stored left button")
  }
  guard event.mods() == mods else { fail("expected stored modifiers") }
  guard event.position() == position else { fail("expected stored position") }

  let no_button = @input.MouseInputEvent::new(action=Motion, mods~, position~)
  guard no_button.button() == None else {
    fail("omitting button should leave the optional button unset")
  }
}

///|
test "mouse position/exposes float coordinates" {
  let position = @input.MousePosition::new(3.25F, 9.5F)
  assert_eq(position.x(), 3.25F)
  assert_eq(position.y(), 9.5F)
}
