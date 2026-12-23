///|
fn test_mouse_encoder_size() -> @input.MouseEncoderSize raise {
  @input.MouseEncoderSize::new(
    screen_width=1000U,
    screen_height=1000U,
    cell_width=1U,
    cell_height=1U,
  )
}

///|
fn make_mouse_event(
  action : @input.MouseAction,
  button : @input.MouseButton?,
  x : Float,
  y : Float,
  mods~ : @input.KeyMods = @input.KeyMods::new(),
) -> @input.MouseInputEvent {
  @input.MouseInputEvent::new(
    action~,
    button?,
    mods~,
    position=@input.MousePosition::new(x, y),
  )
}

///|
test "mouse encoder size/new validates and exposes fields" {
  try
    ignore(
      @input.MouseEncoderSize::new(
        screen_width=10U,
        screen_height=10U,
        cell_width=0U,
        cell_height=1U,
      ),
    )
  catch {
    InvalidCellSize(cell_width=0U, cell_height=1U) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected zero cell width to be rejected")
  }
  try
    ignore(
      @input.MouseEncoderSize::new(
        screen_width=10U,
        screen_height=10U,
        cell_width=1U,
        cell_height=0U,
      ),
    )
  catch {
    InvalidCellSize(cell_width=1U, cell_height=0U) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected zero cell height to be rejected")
  }

  let size = @input.MouseEncoderSize::new(
    screen_width=80U,
    screen_height=24U,
    cell_width=8U,
    cell_height=16U,
    padding_top=1U,
    padding_bottom=2U,
    padding_right=3U,
    padding_left=4U,
  )
  guard size.screen_width() == 80U &&
    size.screen_height() == 24U &&
    size.cell_width() == 8U &&
    size.cell_height() == 16U &&
    size.padding_top() == 1U &&
    size.padding_bottom() == 2U &&
    size.padding_right() == 3U &&
    size.padding_left() == 4U else {
    fail("expected mouse encoder size accessors")
  }
}

///|
test "mouse encoder/new and setters expose typed owner surface" {
  let encoder = @input.MouseEncoder::new()
  guard encoder.event() == None &&
    encoder.format() == X10 &&
    encoder.size() ==
    @input.MouseEncoderSize::new(
      screen_width=1U,
      screen_height=1U,
      cell_width=1U,
      cell_height=1U,
    ) &&
    !encoder.any_button_pressed() &&
    !encoder.track_last_cell() else {
    fail("expected default mouse encoder state")
  }

  let size = @input.MouseEncoderSize::new(
    screen_width=80U,
    screen_height=24U,
    cell_width=8U,
    cell_height=16U,
  )
  encoder.set_event(Any)
  encoder.set_format(Sgr)
  encoder.set_size(size)
  encoder.set_any_button_pressed(true)
  encoder.set_track_last_cell(true)

  guard encoder.event() == Any &&
    encoder.format() == Sgr &&
    encoder.size() == size &&
    encoder.any_button_pressed() &&
    encoder.track_last_cell() else {
    fail("expected setter updates on mouse encoder")
  }

  encoder.set_track_last_cell(false)
  guard !encoder.track_last_cell() else {
    fail("expected track-last-cell disable")
  }
}

///|
test "mouse encoder/sync updates mode and format only" {
  let encoder = @input.MouseEncoder::new()
  let size = @input.MouseEncoderSize::new(
    screen_width=800U,
    screen_height=600U,
    cell_width=10U,
    cell_height=20U,
  )
  encoder.set_size(size)
  encoder.set_event(Any)
  encoder.set_format(Sgr)

  // Adopting Button/Urxvt updates event + format while leaving the
  // caller-owned size untouched.
  encoder.sync(event=Button, format=Urxvt)

  guard encoder.event() == Button &&
    encoder.format() == Urxvt &&
    encoder.size() == size else {
    fail("expected sync to update mode and format only")
  }
}

///|
test "mouse encoder/none x10 and normal mode reporting follow upstream rules" {
  let left_press = make_mouse_event(Press, Some(Left), 0.0F, 0.0F)
  let left_release = make_mouse_event(Release, Some(Left), 0.0F, 0.0F)
  let left_motion = make_mouse_event(Motion, Some(Left), 0.0F, 0.0F)

  let none_encoder = @input.MouseEncoder::new()
  none_encoder.set_size(test_mouse_encoder_size())
  guard none_encoder.encode(left_press) == b"" else {
    fail("expected none mode to stay silent")
  }

  let x10 = @input.MouseEncoder::new()
  x10.set_event(X10)
  x10.set_format(X10)
  x10.set_size(test_mouse_encoder_size())
  guard x10.encode(left_press) == b"\x1B[M !!" else {
    fail("expected x10 press encoding")
  }
  guard x10.encode(left_release) == b"" &&
    x10.encode(make_mouse_event(Press, Some(Four), 0.0F, 0.0F)) == b"" else {
    fail("expected x10 filtering rules")
  }

  let normal = @input.MouseEncoder::new()
  normal.set_event(Normal)
  normal.set_format(Sgr)
  normal.set_size(test_mouse_encoder_size())
  guard normal.encode(left_motion) == b"" else {
    fail("expected normal mode to ignore motion")
  }
  guard normal.encode(left_release) == b"\x1B[<0;1;1m" else {
    fail("expected normal mode release reporting")
  }
}

///|
test "mouse encoder/button and any modes handle null buttons and sgr release" {
  let encoder = @input.MouseEncoder::new()
  encoder.set_event(Button)
  encoder.set_format(Sgr)
  encoder.set_size(test_mouse_encoder_size())

  guard encoder.encode(make_mouse_event(Motion, None, 1.0F, 2.0F)) == b"" else {
    fail("expected button mode to require a button")
  }

  encoder.set_event(Any)
  guard encoder.encode(make_mouse_event(Motion, None, 1.0F, 2.0F)) ==
    b"\x1B[<35;2;3M" else {
    fail("expected any mode motion without button")
  }
  guard encoder.encode(make_mouse_event(Press, Some(Middle), 4.0F, 5.0F)) ==
    b"\x1B[<1;5;6M" else {
    fail("expected middle-button sgr press encoding")
  }
  guard encoder.encode(make_mouse_event(Release, Some(Right), 4.0F, 5.0F)) ==
    b"\x1B[<2;5;6m" else {
    fail("expected sgr release to keep button identity")
  }
}

///|
test "mouse encoder/utf8 urxvt and sgr pixels formats encode correctly" {
  let utf8_encoder = @input.MouseEncoder::new()
  utf8_encoder.set_event(Any)
  utf8_encoder.set_format(Utf8)
  utf8_encoder.set_size(test_mouse_encoder_size())
  let utf8_bytes = utf8_encoder.encode(
    make_mouse_event(Press, Some(Left), 300.0F, 400.0F),
  )
  guard utf8_bytes[:4] == b"\x1B[M " else {
    fail("expected utf8 prefix and button byte")
  }
  let decoded = @utf8.decode(utf8_bytes[4:])
  guard decoded == "\u{14D}\u{1B1}" else {
    fail("expected utf8 coordinate encoding")
  }
  utf8_encoder.set_size(
    @input.MouseEncoderSize::new(
      screen_width=10U,
      screen_height=0x110100U,
      cell_width=1U,
      cell_height=1U,
    ),
  )
  let clamped_utf8 = utf8_encoder.encode(
    make_mouse_event(Press, Some(Left), 0.0F, 1114176.0F),
  )
  let clamped_decoded = @utf8.decode(clamped_utf8[4:])
  guard clamped_decoded == "\u{21}\u{FFFD}" else {
    fail("expected oversized utf8 coordinate to use replacement character")
  }

  let urxvt = @input.MouseEncoder::new()
  urxvt.set_event(Any)
  urxvt.set_format(Urxvt)
  urxvt.set_size(test_mouse_encoder_size())
  let mods = @input.KeyMods::new()
    .with_shift(true)
    .with_alt(true)
    .with_ctrl(true)
  guard urxvt.encode(make_mouse_event(Press, Some(Left), 2.0F, 3.0F, mods~)) ==
    b"\x1B[60;3;4M" else {
    fail("expected urxvt encoding with modifiers")
  }
  guard urxvt.encode(make_mouse_event(Release, Some(Right), 2.0F, 3.0F)) ==
    b"\x1B[35;3;4M" else {
    fail("expected urxvt release legacy button encoding")
  }

  let pixels = @input.MouseEncoder::new()
  pixels.set_event(Any)
  pixels.set_format(SgrPixels)
  pixels.set_any_button_pressed(true)
  pixels.set_size(
    @input.MouseEncoderSize::new(
      screen_width=100U,
      screen_height=100U,
      cell_width=10U,
      cell_height=10U,
      padding_top=2U,
      padding_left=1U,
    ),
  )
  guard pixels.encode(make_mouse_event(Press, Some(Left), 10.0F, 20.0F)) ==
    b"\x1B[<0;9;18M" else {
    fail("expected sgr pixels terminal-space coordinates")
  }
  guard pixels.encode(make_mouse_event(Release, Some(Right), 10.0F, 20.0F)) ==
    b"\x1B[<2;9;18m" else {
    fail("expected sgr pixels release encoding")
  }
  guard pixels.encode(make_mouse_event(Press, Some(Left), -1.0F, -2.0F)) ==
    b"\x1B[<0;-2;-4M" else {
    fail("expected sgr pixels negative terminal-space coordinates")
  }
}

///|
test "mouse encoder/x10 limits wheel buttons and viewport boundary" {
  let x10 = @input.MouseEncoder::new()
  x10.set_event(X10)
  x10.set_format(X10)
  x10.set_size(test_mouse_encoder_size())

  guard x10.encode(make_mouse_event(Press, Some(Left), 223.0F, 0.0F)) == b"" else {
    fail("expected x10 coordinate limit guard")
  }

  let sgr = @input.MouseEncoder::new()
  sgr.set_event(Any)
  sgr.set_format(Sgr)
  sgr.set_size(
    @input.MouseEncoderSize::new(
      screen_width=10U,
      screen_height=10U,
      cell_width=2U,
      cell_height=2U,
    ),
  )
  guard sgr.encode(make_mouse_event(Press, Some(Left), 10.0F, 10.0F)) ==
    b"\x1B[<0;5;5M" else {
    fail("expected viewport-boundary position to clamp into final cell")
  }

  guard sgr.encode(make_mouse_event(Press, Some(Four), 0.0F, 0.0F)) ==
    b"\x1B[<64;1;1M" &&
    sgr.encode(make_mouse_event(Press, Some(Five), 0.0F, 0.0F)) ==
    b"\x1B[<65;1;1M" &&
    sgr.encode(make_mouse_event(Press, Some(Six), 0.0F, 0.0F)) ==
    b"\x1B[<66;1;1M" &&
    sgr.encode(make_mouse_event(Press, Some(Seven), 0.0F, 0.0F)) ==
    b"\x1B[<67;1;1M" &&
    sgr.encode(make_mouse_event(Press, Some(Eight), 0.0F, 0.0F)) ==
    b"\x1B[<128;1;1M" &&
    sgr.encode(make_mouse_event(Press, Some(Nine), 0.0F, 0.0F)) ==
    b"\x1B[<129;1;1M" &&
    sgr.encode(make_mouse_event(Press, Some(Ten), 0.0F, 0.0F)) == b"" else {
    fail("expected wheel and unsupported button handling")
  }

  let padded = @input.MouseEncoder::new()
  padded.set_event(Any)
  padded.set_format(Sgr)
  padded.set_size(
    @input.MouseEncoderSize::new(
      screen_width=2U,
      screen_height=2U,
      cell_width=4U,
      cell_height=4U,
      padding_top=4U,
      padding_left=4U,
    ),
  )
  guard padded.encode(make_mouse_event(Press, Some(Left), 0.0F, 0.0F)) ==
    b"\x1B[<0;1;1M" else {
    fail("expected degenerate padded size to clamp into a single cell")
  }
}

///|
test "mouse encoder/out of viewport motion and dedupe follow state" {
  let encoder = @input.MouseEncoder::new()
  encoder.set_event(Any)
  encoder.set_format(Sgr)
  encoder.set_size(test_mouse_encoder_size())
  encoder.set_track_last_cell(true)

  let motion = make_mouse_event(Motion, Some(Left), 5.0F, 6.0F)
  guard encoder.encode(motion) == b"\x1B[<32;6;7M" else {
    fail("expected first motion write")
  }
  guard encoder.encode(motion) == b"" else {
    fail("expected same-cell motion dedupe")
  }

  encoder.reset()
  guard encoder.encode(motion) == b"\x1B[<32;6;7M" else {
    fail("expected reset to clear dedupe state")
  }

  encoder.set_any_button_pressed(false)
  guard encoder.encode(make_mouse_event(Motion, Some(Left), -1.0F, -1.0F)) ==
    b"" else {
    fail("expected out-of-viewport motion without button state to stay silent")
  }

  encoder.set_any_button_pressed(true)
  encoder.reset()
  guard encoder.encode(make_mouse_event(Motion, Some(Left), -1.0F, -1.0F)) ==
    b"\x1B[<32;1;1M" else {
    fail("expected out-of-viewport motion with button state to report")
  }
}
