///|
test "atlas format depth" {
  assert_eq(@font.AtlasFormat::Grayscale.depth(), 1)
  assert_eq(@font.AtlasFormat::Bgr.depth(), 3)
  assert_eq(@font.AtlasFormat::Bgra.depth(), 4)
}

///|
test "atlas reserve empty region" {
  let atlas = @font.Atlas::new(4U, Grayscale)
  let modified = atlas.modified()
  let region = atlas.reserve(width=0U, height=0U)
  assert_eq(region, @font.AtlasRegion::new(x=0U, y=0U, width=0U, height=0U))
  assert_eq(atlas.modified(), modified)
}

///|
test "atlas exact fit" {
  let atlas = @font.Atlas::new(34U, Grayscale)
  let modified = atlas.modified()
  ignore(atlas.reserve(width=32U, height=32U))
  assert_eq(atlas.modified(), modified)
  try atlas.reserve(width=1U, height=1U) catch {
    AtlasFull => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected full atlas")
  }
}

///|
test "atlas does not fit due to border" {
  let atlas = @font.Atlas::new(32U, Grayscale)
  try atlas.reserve(width=32U, height=32U) catch {
    AtlasFull => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected border to make atlas full")
  }
}

///|
test "atlas fits multiple regions" {
  let atlas = @font.Atlas::new(32U, Grayscale)
  ignore(atlas.reserve(width=15U, height=30U))
  ignore(atlas.reserve(width=15U, height=30U))
  try atlas.reserve(width=1U, height=1U) catch {
    AtlasFull => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected full atlas")
  }
}

///|
test "atlas writes data" {
  let atlas = @font.Atlas::new(32U, Grayscale)
  let reg = atlas.reserve(width=2U, height=2U)
  let old = atlas.modified()
  atlas.set(reg, [1, 2, 3, 4])
  guard atlas.modified() > old else {
    fail("expected atlas modification counter to increase")
  }
  let data = atlas.data()
  assert_eq(data[33], 1)
  assert_eq(data[34], 2)
  assert_eq(data[65], 3)
  assert_eq(data[66], 4)
}

///|
test "atlas writes data from larger source" {
  let atlas = @font.Atlas::new(32U, Grayscale)
  let reg = atlas.reserve(width=2U, height=2U)
  let old = atlas.modified()
  atlas.set_from_larger(
    reg,
    [8, 8, 8, 8, 8, 8, 8, 1, 2, 8, 8, 8, 3, 4, 8, 8, 8, 8, 8, 8],
    src_width=5U,
    src_x=2U,
    src_y=1U,
  )
  guard atlas.modified() > old else {
    fail("expected atlas modification counter to increase")
  }
  let data = atlas.data()
  assert_eq(data[33], 1)
  assert_eq(data[34], 2)
  assert_eq(data[65], 3)
  assert_eq(data[66], 4)
  guard !data.contains(8) else {
    fail("larger-source padding should not be copied")
  }
}

///|
test "atlas grow" {
  let atlas = @font.Atlas::new(4U, Grayscale)
  let reg = atlas.reserve(width=2U, height=2U)
  try atlas.reserve(width=1U, height=1U) catch {
    AtlasFull => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected full atlas")
  }
  atlas.set(reg, [1, 2, 3, 4])
  let before = atlas.data()
  assert_eq(before[5], 1)
  assert_eq(before[6], 2)
  assert_eq(before[9], 3)
  assert_eq(before[10], 4)
  let old_modified = atlas.modified()
  let old_resized = atlas.resized()
  atlas.grow(atlas.size() + 1U)
  guard atlas.modified() > old_modified else {
    fail("expected grow to modify atlas")
  }
  guard atlas.resized() > old_resized else {
    fail("expected grow to resize atlas")
  }
  ignore(atlas.reserve(width=1U, height=1U))
  let after = atlas.data()
  assert_eq(after[atlas.size().reinterpret_as_int() + 1], 1)
  assert_eq(after[atlas.size().reinterpret_as_int() + 2], 2)
  assert_eq(after[(atlas.size() * 2U).reinterpret_as_int() + 1], 3)
  assert_eq(after[(atlas.size() * 2U).reinterpret_as_int() + 2], 4)
}

///|
test "atlas grow same size is no-op" {
  let atlas = @font.Atlas::new(4U, Grayscale)
  let modified = atlas.modified()
  let resized = atlas.resized()
  atlas.grow(atlas.size())
  assert_eq(atlas.modified(), modified)
  assert_eq(atlas.resized(), resized)
}

///|
test "atlas writes BGR data" {
  let atlas = @font.Atlas::new(32U, Bgr)
  let reg = atlas.reserve(width=1U, height=2U)
  atlas.set(reg, [1, 2, 3, 4, 5, 6])
  let depth = atlas.format().depth().to_uint().reinterpret_as_int()
  let data = atlas.data()
  assert_eq(data[33 * depth], 1)
  assert_eq(data[33 * depth + 1], 2)
  assert_eq(data[33 * depth + 2], 3)
  assert_eq(data[65 * depth], 4)
  assert_eq(data[65 * depth + 1], 5)
  assert_eq(data[65 * depth + 2], 6)
}

///|
test "atlas grow BGR" {
  let atlas = @font.Atlas::new(4U, Bgr)
  let reg = atlas.reserve(width=2U, height=2U)
  try atlas.reserve(width=1U, height=1U) catch {
    AtlasFull => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected full atlas")
  }
  atlas.set(reg, [10, 11, 12, 13, 14, 15, 20, 21, 22, 23, 24, 25])
  let depth = atlas.format().depth().to_uint().reinterpret_as_int()
  let mut tl = (atlas.size() * depth.reinterpret_as_uint()).reinterpret_as_int() +
    depth
  let before = atlas.data()
  assert_eq(before[tl], 10)
  assert_eq(before[tl + 1], 11)
  assert_eq(before[tl + 2], 12)
  assert_eq(before[tl + 3], 13)
  assert_eq(before[tl + 4], 14)
  assert_eq(before[tl + 5], 15)
  assert_eq(before[tl + 6], 0)
  tl += (atlas.size() * depth.reinterpret_as_uint()).reinterpret_as_int()
  assert_eq(before[tl], 20)
  assert_eq(before[tl + 1], 21)
  assert_eq(before[tl + 2], 22)
  assert_eq(before[tl + 3], 23)
  assert_eq(before[tl + 4], 24)
  assert_eq(before[tl + 5], 25)
  assert_eq(before[tl + 6], 0)

  atlas.grow(atlas.size() + 1U)
  let after = atlas.data()
  tl = (atlas.size() * depth.reinterpret_as_uint()).reinterpret_as_int() + depth
  assert_eq(after[tl], 10)
  assert_eq(after[tl + 1], 11)
  assert_eq(after[tl + 2], 12)
  assert_eq(after[tl + 3], 13)
  assert_eq(after[tl + 4], 14)
  assert_eq(after[tl + 5], 15)
  assert_eq(after[tl + 6], 0)
  tl += (atlas.size() * depth.reinterpret_as_uint()).reinterpret_as_int()
  assert_eq(after[tl], 20)
  assert_eq(after[tl + 1], 21)
  assert_eq(after[tl + 2], 22)
  assert_eq(after[tl + 3], 23)
  assert_eq(after[tl + 4], 24)
  assert_eq(after[tl + 5], 25)
  assert_eq(after[tl + 6], 0)
  ignore(atlas.reserve(width=1U, height=3U))
  ignore(atlas.reserve(width=2U, height=1U))
  try atlas.reserve(width=1U, height=1U) catch {
    AtlasFull => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected full atlas")
  }
}

///|
test "atlas clear resets data and space" {
  let atlas = @font.Atlas::new(4U, Grayscale)
  let reg = atlas.reserve(width=2U, height=2U)
  atlas.set(reg, [1, 2, 3, 4])
  let old = atlas.modified()
  atlas.clear()
  guard atlas.modified() > old else { fail("expected clear to modify atlas") }
  let data = atlas.data()
  guard !data.contains(1) &&
    !data.contains(2) &&
    !data.contains(3) &&
    !data.contains(4) else {
    fail("expected clear to zero data")
  }
  let next = atlas.reserve(width=2U, height=2U)
  assert_eq(next, @font.AtlasRegion::new(x=1U, y=1U, width=2U, height=2U))
}

///|
test "atlas set rejects out-of-bounds region" {
  let atlas = @font.Atlas::new(4U, Grayscale)
  try
    atlas.set(@font.AtlasRegion::new(x=3U, y=1U, width=1U, height=1U), [1])
  catch {
    RegionOutOfBounds => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected RegionOutOfBounds")
  }
}

///|
test "atlas grow cannot shrink" {
  let atlas = @font.Atlas::new(4U, Grayscale)
  try atlas.grow(3U) catch {
    CannotShrink(current=4U, requested=3U) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected CannotShrink")
  }
}
