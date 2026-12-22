///|
fn sprite_face_test_metrics() -> @font.Metrics {
  {
    cell_width: 8U,
    cell_height: 16U,
    cell_baseline: 12U,
    underline_position: 14U,
    underline_thickness: 1U,
    strikethrough_position: 8U,
    strikethrough_thickness: 1U,
    overline_position: 0,
    overline_thickness: 1U,
    box_thickness: 1U,
    cursor_thickness: 1U,
    cursor_height: 16U,
    icon_height: 16.0,
    icon_height_single: 12.0,
    face_width: 8.0,
    face_height: 16.0,
    face_y: 0.0,
  }
}

///|
fn blank_glyph() -> @font.Glyph {
  { width: 0U, height: 0U, offset_x: 0, offset_y: 0, atlas_x: 0U, atlas_y: 0U, }
}

///|
fn sprite_face_atlas_pixel(atlas : @font.Atlas, x : UInt32, y : UInt32) -> Byte {
  atlas.data[(y * atlas.size + x).reinterpret_as_int()]
}

///|
fn sprite_face_glyph_contains(
  atlas : @font.Atlas,
  glyph : @font.Glyph,
  value : Byte,
) -> Bool {
  let mut found = false
  for y in 0..<glyph.height.reinterpret_as_int() {
    for x in 0..<glyph.width.reinterpret_as_int() {
      if sprite_face_atlas_pixel(
          atlas,
          glyph.atlas_x + x.reinterpret_as_uint(),
          glyph.atlas_y + y.reinterpret_as_uint(),
        ) ==
        value {
        found = true
      }
    }
  }
  found
}

///|
test "sprite face has codepoint for translated draw function lookup ranges" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  assert_true(face.has_codepoint(@font.Sprite::underline().codepoint()))
  assert_true(face.has_codepoint(@font.Sprite::underline_double().codepoint()))
  assert_false(face.has_codepoint(@font.Sprite::underline_dotted().codepoint()))
  assert_true(face.has_codepoint(@font.Sprite::underline_dashed().codepoint()))
  assert_false(face.has_codepoint(@font.Sprite::underline_curly().codepoint()))
  assert_true(face.has_codepoint(@font.Sprite::strikethrough().codepoint()))
  assert_true(face.has_codepoint(@font.Sprite::overline().codepoint()))
  assert_true(face.has_codepoint(@font.Sprite::cursor_rect().codepoint()))
  assert_true(
    face.has_codepoint(@font.Sprite::cursor_hollow_rect().codepoint()),
  )
  assert_true(face.has_codepoint(@font.Sprite::cursor_bar().codepoint()))
  assert_true(face.has_codepoint(@font.Sprite::cursor_underline().codepoint()))
  assert_true(face.has_codepoint(0x2500U))
  assert_true(face.has_codepoint(0x256CU))
  assert_false(face.has_codepoint(0x256DU))
  assert_false(face.has_codepoint(0x2573U))
  assert_true(face.has_codepoint(0x2574U))
  assert_true(face.has_codepoint(0x257FU))
  assert_true(face.has_codepoint(0x2580U))
  assert_true(face.has_codepoint(0x259FU))
  assert_true(face.has_codepoint(0x2800U))
  assert_true(face.has_codepoint(0x28FFU))
  assert_true(face.has_codepoint(0x1CC1BU))
  assert_true(face.has_codepoint(0x1CC1EU))
  assert_true(face.has_codepoint(0x1CC21U))
  assert_true(face.has_codepoint(0x1CC2FU))
  assert_true(face.has_codepoint(0x1CD00U))
  assert_true(face.has_codepoint(0x1CDE5U))
  assert_true(face.has_codepoint(0x1CE16U))
  assert_true(face.has_codepoint(0x1CE19U))
  assert_true(face.has_codepoint(0x1CE51U))
  assert_true(face.has_codepoint(0x1CE8FU))
  assert_true(face.has_codepoint(0x1CE90U))
  assert_true(face.has_codepoint(0x1CEAFU))
  assert_true(face.has_codepoint(0x1FB00U))
  assert_true(face.has_codepoint(0x1FB3BU))
  assert_true(face.has_codepoint(0x1FB70U))
  assert_true(face.has_codepoint(0x1FB97U))
  assert_true(face.has_codepoint(0x1FBAFU))
  assert_true(face.has_codepoint(0x1FBCEU))
  assert_true(face.has_codepoint(0x1FBCFU))
  assert_true(face.has_codepoint(0x1FBE4U))
  assert_true(face.has_codepoint(0x1FBE7U))
  assert_false(face.has_codepoint(0x24FFU))
  assert_false(face.has_codepoint(0x2600U))
  assert_false(face.has_codepoint(0x2900U))
  assert_false(face.has_codepoint(0x1CC1AU))
  assert_false(face.has_codepoint(0x1CC1FU))
  assert_false(face.has_codepoint(0x1CC20U))
  assert_false(face.has_codepoint(0x1CC30U))
  assert_false(face.has_codepoint(0x1CCFFU))
  assert_false(face.has_codepoint(0x1CDE6U))
  assert_false(face.has_codepoint(0x1CE15U))
  assert_false(face.has_codepoint(0x1CE1AU))
  assert_false(face.has_codepoint(0x1CE50U))
  assert_false(face.has_codepoint(0x1CEB0U))
  assert_false(face.has_codepoint(0x1FB3CU))
  assert_false(face.has_codepoint(0x1FB68U))
  assert_false(face.has_codepoint(0x1FB98U))
  assert_false(face.has_codepoint(0x1FBA0U))
  assert_false(face.has_codepoint(0x1FBBDU))
  assert_false(face.has_codepoint(0x1FBD0U))
  assert_false(face.has_codepoint(0x1FBE0U))
  assert_false(face.has_codepoint(0x1FBE8U))
}

///|
test "sprite face unsupported codepoint returns blank glyph" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let glyph = face.render_glyph(atlas, 0x2600U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard glyph == blank_glyph() else {
    fail("expected unsupported sprite to return a blank glyph")
  }
  assert_eq(atlas.modified, 1U)
}

///|
test "sprite face deferred special codepoints return blank glyph" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let dotted = face.render_glyph(
    atlas,
    @font.Sprite::underline_dotted().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  let curly = face.render_glyph(
    atlas,
    @font.Sprite::underline_curly().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard dotted == blank_glyph() && curly == blank_glyph() else {
    fail("expected deferred special sprites to remain blank")
  }
}

///|
test "sprite face deferred box drawing codepoints return blank glyph" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(32U, Grayscale)
  for cp in 0x256DU..<=0x2573U {
    assert_false(face.has_codepoint(cp))
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph == blank_glyph() else {
      fail("expected deferred box drawing sprite to remain blank")
    }
  }
}

///|
test "sprite face deferred legacy supplement codepoints return blank glyph" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let deferred : ReadOnlyArray[UInt32] = [
    0x1CC1AU, 0x1CC1FU, 0x1CC30U, 0x1CCFFU, 0x1CDE6U, 0x1CE0BU, 0x1CE0CU, 0x1CE15U,
    0x1CE1AU,
  ]
  for cp in deferred {
    assert_false(face.has_codepoint(cp))
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph == blank_glyph() else {
      fail("expected deferred legacy supplement sprite to remain blank")
    }
  }
}

///|
test "sprite face deferred legacy computing codepoints return blank glyph" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let deferred : ReadOnlyArray[UInt32] = [
    0x1FB3CU, 0x1FB68U, 0x1FB98U, 0x1FB9AU, 0x1FBA0U, 0x1FBBDU, 0x1FBD0U, 0x1FBE0U,
    0x1FBE8U,
  ]
  for cp in deferred {
    assert_false(face.has_codepoint(cp))
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph == blank_glyph() else {
      fail("expected deferred legacy computing sprite to remain blank")
    }
  }
}

///|
test "sprite face box dash fallback draws solid centered lines" {
  let metrics = {
    ..sprite_face_test_metrics(),
    cell_width: 3U,
    cell_height: 3U,
  }
  let face = @font.SpriteFace::new(metrics)
  let atlas = @font.Atlas::new(64U, Grayscale)

  let horizontal = face.render_glyph(atlas, 0x2504U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(horizontal.width, 3U)
  assert_eq(horizontal.height, 1U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, horizontal.atlas_x, horizontal.atlas_y),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, horizontal.atlas_x + 1U, horizontal.atlas_y),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, horizontal.atlas_x + 2U, horizontal.atlas_y),
    0xFF,
  )

  let vertical = face.render_glyph(atlas, 0x2506U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(vertical.width, 1U)
  assert_eq(vertical.height, 3U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, vertical.atlas_x, vertical.atlas_y),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, vertical.atlas_x, vertical.atlas_y + 1U),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, vertical.atlas_x, vertical.atlas_y + 2U),
    0xFF,
  )
}

///|
test "sprite face renders simple box drawing through direct dispatch" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(128U, Grayscale)

  let horizontal = face.render_glyph(atlas, 0x2500U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(horizontal.width, 8U)
  assert_eq(horizontal.height, 1U)
  assert_eq(horizontal.offset_x, 0)
  assert_eq(horizontal.offset_y, 9)
  assert_eq(
    sprite_face_atlas_pixel(atlas, horizontal.atlas_x, horizontal.atlas_y),
    0xFF,
  )

  let vertical = face.render_glyph(atlas, 0x2502U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(vertical.width, 1U)
  assert_eq(vertical.height, 16U)
  assert_eq(vertical.offset_x, 3)
  assert_eq(vertical.offset_y, 16)
  assert_eq(
    sprite_face_atlas_pixel(atlas, vertical.atlas_x, vertical.atlas_y),
    0xFF,
  )
}

///|
test "sprite face renders dashed and double box drawing" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(128U, Grayscale)

  let dashed = face.render_glyph(atlas, 0x2504U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(dashed.width, 7U)
  assert_eq(dashed.height, 1U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, dashed.atlas_x, dashed.atlas_y),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, dashed.atlas_x + 2U, dashed.atlas_y),
    0x00,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, dashed.atlas_x + 3U, dashed.atlas_y),
    0xFF,
  )

  let double = face.render_glyph(atlas, 0x2550U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(double.width, 8U)
  assert_eq(double.height, 3U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, double.atlas_x, double.atlas_y),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, double.atlas_x, double.atlas_y + 1U),
    0x00,
  )
  assert_eq(
    sprite_face_atlas_pixel(atlas, double.atlas_x, double.atlas_y + 2U),
    0xFF,
  )
}

///|
test "sprite face renders every implemented box drawing arm" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(1024U, Grayscale)
  for cp in 0x2500U..<=0x256CU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected box drawing glyph for U+\{cp.to_string(radix=16)}")
    }
  }
  for cp in 0x2574U..<=0x257FU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected box drawing glyph for U+\{cp.to_string(radix=16)}")
    }
  }
}

///|
test "sprite face renders full block through direct range dispatch" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(32U, Grayscale)
  let glyph = face.render_glyph(atlas, 0x2588U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(glyph.width, 8U)
  assert_eq(glyph.height, 16U)
  assert_eq(glyph.offset_x, 0)
  assert_eq(glyph.offset_y, 16)
  assert_eq(sprite_face_atlas_pixel(atlas, glyph.atlas_x, glyph.atlas_y), 0xFF)
}

///|
test "sprite face renders block shade alpha values" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(64U, Grayscale)
  let light = face.render_glyph(atlas, 0x2591U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  let medium = face.render_glyph(atlas, 0x2592U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  let dark = face.render_glyph(atlas, 0x2593U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(sprite_face_atlas_pixel(atlas, light.atlas_x, light.atlas_y), 0x40)
  assert_eq(
    sprite_face_atlas_pixel(atlas, medium.atlas_x, medium.atlas_y),
    0x80,
  )
  assert_eq(sprite_face_atlas_pixel(atlas, dark.atlas_x, dark.atlas_y), 0xC0)
}

///|
test "sprite face renders every block element arm" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(128U, Grayscale)
  for cp in 0x2580U..<=0x259FU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected block element glyph for U+\{cp.to_string(radix=16)}")
    }
  }
}

///|
test "sprite face renders legacy supplement pure block geometry" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(128U, Grayscale)

  let horizontal_right = face.render_glyph(atlas, 0x1CC1BU, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard horizontal_right.width > 0U && horizontal_right.height > 0U else {
    fail("expected legacy horizontal line-composite glyph")
  }
  assert_true(sprite_face_glyph_contains(atlas, horizontal_right, 0xFF))

  let vertical_right = face.render_glyph(atlas, 0x1CE16U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard vertical_right.width > 0U && vertical_right.height > 0U else {
    fail("expected legacy vertical line-composite glyph")
  }
  assert_true(sprite_face_glyph_contains(atlas, vertical_right, 0xFF))

  let separated_quadrant = face.render_glyph(atlas, 0x1CC21U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(separated_quadrant.width, 2U)
  assert_eq(separated_quadrant.height, 6U)
  assert_eq(separated_quadrant.offset_x, 1)
  assert_eq(separated_quadrant.offset_y, 15)
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      separated_quadrant.atlas_x,
      separated_quadrant.atlas_y,
    ),
    0xFF,
  )

  let octant = face.render_glyph(atlas, 0x1CD00U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(octant.width, 4U)
  assert_eq(octant.height, 4U)
  assert_eq(octant.offset_x, 0)
  assert_eq(octant.offset_y, 12)
  assert_eq(
    sprite_face_atlas_pixel(atlas, octant.atlas_x, octant.atlas_y),
    0xFF,
  )

  let separated_sextant = face.render_glyph(atlas, 0x1CE51U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(separated_sextant.width, 2U)
  assert_eq(separated_sextant.height, 3U)
  assert_eq(separated_sextant.offset_x, 1)
  assert_eq(separated_sextant.offset_y, 15)
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      separated_sextant.atlas_x,
      separated_sextant.atlas_y,
    ),
    0xFF,
  )

  let sixteenth = face.render_glyph(atlas, 0x1CE90U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(sixteenth.width, 2U)
  assert_eq(sixteenth.height, 4U)
  assert_eq(sixteenth.offset_x, 0)
  assert_eq(sixteenth.offset_y, 16)
  assert_eq(
    sprite_face_atlas_pixel(atlas, sixteenth.atlas_x, sixteenth.atlas_y),
    0xFF,
  )
}

///|
test "sprite face renders every pure legacy supplement arm" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(512U, Grayscale)
  for cp in 0x1CC1BU..<=0x1CC1EU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail(
        "expected horizontal line-composite glyph for U+\{cp.to_string(radix=16)}",
      )
    }
  }
  for cp in 0x1CC21U..<=0x1CC2FU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected separated quadrant glyph for U+\{cp.to_string(radix=16)}")
    }
  }
  for cp in 0x1CD00U..<=0x1CDE5U {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected octant glyph for U+\{cp.to_string(radix=16)}")
    }
  }
  for cp in 0x1CE16U..<=0x1CE19U {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail(
        "expected vertical line-composite glyph for U+\{cp.to_string(radix=16)}",
      )
    }
  }
  for cp in 0x1CE51U..<=0x1CE8FU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected separated sextant glyph for U+\{cp.to_string(radix=16)}")
    }
  }
  for cp in 0x1CE90U..<=0x1CEAFU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected sixteenth block glyph for U+\{cp.to_string(radix=16)}")
    }
  }
}

///|
test "sprite face renders legacy computing pure geometry" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(512U, Grayscale)

  let sextant = face.render_glyph(atlas, 0x1FB00U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard sextant.width > 0U && sextant.height > 0U else {
    fail("expected legacy sextant glyph")
  }
  assert_true(sprite_face_glyph_contains(atlas, sextant, 0xFF))

  let vertical_eighth = face.render_glyph(atlas, 0x1FB70U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard vertical_eighth.width > 0U && vertical_eighth.height > 0U else {
    fail("expected legacy vertical one-eighth glyph")
  }
  assert_true(sprite_face_glyph_contains(atlas, vertical_eighth, 0xFF))

  let horizontal_1358 = face.render_glyph(atlas, 0x1FB81U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard horizontal_1358.width > 0U && horizontal_1358.height > 0U else {
    fail("expected legacy horizontal one-eighth composite glyph")
  }
  assert_true(sprite_face_glyph_contains(atlas, horizontal_1358, 0xFF))

  let medium = face.render_glyph(atlas, 0x1FB90U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_true(sprite_face_glyph_contains(atlas, medium, 0x80))

  let empty = face.render_glyph(atlas, 0x1FB93U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(empty.width, 0U)
  assert_eq(empty.height, 0U)

  let checkerboard = face.render_glyph(atlas, 0x1FB95U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard checkerboard.width > 0U && checkerboard.height > 0U else {
    fail("expected checkerboard glyph")
  }
  assert_true(sprite_face_glyph_contains(atlas, checkerboard, 0xFF))

  let rows = face.render_glyph(atlas, 0x1FB97U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard rows.width > 0U && rows.height > 0U else {
    fail("expected legacy horizontal rows glyph")
  }

  let line = face.render_glyph(atlas, 0x1FBAFU, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard line.width > 0U && line.height > 0U else {
    fail("expected legacy mixed light/heavy line glyph")
  }

  let two_thirds = face.render_glyph(atlas, 0x1FBCEU, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard two_thirds.width > 0U && two_thirds.height > 0U else {
    fail("expected legacy two-thirds block glyph")
  }

  let centered = face.render_glyph(atlas, 0x1FBE4U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  guard centered.width > 0U && centered.height > 0U else {
    fail("expected legacy centered half block glyph")
  }
}

///|
test "sprite face renders every pure legacy computing arm" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(1024U, Grayscale)

  for cp in 0x1FB00U..<=0x1FB3BU {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected legacy sextant glyph for U+\{cp.to_string(radix=16)}")
    }
  }

  for cp in 0x1FB70U..<=0x1FB97U {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    if cp == 0x1FB93U {
      guard glyph.width == 0U && glyph.height == 0U else {
        fail("expected legacy U+1FB93 hole to remain empty")
      }
    } else {
      guard glyph.width > 0U && glyph.height > 0U else {
        fail("expected legacy block glyph for U+\{cp.to_string(radix=16)}")
      }
    }
  }

  let singletons : ReadOnlyArray[UInt32] = [
    0x1FBAFU, 0x1FBCEU, 0x1FBCFU, 0x1FBE4U, 0x1FBE5U, 0x1FBE6U, 0x1FBE7U,
  ]
  for cp in singletons {
    let glyph = face.render_glyph(atlas, cp, None) catch {
      AtlasFull => fail("unexpected atlas full")
    }
    guard glyph.width > 0U && glyph.height > 0U else {
      fail("expected legacy singleton glyph for U+\{cp.to_string(radix=16)}")
    }
  }
}

///|
test "sprite face renders braille empty full compact and wide patterns" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(128U, Grayscale)
  let empty = face.render_glyph(atlas, 0x2800U, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(empty.width, 0U)
  assert_eq(empty.height, 0U)

  let full = face.render_glyph(atlas, 0x28FFU, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(full.width, 6U)
  assert_eq(full.height, 14U)
  assert_eq(sprite_face_atlas_pixel(atlas, full.atlas_x, full.atlas_y), 0xFF)

  let wide = face.render_glyph(atlas, 0x28FFU, Some(2U)) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_true(wide.width > full.width)
  assert_eq(wide.height, full.height)

  // Compact layout adjustments
  let compact_face = @font.SpriteFace::new({
    ..sprite_face_test_metrics(),
    cell_width: 3U,
    cell_height: 11U,
  })
  let compact = compact_face.render_glyph(atlas, 0x28FFU, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_true(compact.width > 0U && compact.height > 0U)

  let uneven_face = @font.SpriteFace::new({
    ..sprite_face_test_metrics(),
    cell_width: 5U,
    cell_height: 14U,
  })
  let uneven = uneven_face.render_glyph(atlas, 0x28FFU, None) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_true(uneven.width > 0U && uneven.height > 0U)
}

///|
test "sprite face renders rect only special sprites" {
  let face = @font.SpriteFace::new(sprite_face_test_metrics())
  let atlas = @font.Atlas::new(256U, Grayscale)

  let underline = face.render_glyph(
    atlas,
    @font.Sprite::underline().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(underline.width, 8U)
  assert_eq(underline.height, 1U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, underline.atlas_x, underline.atlas_y),
    0xFF,
  )

  let underline_double = face.render_glyph(
    atlas,
    @font.Sprite::underline_double().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(underline_double.width, 8U)
  assert_eq(underline_double.height, 3U)
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_double.atlas_x,
      underline_double.atlas_y,
    ),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_double.atlas_x,
      underline_double.atlas_y + 1U,
    ),
    0x00,
  )
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_double.atlas_x,
      underline_double.atlas_y + 2U,
    ),
    0xFF,
  )

  let underline_dashed = face.render_glyph(
    atlas,
    @font.Sprite::underline_dashed().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(underline_dashed.width, 9U)
  assert_eq(underline_dashed.height, 1U)
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_dashed.atlas_x,
      underline_dashed.atlas_y,
    ),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_dashed.atlas_x + 3U,
      underline_dashed.atlas_y,
    ),
    0x00,
  )
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_dashed.atlas_x + 6U,
      underline_dashed.atlas_y,
    ),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      underline_dashed.atlas_x + 8U,
      underline_dashed.atlas_y,
    ),
    0xFF,
  )

  let strikethrough = face.render_glyph(
    atlas,
    @font.Sprite::strikethrough().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(strikethrough.width, 8U)
  assert_eq(strikethrough.height, 1U)

  let overline = face.render_glyph(
    atlas,
    @font.Sprite::overline().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(overline.width, 8U)
  assert_eq(overline.height, 1U)

  let cursor_rect = face.render_glyph(
    atlas,
    @font.Sprite::cursor_rect().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(cursor_rect.width, 8U)
  assert_eq(cursor_rect.height, 16U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, cursor_rect.atlas_x, cursor_rect.atlas_y),
    0xFF,
  )

  let cursor_hollow_rect = face.render_glyph(
    atlas,
    @font.Sprite::cursor_hollow_rect().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(cursor_hollow_rect.width, 8U)
  assert_eq(cursor_hollow_rect.height, 16U)
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      cursor_hollow_rect.atlas_x,
      cursor_hollow_rect.atlas_y,
    ),
    0xFF,
  )
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      cursor_hollow_rect.atlas_x + 1U,
      cursor_hollow_rect.atlas_y + 1U,
    ),
    0x00,
  )

  let cursor_bar = face.render_glyph(
    atlas,
    @font.Sprite::cursor_bar().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(cursor_bar.width, 1U)
  assert_eq(cursor_bar.height, 16U)
  assert_eq(
    sprite_face_atlas_pixel(atlas, cursor_bar.atlas_x, cursor_bar.atlas_y),
    0xFF,
  )

  let cursor_underline = face.render_glyph(
    atlas,
    @font.Sprite::cursor_underline().codepoint(),
    None,
  ) catch {
    AtlasFull => fail("unexpected atlas full")
  }
  assert_eq(cursor_underline.width, 8U)
  assert_eq(cursor_underline.height, 1U)
  assert_eq(
    sprite_face_atlas_pixel(
      atlas,
      cursor_underline.atlas_x,
      cursor_underline.atlas_y,
    ),
    0xFF,
  )
}

///|
test "full height cursor sprites respect cursor height metric" {
  let atlas = @font.Atlas::new(128U, Grayscale)
  let base = sprite_face_test_metrics()

  for pair in [(12U, 14), (16U, 16), (20U, 18)] {
    let (cursor_height, expected_offset_y) = pair
    let face = @font.SpriteFace::new({ ..base, cursor_height, })
    for
      cp in [
        @font.Sprite::cursor_bar().codepoint(),
        @font.Sprite::cursor_rect().codepoint(),
        @font.Sprite::cursor_hollow_rect().codepoint(),
      ] {
      let glyph = face.render_glyph(atlas, cp, None) catch {
        AtlasFull => fail("unexpected atlas full")
      }
      assert_eq(glyph.height, cursor_height)
      assert_eq(glyph.offset_y, expected_offset_y)
    }
  }
}
