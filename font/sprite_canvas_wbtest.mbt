///|
test "sprite box rect normalizes endpoints" {
  let box : SpriteBox[Int32] = { p0: { x: 5, y: 2, }, p1: { x: 1, y: 9, }, }
  let expected : SpriteRect[Int32] = { x: 1, y: 2, width: 4, height: 7, }
  guard box.rect() == expected else {
    fail("expected normalized sprite rectangle")
  }
}

///|
test "sprite canvas clear clipping regions" {
  let canvas = SpriteCanvas::new(
    width=3U,
    height=2U,
    padding_x=1U,
    padding_y=1U,
  )
  canvas.data.fill(5)
  canvas.clip_top = 1U
  canvas.clip_left = 1U
  canvas.clip_right = 1U
  canvas.clip_bottom = 1U
  canvas.clear_clipping_regions()
  for y in 0..<canvas.height.reinterpret_as_int() {
    for x in 0..<canvas.width.reinterpret_as_int() {
      let value = canvas.data[y * canvas.width.reinterpret_as_int() + x]
      if x > 0 &&
        x < canvas.width.reinterpret_as_int() - 1 &&
        y > 0 &&
        y < canvas.height.reinterpret_as_int() - 1 {
        assert_eq(value, 5)
      } else {
        assert_eq(value, 0)
      }
    }
  }
}

///|
test "sprite canvas flip horizontal" {
  let canvas = SpriteCanvas::new(width=3U, height=2U)
  for i, v in ([1, 2, 3, 4, 5, 6] : Array[Byte]) {
    canvas.data[i] = v
  }
  canvas.clip_left = 1U
  canvas.clip_right = 2U
  canvas.flip_horizontal()
  guard canvas.data == [3, 2, 1, 6, 5, 4] else {
    fail("expected horizontally flipped alpha data")
  }
  assert_eq(canvas.clip_left, 2U)
  assert_eq(canvas.clip_right, 1U)
}

///|
test "sprite canvas flip vertical" {
  let canvas = SpriteCanvas::new(width=2U, height=3U)
  for i, v in ([1, 2, 3, 4, 5, 6] : Array[Byte]) {
    canvas.data[i] = v
  }
  canvas.clip_top = 1U
  canvas.clip_bottom = 2U
  canvas.flip_vertical()
  guard canvas.data == [5, 6, 3, 4, 1, 2] else {
    fail("expected vertically flipped alpha data")
  }
  assert_eq(canvas.clip_top, 2U)
  assert_eq(canvas.clip_bottom, 1U)
}
