///|
fn sprite_face_wb_metrics() -> Metrics {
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
test "box draw thickness height matches upstream" {
  assert_eq(ThicknessLight.height(4U), 4U)
  assert_eq(ThicknessHeavy.height(4U), 8U)
}

///|
test "special draw saturating add matches zig saturating arithmetic" {
  assert_eq(saturating_add_uint(1U, 2U), 3U)
  assert_eq(saturating_add_uint(0xFFFFFFFFU, 1U), 0xFFFFFFFFU)
}

///|
test "panic horizontal box dash rejects unsupported count" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  dash_horizontal(
    metrics,
    canvas,
    1U,
    ThicknessLight.height(metrics.box_thickness),
    ThicknessLight.height(metrics.box_thickness),
  )
}

///|
test "panic vertical box dash rejects unsupported count" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  dash_vertical(
    metrics,
    canvas,
    5U,
    ThicknessLight.height(metrics.box_thickness),
    ThicknessLight.height(metrics.box_thickness),
  )
}

///|
test "panic box draw rejects deferred arc and diagonal range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw2500_257f(
    0x256DU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic box draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw2500_257f(
    0x24FFU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic horizontal legacy line composite rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1cc1b_1cc1e(
    0x1CC1AU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic vertical legacy line composite rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1ce16_1ce19(
    0x1CE1AU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic sixteenth block draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1ce90_1ceaf(
    0x1CE8FU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic octant draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1cd00_1cde5(
    0x1CCFFU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic block draw rejects codepoint outside block range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw2580_259f(
    0x257FU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic legacy sextant draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1fb00_1fb3b(
    0x1FB3CU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic vertical one-eighth draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1fb70_1fb75(
    0x1FB6FU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic horizontal one-eighth draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1fb76_1fb7b(
    0x1FB74U,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic legacy block draw rejects codepoint outside range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1fb7c_1fb97(
    0x1FB98U,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic legacy circle block draw rejects deferred arm" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw1fbe0_1fbef(
    0x1FBE0U,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic braille draw rejects codepoint below range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw2800_28ff(
    0x27FFU,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}

///|
test "panic braille draw rejects codepoint above range" {
  let metrics = sprite_face_wb_metrics()
  let canvas = SpriteCanvas::new(
    metrics.cell_width,
    metrics.cell_height,
    0U,
    0U,
  )
  draw2800_28ff(
    0x2900U,
    canvas,
    metrics.cell_width,
    metrics.cell_height,
    metrics,
  )
}
