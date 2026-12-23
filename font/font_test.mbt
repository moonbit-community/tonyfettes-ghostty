///|
test "glyph getters" {
  let glyph = @font.Glyph::new(
    width=10U,
    height=11U,
    offset_x=-1,
    offset_y=2,
    atlas_x=30U,
    atlas_y=40U,
  )
  assert_eq(glyph.width(), 10U)
  assert_eq(glyph.height(), 11U)
  assert_eq(glyph.offset_x(), -1)
  assert_eq(glyph.offset_y(), 2)
  assert_eq(glyph.atlas_x(), 30U)
  assert_eq(glyph.atlas_y(), 40U)
}

///|
test "face metrics estimates and calc" {
  let face = @font.FaceMetrics::new(
    px_per_em=16.0,
    cell_width=8.4,
    ascent=12.0,
    descent=-4.0,
    line_gap=2.0,
  )
  assert_eq(face.line_height(), 18.0)
  assert_eq(face.cap_height(), 9.0)
  assert_eq(face.ex_height(), 6.75)
  assert_eq(face.ascii_height(), 13.5)
  assert_eq(face.ic_width(), 13.5)
  assert_eq(face.underline_thickness(), 1.0125)
  assert_eq(face.strikethrough_thickness(), 1.0125)
  assert_eq(face.underline_position(), -1.0125)
  assert_eq(face.strikethrough_position(), 3.88125)

  let metrics = @font.Metrics::calc(face)
  assert_eq(metrics.cell_width(), 8U)
  assert_eq(metrics.cell_height(), 18U)
  assert_eq(metrics.cell_baseline(), 5U)
  assert_eq(metrics.underline_thickness(), 2U)
  assert_eq(metrics.strikethrough_thickness(), 2U)
  assert_eq(metrics.cursor_thickness(), 1U)
  assert_eq(metrics.cursor_height(), 18U)
  assert_eq(metrics.face_width(), 8.4)
  assert_eq(metrics.face_height(), 18.0)
}

///|
test "face metrics explicit values override estimates" {
  let face = @font.FaceMetrics::new(
    px_per_em=16.0,
    cell_width=8.0,
    ascent=12.0,
    descent=-4.0,
    line_gap=2.0,
    underline_position=-2.0,
    underline_thickness=3.0,
    strikethrough_position=5.0,
    strikethrough_thickness=4.0,
    cap_height=10.0,
    ex_height=6.0,
    ascii_height=14.0,
    ic_width=15.0,
  )
  assert_eq(face.cap_height(), 10.0)
  assert_eq(face.ex_height(), 6.0)
  assert_eq(face.ascii_height(), 14.0)
  assert_eq(face.ic_width(), 15.0)
  assert_eq(face.underline_thickness(), 3.0)
  assert_eq(face.strikethrough_thickness(), 4.0)
  assert_eq(face.underline_position(), -2.0)
  assert_eq(face.strikethrough_position(), 5.0)
}

///|
test "face metrics ic width estimate is capped by double cell width" {
  let face = @font.FaceMetrics::new(
    px_per_em=20.0,
    cell_width=4.0,
    ascent=20.0,
    descent=-5.0,
    line_gap=0.0,
  )
  assert_eq(face.ic_width(), 8.0)
}

///|
test "metric modifier parse" {
  guard @font.Modifier::parse("100") == Absolute(100) else {
    fail("expected absolute modifier")
  }
  guard @font.Modifier::parse("-100") == Absolute(-100) else {
    fail("expected negative absolute modifier")
  }
  guard @font.Modifier::parse("20%") == Percent(1.2) else {
    fail("expected positive percent modifier")
  }
  guard @font.Modifier::parse("-20%") == Percent(0.8) else {
    fail("expected negative percent modifier")
  }
  guard @font.Modifier::parse("-120%") == Percent(0.0) else {
    fail("expected percent lower bound clamp")
  }
  try @font.Modifier::parse("") catch {
    InvalidFormat => ()
  } noraise {
    _ => fail("expected empty metric modifier to be invalid")
  }
  try @font.Modifier::parse("%") catch {
    InvalidFormat => ()
  } noraise {
    _ => fail("expected missing percent value to be invalid")
  }
  try @font.Modifier::parse("abc%") catch {
    InvalidFormat => ()
  } noraise {
    _ => fail("expected invalid percent value to be invalid")
  }
  try @font.Modifier::parse("abc") catch {
    InvalidFormat => ()
  } noraise {
    _ => fail("expected invalid absolute value to be invalid")
  }
}

///|
test "metric modifier set lookup" {
  let set = @font.ModifierSet::new()
  guard set.get(CellWidth) == None else {
    fail("expected empty modifier set lookup")
  }
  set.set(CellWidth, Percent(1.2))
  guard set.get(CellWidth) == Some(Percent(1.2)) else {
    fail("expected modifier set lookup")
  }
}

///|
test "font variation id from_bytes and bytes" {
  guard @font.FontVariationId::from_bytes(b"wght".exact_view()) is Some(id) else {
    fail("expected valid variation id")
  }
  assert_eq(id.bytes(), b"wght")
  assert_eq(@font.FontVariationId::from_bytes(b"wgh".exact_view()), None)
  assert_eq(@font.FontVariationId::from_bytes(b"wghtx".exact_view()), None)
}

///|
fn must_variation_id(raw : Bytes) -> @font.FontVariationId {
  match @font.FontVariationId::from_bytes(raw.exact_view()) {
    Some(id) => id
    None => abort("invalid test variation id")
  }
}

///|
fn must_entry(
  start : UInt32,
  end : UInt32,
  descriptor : @font.Descriptor,
) -> @font.CodepointMapEntry raise {
  @font.CodepointMapEntry::new(start~, end~, descriptor~)
}

///|
test "descriptor hash and variation copy" {
  let wght = must_variation_id(b"wght")
  let slnt = must_variation_id(b"slnt")
  let variation = @font.FontVariation::new(id=wght, value=700.5)
  let variations = [variation]
  let descriptor = @font.Descriptor::new(
    family="A",
    style="Regular",
    codepoint=65U,
    size=12.0,
    bold=true,
    variations~,
  )
  variations.push(@font.FontVariation::new(id=slnt, value=-5.0))

  guard descriptor.family() == Some("A") else {
    fail("expected descriptor family")
  }
  guard descriptor.style() == Some("Regular") else {
    fail("expected descriptor style")
  }
  assert_eq(descriptor.codepoint(), 65U)
  assert_eq(descriptor.size(), 12.0)
  assert_eq(descriptor.bold(), true)
  assert_eq(descriptor.italic(), false)
  assert_eq(descriptor.monospace(), false)
  assert_eq(descriptor.variations().length(), 1)
  guard Hash::hash(descriptor) != 0 else {
    fail("descriptor hash should include populated fields")
  }
  let other = @font.Descriptor::new(family="B")
  guard Hash::hash(descriptor) != Hash::hash(other) else {
    fail("descriptor family names should affect hash")
  }

  let fractional = @font.Descriptor::new(
    family="A",
    style="Regular",
    codepoint=65U,
    size=12.0,
    bold=true,
    variations=[@font.FontVariation::new(id=wght, value=700.6)],
  )
  guard Hash::hash(descriptor) == Hash::hash(fractional) else {
    fail("descriptor variation hash follows upstream integer truncation")
  }
}

///|
test "codepoint map lookup priority and hash" {
  try
    ignore(
      @font.CodepointMapEntry::new(
        start=5U,
        end=2U,
        descriptor=@font.Descriptor::new(),
      ),
    )
  catch {
    InvalidRange(start=5U, end=2U) => ()
    err => fail("unexpected error: \{err}")
  } noraise {
    _ => fail("expected invalid range error")
  }
  let map = @font.CodepointMap::new()
  guard map.get(1U) == None else { fail("expected empty map miss") }
  map.add(must_entry(1U, 1U, @font.Descriptor::new(family="A")))
  guard map.get(1U) is Some(first) && first.family() == Some("A") else {
    fail("expected exact range lookup")
  }

  map.add(must_entry(1U, 2U, @font.Descriptor::new(family="B")))
  guard map.get(1U) is Some(priority) && priority.family() == Some("B") else {
    fail("expected later entry to take priority")
  }
  guard map.get(0U) == None else { fail("expected low miss") }
  guard map.get(3U) == None else { fail("expected high miss") }

  map.add(must_entry(3U, 4U, @font.Descriptor::new(family="C")))
  map.add(must_entry(5U, 6U, @font.Descriptor::new(family="D")))
  guard map.get(3U) is Some(c) && c.family() == Some("C") else {
    fail("expected independent later range")
  }
  guard map.get(1U) is Some(b) && b.family() == Some("B") else {
    fail("expected prior priority range to remain")
  }

  let same = @font.CodepointMap::new()
  same.add(must_entry(1U, 1U, @font.Descriptor::new(family="A")))
  same.add(must_entry(1U, 2U, @font.Descriptor::new(family="B")))
  same.add(must_entry(3U, 4U, @font.Descriptor::new(family="C")))
  same.add(must_entry(5U, 6U, @font.Descriptor::new(family="D")))
  assert_eq(Hash::hash(map), Hash::hash(same))
  let different = @font.CodepointMap::new()
  different.add(must_entry(1U, 1U, @font.Descriptor::new(family="A")))
  guard Hash::hash(map) != Hash::hash(different) else {
    fail("codepoint map hash should include all entries")
  }
}

///|
test "codepoint map owns immutable descriptor variations" {
  let wght = must_variation_id(b"wght")
  let slnt = must_variation_id(b"slnt")
  let variation = @font.FontVariation::new(id=wght, value=700.5)
  let variations = [variation]
  let map = @font.CodepointMap::new()
  map.add(must_entry(1U, 1U, @font.Descriptor::new(variations~)))
  let original_hash = Hash::hash(map)

  variations[0] = @font.FontVariation::new(id=slnt, value=-5.0)
  variations.push(variation)

  guard map.get(1U) is Some(stored) else { fail("expected stored descriptor") }
  assert_eq(stored.variations().length(), 1)
  assert_eq(stored.variations()[0], variation)
  assert_eq(Hash::hash(map), original_hash)
}
