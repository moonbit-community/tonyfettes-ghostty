///|
test "key mods/builders and helpers preserve the upstream bit semantics" {
  let mods = @input.KeyMods::new()
    .with_shift(true)
    .with_ctrl(true)
    .with_alt(true)
    .with_super_(true)
    .with_caps_lock(true)
    .with_num_lock(true)
    .with_shift_side(Right)
    .with_ctrl_side(Right)
    .with_alt_side(Right)
    .with_super_side(Right)

  guard mods.shift() && mods.ctrl() && mods.alt() && mods.super_() else {
    fail("expected primary modifier bits to be set")
  }
  guard mods.caps_lock() && mods.num_lock() else {
    fail("expected lock modifiers to be set")
  }
  guard mods.shift_side() == Right else { fail("expected right shift side") }
  guard mods.ctrl_side() == Right else { fail("expected right ctrl side") }
  guard mods.alt_side() == Right else { fail("expected right alt side") }
  guard mods.super_side() == Right else { fail("expected right super side") }
  guard !mods.empty() else { fail("expected non-empty modifier set") }

  let binding = mods.binding()
  guard binding.shift() && binding.ctrl() && binding.alt() && binding.super_() else {
    fail("expected binding modifiers to keep the bindable bits")
  }
  guard !binding.caps_lock() && !binding.num_lock() else {
    fail("binding modifiers should drop lock bits")
  }
  guard binding.shift_side() == Left else {
    fail("binding modifiers should clear side metadata")
  }

  let cleared = mods.unset(
    @input.KeyMods::new().with_shift(true).with_alt(true),
  )
  guard !cleared.shift() && !cleared.alt() else {
    fail("unset should clear requested modifier bits")
  }
  guard cleared.ctrl() && cleared.super_() else {
    fail("unset should preserve unrelated bits")
  }

  let unlocked = mods.without_locks()
  guard !unlocked.caps_lock() && !unlocked.num_lock() else {
    fail("without_locks should clear lock bits")
  }
  guard unlocked.shift() &&
    unlocked.ctrl() &&
    unlocked.alt() &&
    unlocked.super_() else {
    fail("without_locks should keep the primary modifiers")
  }

  let toggled_off = mods.with_shift(false)
  guard !toggled_off.shift() else {
    fail("with_shift(false) should clear the shift bit")
  }
}

///|
test "key/codepoint covers printable and non-printable keys" {
  guard @input.Key::KeyA.codepoint() == Some(b'a'.to_uint()) else {
    fail("KeyA should map to lowercase a")
  }
  guard @input.Key::KeyB.codepoint() == Some(b'b'.to_uint()) else {
    fail("KeyB should map to lowercase b")
  }
  guard @input.Key::KeyC.codepoint() == Some(b'c'.to_uint()) else {
    fail("KeyC should map to lowercase c")
  }
  guard @input.Key::KeyD.codepoint() == Some(b'd'.to_uint()) else {
    fail("KeyD should map to lowercase d")
  }
  guard @input.Key::Digit7.codepoint() == Some(b'7'.to_uint()) else {
    fail("Digit7 should map to 7")
  }
  guard @input.Key::Digit8.codepoint() == Some(b'8'.to_uint()) else {
    fail("Digit8 should map to 8")
  }
  guard @input.Key::Digit9.codepoint() == Some(b'9'.to_uint()) else {
    fail("Digit9 should map to 9")
  }
  guard @input.Key::Semicolon.codepoint() == Some(b';'.to_uint()) else {
    fail("Semicolon should map to semicolon")
  }
  guard @input.Key::Tab.codepoint() == Some(0x09U) else {
    fail("Tab should map to horizontal tab")
  }
  guard @input.Key::NumpadEqual.codepoint() == Some(b'='.to_uint()) else {
    fail("NumpadEqual should map to equals")
  }
  guard @input.Key::BracketLeft.codepoint() == Some(b'['.to_uint()) else {
    fail("BracketLeft should map to left bracket")
  }
  guard @input.Key::BracketRight.codepoint() == Some(b']'.to_uint()) else {
    fail("BracketRight should map to right bracket")
  }
  guard @input.Key::Backslash.codepoint() == Some(b'\\'.to_uint()) else {
    fail("Backslash should map to backslash")
  }
  guard @input.Key::NumpadDecimal.codepoint() == Some(b'.'.to_uint()) else {
    fail("NumpadDecimal should map to period")
  }
  guard @input.Key::NumpadDivide.codepoint() == Some(b'/'.to_uint()) else {
    fail("NumpadDivide should map to slash")
  }
  guard @input.Key::NumpadMultiply.codepoint() == Some(b'*'.to_uint()) else {
    fail("NumpadMultiply should map to asterisk")
  }
  guard @input.Key::Enter.codepoint() == None else {
    fail("Enter should not map to a printable codepoint")
  }
}

///|
test "key mods/constructor labels match builder helpers" {
  let constructed = @input.KeyMods::new(
    shift=true,
    ctrl=true,
    alt=true,
    super_=true,
    caps_lock=true,
    num_lock=true,
    shift_side=Right,
    ctrl_side=Right,
    alt_side=Right,
    super_side=Right,
  )
  let chained = @input.KeyMods::new()
    .with_shift(true)
    .with_ctrl(true)
    .with_alt(true)
    .with_super_(true)
    .with_caps_lock(true)
    .with_num_lock(true)
    .with_shift_side(Right)
    .with_ctrl_side(Right)
    .with_alt_side(Right)
    .with_super_side(Right)
  assert_eq(constructed, chained)
}

///|
test "key event/defaults and constructor roundtrip" {
  let defaults = @input.KeyEvent::new()
  guard defaults.action() == Press else {
    fail("new key events should default to press")
  }
  guard defaults.key() == Unidentified else {
    fail("new key events should default to unidentified")
  }
  guard defaults.mods() == @input.KeyMods::new() else {
    fail("new key events should start with empty modifiers")
  }
  guard defaults.consumed_mods() == @input.KeyMods::new() else {
    fail("new key events should start with empty consumed modifiers")
  }
  guard !defaults.composing() else { fail("new key events should not compose") }
  assert_eq(defaults.utf8(), b"")
  assert_eq(defaults.unshifted_codepoint(), 0U)

  let mods = @input.KeyMods::new(alt=true, super_=true)
  let consumed = @input.KeyMods::new(alt=true)
  let event = @input.KeyEvent::new(
    action=Repeat,
    key=KeyZ,
    mods~,
    consumed_mods=consumed,
    composing=true,
    utf8=b"test",
    unshifted_codepoint=b'z'.to_uint(),
  )

  guard event.action() == Repeat else { fail("expected repeat action") }
  guard event.key() == KeyZ else { fail("expected key z") }
  guard event.mods() == mods else { fail("expected stored modifier set") }
  guard event.consumed_mods() == consumed else {
    fail("expected stored consumed modifier set")
  }
  guard event.composing() else { fail("expected composing key event") }
  assert_eq(event.utf8(), b"test")
  assert_eq(event.unshifted_codepoint(), b'z'.to_uint())
}

///|
test "key event/effective mods only remove consumed text modifiers" {
  let mods = @input.KeyMods::new(shift=true, ctrl=true)
  let consumed = @input.KeyMods::new(shift=true)
  let without_text = @input.KeyEvent::new(mods~, consumed_mods=consumed)

  guard without_text.effective_mods() == mods else {
    fail("empty utf8 should preserve the original modifier set")
  }

  let with_text = @input.KeyEvent::new(mods~, consumed_mods=consumed, utf8=b"A")
  let effective = with_text.effective_mods()
  guard !effective.shift() else {
    fail("expected consumed shift to be removed once utf8 text exists")
  }
  guard effective.ctrl() else { fail("expected ctrl to remain active") }
}
