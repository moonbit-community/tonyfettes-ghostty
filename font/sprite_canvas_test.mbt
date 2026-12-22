///|
fn canvas_index(canvas : @font.SpriteCanvas, x : UInt32, y : UInt32) -> Int32 {
  (y * canvas.width() + x).reinterpret_as_int()
}

///|
test "sprite codepoint mapping" {
  assert_eq(@font.Sprite::start(), 0x110000U)
  assert_eq(@font.Sprite::end(), 0xFFFFFFFFU)
  assert_eq(@font.Sprite::underline().codepoint(), @font.Sprite::start())
  assert_eq(
    @font.Sprite::underline_double().codepoint(),
    @font.Sprite::start() + 1U,
  )
  assert_eq(
    @font.Sprite::underline_dotted().codepoint(),
    @font.Sprite::start() + 2U,
  )
  assert_eq(
    @font.Sprite::underline_dashed().codepoint(),
    @font.Sprite::start() + 3U,
  )
  assert_eq(
    @font.Sprite::underline_curly().codepoint(),
    @font.Sprite::start() + 4U,
  )
  assert_eq(
    @font.Sprite::strikethrough().codepoint(),
    @font.Sprite::start() + 5U,
  )
  assert_eq(@font.Sprite::overline().codepoint(), @font.Sprite::start() + 6U)
  assert_eq(@font.Sprite::cursor_rect().codepoint(), @font.Sprite::start() + 7U)
  assert_eq(
    @font.Sprite::cursor_hollow_rect().codepoint(),
    @font.Sprite::start() + 8U,
  )
  assert_eq(@font.Sprite::cursor_bar().codepoint(), @font.Sprite::start() + 9U)
  assert_eq(
    @font.Sprite::cursor_underline().codepoint(),
    @font.Sprite::start() + 10U,
  )
  guard @font.Sprite::from_codepoint(@font.Sprite::cursor_bar().codepoint()).map(s => {
        s.codepoint()
      },
    ) ==
    Some(@font.Sprite::cursor_bar().codepoint()) else {
    fail("expected cursor bar sprite mapping")
  }
  guard @font.Sprite::from_codepoint(0x10FFFFU) == None else {
    fail("expected max Unicode codepoint to be outside sprite range")
  }
  guard @font.Sprite::from_codepoint(@font.Sprite::start() + 11U) == None else {
    fail("expected unknown sprite codepoint to be rejected")
  }
}

///|
test "sprite color values" {
  assert_eq(@font.SpriteColor::on().value(), 0xFF)
  assert_eq(@font.SpriteColor::off().value(), 0x00)
  assert_eq(@font.SpriteColor::from_byte(0x40).value(), 0x40)
}

///|
test "sprite canvas new includes padding" {
  let canvas = @font.SpriteCanvas::new(
    width=4U,
    height=3U,
    padding_x=1U,
    padding_y=2U,
  )
  assert_eq(canvas.width(), 6U)
  assert_eq(canvas.height(), 7U)
  assert_eq(canvas.data().length(), 42)
  guard !canvas.data().contains(1) else {
    fail("expected zeroed alpha surface")
  }
}

///|
test "sprite canvas pixel writes through padding transform" {
  let canvas = @font.SpriteCanvas::new(
    width=4U,
    height=3U,
    padding_x=1U,
    padding_y=2U,
  )
  canvas.pixel(0, 0, @font.SpriteColor::on())
  assert_eq(canvas.data()[canvas_index(canvas, 1U, 2U)], 0xFF)
  canvas.pixel(-1, -2, @font.SpriteColor::from_byte(0x40))
  assert_eq(canvas.data()[canvas_index(canvas, 0U, 0U)], 0x40)
}

///|
test "sprite canvas pixel clips outside surface" {
  let canvas = @font.SpriteCanvas::new(width=2U, height=2U)
  canvas.pixel(-1, 0, @font.SpriteColor::on())
  canvas.pixel(0, -1, @font.SpriteColor::on())
  canvas.pixel(2, 0, @font.SpriteColor::on())
  canvas.pixel(0, 2, @font.SpriteColor::on())
  guard !canvas.data().contains(0xFF) else {
    fail("out-of-surface pixels should not modify alpha data")
  }
}

///|
test "sprite canvas rect and box draw filled rectangles" {
  let canvas = @font.SpriteCanvas::new(
    width=5U,
    height=4U,
    padding_x=1U,
    padding_y=1U,
  )
  canvas.rect(
    @font.SpriteRect::new(x=1, y=1, width=2, height=2),
    @font.SpriteColor::on(),
  )
  assert_eq(canvas.data()[canvas_index(canvas, 2U, 2U)], 0xFF)
  assert_eq(canvas.data()[canvas_index(canvas, 3U, 3U)], 0xFF)
  assert_eq(canvas.data()[canvas_index(canvas, 1U, 1U)], 0x00)

  canvas.box(4, 3, 2, 2, @font.SpriteColor::from_byte(0x80))
  assert_eq(canvas.data()[canvas_index(canvas, 3U, 3U)], 0x80)
  assert_eq(canvas.data()[canvas_index(canvas, 4U, 3U)], 0x80)
  assert_eq(canvas.data()[canvas_index(canvas, 4U, 4U)], 0x00)
}

///|
test "sprite canvas write atlas trims transparent border" {
  let canvas = @font.SpriteCanvas::new(
    width=4U,
    height=3U,
    padding_x=1U,
    padding_y=1U,
  )
  canvas.pixel(1, 1, @font.SpriteColor::on())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let region = canvas.write_atlas(atlas)
  assert_eq(region, @font.AtlasRegion::new(x=1U, y=1U, width=1U, height=1U))
  assert_eq(canvas.clip_top(), 2U)
  assert_eq(canvas.clip_left(), 2U)
  assert_eq(canvas.clip_right(), 3U)
  assert_eq(canvas.clip_bottom(), 2U)
  assert_eq(atlas.data()[(atlas.size() + 1U).reinterpret_as_int()], 0xFF)
}

///|
test "sprite canvas write atlas preserves trimmed multi-byte alpha" {
  let canvas = @font.SpriteCanvas::new(
    width=3U,
    height=3U,
    padding_x=1U,
    padding_y=1U,
  )
  canvas.pixel(0, 0, @font.SpriteColor::from_byte(0x40))
  canvas.pixel(1, 0, @font.SpriteColor::from_byte(0x80))
  canvas.pixel(0, 1, @font.SpriteColor::from_byte(0xC0))
  canvas.pixel(1, 1, @font.SpriteColor::on())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let region = canvas.write_atlas(atlas)
  assert_eq(region, @font.AtlasRegion::new(x=1U, y=1U, width=2U, height=2U))
  let data = atlas.data()
  assert_eq(data[33], 0x40)
  assert_eq(data[34], 0x80)
  assert_eq(data[65], 0xC0)
  assert_eq(data[66], 0xFF)
}

///|
test "sprite canvas write atlas all transparent returns empty region" {
  let canvas = @font.SpriteCanvas::new(width=2U, height=2U)
  let atlas = @font.Atlas::new(8U, Grayscale)
  let modified = atlas.modified()
  let region = canvas.write_atlas(atlas)
  assert_eq(region, @font.AtlasRegion::new(x=0U, y=0U, width=0U, height=0U))
  assert_eq(atlas.modified(), modified)
}

///|
test "sprite canvas invert" {
  let canvas = @font.SpriteCanvas::new(width=3U, height=1U)
  canvas.pixel(0, 0, @font.SpriteColor::off())
  canvas.pixel(1, 0, @font.SpriteColor::from_byte(0x40))
  canvas.pixel(2, 0, @font.SpriteColor::on())
  canvas.invert()
  assert_eq(canvas.data()[0], 0xFF)
  assert_eq(canvas.data()[1], 0xBF)
  assert_eq(canvas.data()[2], 0x00)
}

///|
test "sprite canvas write atlas requires grayscale atlas" {
  let canvas = @font.SpriteCanvas::new(width=2U, height=2U)
  let atlas = @font.Atlas::new(8U, Bgr)
  try canvas.write_atlas(atlas) catch {
    IncompatibleFormat(expected=Grayscale, actual=Bgr) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected IncompatibleFormat")
  }
}
