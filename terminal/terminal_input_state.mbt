///|
const KittyKeyboardStackLen : Int32 = 8

///|
const KittyKeyboardFlagsMask : Byte = 0x1F

///|
priv struct TerminalInputFlags {
  mut mouse_shift_capture : Bool?
  mut modify_other_keys_2 : Bool
}

///|
fn TerminalInputFlags::new() -> TerminalInputFlags {
  { mouse_shift_capture: None, modify_other_keys_2: false, }
}

///|
fn TerminalInputFlags::modify_other_keys_2(self : TerminalInputFlags) -> Bool {
  self.modify_other_keys_2
}

///|
fn TerminalInputFlags::set_mouse_shift_capture(
  self : TerminalInputFlags,
  enabled : Bool,
) -> Unit {
  self.mouse_shift_capture = Some(enabled)
}

///|
fn TerminalInputFlags::apply_modify_key_format(
  self : TerminalInputFlags,
  format : @vt.ModifyKeyFormat,
) -> Unit {
  self.modify_other_keys_2 = false
  match format {
    OtherKeysNumeric => self.modify_other_keys_2 = true
    Legacy
    | CursorKeys
    | FunctionKeys
    | OtherKeysNone
    | OtherKeysNumericExcept => ()
  }
}

///|
fn TerminalInputFlags::full_reset(self : TerminalInputFlags) -> Unit {
  self.mouse_shift_capture = None
  self.modify_other_keys_2 = false
}

///|
priv struct KittyKeyboardState {
  mut flags : Array[@vt.KittyKeyboardFlags]
  mut idx : Int32
}

///|
fn KittyKeyboardState::new() -> KittyKeyboardState {
  { flags: empty_kitty_keyboard_stack(), idx: 0, }
}

///|
fn KittyKeyboardState::current(
  self : KittyKeyboardState,
) -> @vt.KittyKeyboardFlags {
  self.flags[self.idx]
}

///|
fn KittyKeyboardState::set(
  self : KittyKeyboardState,
  flags : @vt.KittyKeyboardFlags,
) -> Unit {
  self.flags[self.idx] = flags
}

///|
fn KittyKeyboardState::set_or(
  self : KittyKeyboardState,
  flags : @vt.KittyKeyboardFlags,
) -> Unit {
  self.flags[self.idx] = @vt.KittyKeyboardFlags::from_byte(
    (self.current().bits() | flags.bits()) & KittyKeyboardFlagsMask,
  )
}

///|
fn KittyKeyboardState::set_not(
  self : KittyKeyboardState,
  flags : @vt.KittyKeyboardFlags,
) -> Unit {
  self.flags[self.idx] = @vt.KittyKeyboardFlags::from_byte(
    clear_kitty_keyboard_flags(self.current().bits(), flags.bits()),
  )
}

///|
fn KittyKeyboardState::push(
  self : KittyKeyboardState,
  flags : @vt.KittyKeyboardFlags,
) -> Unit {
  self.idx = wrapped_kitty_keyboard_index(self.idx + 1)
  self.flags[self.idx] = flags
}

///|
fn KittyKeyboardState::pop(self : KittyKeyboardState, count : UInt16) -> Unit {
  if count.to_int() >= KittyKeyboardStackLen {
    self.reset()
    return
  }

  let mut remaining = count.to_int()
  while remaining > 0 {
    self.flags[self.idx] = @vt.KittyKeyboardFlags::none()
    self.idx = wrapped_kitty_keyboard_index(self.idx - 1)
    remaining -= 1
  }
}

///|
fn KittyKeyboardState::reset(self : KittyKeyboardState) -> Unit {
  self.flags = empty_kitty_keyboard_stack()
  self.idx = 0
}

///|
fn empty_kitty_keyboard_stack() -> Array[@vt.KittyKeyboardFlags] {
  Array::make(KittyKeyboardStackLen, @vt.KittyKeyboardFlags::none())
}

///|
fn clear_kitty_keyboard_flags(current : Byte, mask : Byte) -> Byte {
  let mut result = current
  let mut bit_index = 0
  while bit_index < 5 {
    let bit = (1 << bit_index).to_byte()
    if (mask & bit) != 0 && (result & bit) != 0 {
      result = result ^ bit
    }
    bit_index += 1
  }
  result
}

///|
fn wrapped_kitty_keyboard_index(index : Int32) -> Int32 {
  if index < 0 {
    KittyKeyboardStackLen - 1
  } else if index >= KittyKeyboardStackLen {
    0
  } else {
    index
  }
}
