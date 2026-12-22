///|
test "atlas fit raises y across skyline nodes" {
  let atlas = Atlas::new(10U, Grayscale)
  atlas.nodes.clear()
  atlas.nodes.push({ x: 1U, y: 1U, width: 2U, })
  atlas.nodes.push({ x: 3U, y: 5U, width: 4U, })
  let reg = atlas.reserve(width=4U, height=1U)
  guard reg.x == 1U && reg.y == 5U else {
    fail("expected fit to raise y to the taller skyline node")
  }
}

///|
test "atlas clear resets internal skyline nodes" {
  let atlas = Atlas::new(4U, Grayscale)
  ignore(atlas.reserve(width=2U, height=2U))
  atlas.clear()
  guard atlas.nodes == [{ x: 1U, y: 1U, width: 2U, }] else {
    fail("expected initial node after clear")
  }
}
