///|
fn apply_one(
  metrics : @font.Metrics,
  key : @font.MetricKey,
  modifier : @font.Modifier,
) -> Unit {
  let set = @font.ModifierSet::new()
  set.set(key, modifier)
  metrics.apply(set)
}

///|
test "Metrics: apply modifiers" {
  let set = @font.ModifierSet::new()
  set.set(CellWidth, Percent(1.2))

  let metrics = @font.Metrics::new(cell_width=100U)
  metrics.apply(set)
  assert_eq(metrics.cell_width(), 120U)
}

///|
test "Metrics: adjust cell height smaller" {
  let set = @font.ModifierSet::new()
  set.set(CellHeight, Percent(0.75))

  let metrics = @font.Metrics::new(
    face_y=0.33,
    cell_baseline=50U,
    underline_position=55U,
    strikethrough_position=30U,
    overline_position=0,
    cell_height=100U,
    face_height=99.67,
    cursor_height=100U,
  )
  metrics.apply(set)
  assert_eq(metrics.face_y(), -12.67)
  assert_eq(metrics.cell_height(), 75U)
  assert_eq(metrics.cell_baseline(), 37U)
  assert_eq(metrics.underline_position(), 43U)
  assert_eq(metrics.strikethrough_position(), 18U)
  assert_eq(metrics.overline_position(), -12)
  assert_eq(metrics.cursor_height(), 100U)
}

///|
test "Metrics: adjust cell height larger" {
  let set = @font.ModifierSet::new()
  set.set(CellHeight, Percent(1.75))

  let metrics = @font.Metrics::new(
    face_y=0.33,
    cell_baseline=50U,
    underline_position=55U,
    strikethrough_position=30U,
    overline_position=0,
    cell_height=100U,
    face_height=99.67,
    cursor_height=100U,
  )
  metrics.apply(set)
  assert_eq(metrics.face_y(), 37.33)
  assert_eq(metrics.cell_height(), 175U)
  assert_eq(metrics.cell_baseline(), 87U)
  assert_eq(metrics.underline_position(), 93U)
  assert_eq(metrics.strikethrough_position(), 68U)
  assert_eq(metrics.overline_position(), 38)
  assert_eq(metrics.cursor_height(), 100U)
}

///|
test "Metrics: adjust cell height larger when face is low" {
  let set = @font.ModifierSet::new()
  set.set(CellHeight, Percent(1.75))

  let metrics = @font.Metrics::new(
    face_y=0.0,
    cell_baseline=50U,
    underline_position=55U,
    strikethrough_position=30U,
    overline_position=0,
    cell_height=100U,
    face_height=99.67,
    cursor_height=100U,
  )
  metrics.apply(set)
  assert_eq(metrics.face_y(), 38.0)
  assert_eq(metrics.cell_height(), 175U)
  assert_eq(metrics.cell_baseline(), 88U)
  assert_eq(metrics.underline_position(), 92U)
  assert_eq(metrics.strikethrough_position(), 67U)
  assert_eq(metrics.overline_position(), 37)
  assert_eq(metrics.cursor_height(), 100U)
}

///|
test "Metrics: adjust icon height by percentage" {
  let set = @font.ModifierSet::new()
  set.set(IconHeight, Percent(0.75))

  let metrics = @font.Metrics::new(
    icon_height=100.0,
    icon_height_single=80.0,
    face_height=100.0,
    face_y=1.0,
  )
  metrics.apply(set)
  assert_eq(metrics.icon_height(), 75.0)
  assert_eq(metrics.icon_height_single(), 60.0)
  assert_eq(metrics.face_height(), 100.0)
  assert_eq(metrics.face_y(), 1.0)
}

///|
test "Metrics: adjust icon height by absolute pixels" {
  let set = @font.ModifierSet::new()
  set.set(IconHeight, Absolute(-5))

  let metrics = @font.Metrics::new(
    icon_height=100.0,
    icon_height_single=80.0,
    face_height=100.0,
    face_y=1.0,
  )
  metrics.apply(set)
  assert_eq(metrics.icon_height(), 95.0)
  assert_eq(metrics.icon_height_single(), 75.0)
  assert_eq(metrics.face_height(), 100.0)
  assert_eq(metrics.face_y(), 1.0)
}

///|
test "Metrics: apply remaining modifiers" {
  let baseline = @font.Metrics::new(cell_baseline=10U)
  apply_one(baseline, CellBaseline, Absolute(5))
  assert_eq(baseline.cell_baseline(), 15U)

  let underline_position = @font.Metrics::new(underline_position=10U)
  apply_one(underline_position, UnderlinePosition, Absolute(5))
  assert_eq(underline_position.underline_position(), 15U)

  let underline_thickness = @font.Metrics::new(underline_thickness=10U)
  apply_one(underline_thickness, UnderlineThickness, Percent(1.5))
  assert_eq(underline_thickness.underline_thickness(), 15U)

  let strikethrough_position = @font.Metrics::new(strikethrough_position=10U)
  apply_one(strikethrough_position, StrikethroughPosition, Absolute(5))
  assert_eq(strikethrough_position.strikethrough_position(), 15U)

  let strikethrough_thickness = @font.Metrics::new(strikethrough_thickness=10U)
  apply_one(strikethrough_thickness, StrikethroughThickness, Percent(1.5))
  assert_eq(strikethrough_thickness.strikethrough_thickness(), 15U)

  let overline_position = @font.Metrics::new(overline_position=10)
  apply_one(overline_position, OverlinePosition, Absolute(-3))
  assert_eq(overline_position.overline_position(), 7)

  let overline_thickness = @font.Metrics::new(overline_thickness=10U)
  apply_one(overline_thickness, OverlineThickness, Absolute(5))
  assert_eq(overline_thickness.overline_thickness(), 15U)

  let box_thickness = @font.Metrics::new(box_thickness=10U)
  apply_one(box_thickness, BoxThickness, Absolute(5))
  assert_eq(box_thickness.box_thickness(), 15U)

  let cursor_thickness = @font.Metrics::new(cursor_thickness=10U)
  apply_one(cursor_thickness, CursorThickness, Absolute(5))
  assert_eq(cursor_thickness.cursor_thickness(), 15U)

  let cursor_height = @font.Metrics::new(cursor_height=10U)
  apply_one(cursor_height, CursorHeight, Absolute(5))
  assert_eq(cursor_height.cursor_height(), 15U)

  let icon_height_single = @font.Metrics::new(icon_height_single=10.0)
  apply_one(icon_height_single, IconHeightSingle, Absolute(5))
  assert_eq(icon_height_single.icon_height_single(), 15.0)

  let face_width = @font.Metrics::new(face_width=10.0)
  apply_one(face_width, FaceWidth, Absolute(5))
  assert_eq(face_width.face_width(), 15.0)

  let face_height = @font.Metrics::new(face_height=10.0)
  apply_one(face_height, FaceHeight, Absolute(5))
  assert_eq(face_height.face_height(), 15.0)

  let face_y = @font.Metrics::new(face_y=10.0)
  apply_one(face_y, FaceY, Percent(1.5))
  assert_eq(face_y.face_y(), 15.0)
}

///|
test "Metrics: getters expose all values" {
  let metrics = @font.Metrics::new(
    cell_width=2U,
    cell_height=3U,
    cell_baseline=4U,
    underline_position=5U,
    underline_thickness=6U,
    strikethrough_position=7U,
    strikethrough_thickness=8U,
    overline_position=-9,
    overline_thickness=10U,
    box_thickness=11U,
    cursor_thickness=12U,
    cursor_height=13U,
    icon_height=14.0,
    icon_height_single=15.0,
    face_width=16.0,
    face_height=17.0,
    face_y=18.0,
  )
  assert_eq(metrics.cell_width(), 2U)
  assert_eq(metrics.cell_height(), 3U)
  assert_eq(metrics.cell_baseline(), 4U)
  assert_eq(metrics.underline_position(), 5U)
  assert_eq(metrics.underline_thickness(), 6U)
  assert_eq(metrics.strikethrough_position(), 7U)
  assert_eq(metrics.strikethrough_thickness(), 8U)
  assert_eq(metrics.overline_position(), -9)
  assert_eq(metrics.overline_thickness(), 10U)
  assert_eq(metrics.box_thickness(), 11U)
  assert_eq(metrics.cursor_thickness(), 12U)
  assert_eq(metrics.cursor_height(), 13U)
  assert_eq(metrics.icon_height(), 14.0)
  assert_eq(metrics.icon_height_single(), 15.0)
  assert_eq(metrics.face_width(), 16.0)
  assert_eq(metrics.face_height(), 17.0)
  assert_eq(metrics.face_y(), 18.0)
}

///|
fn apply_uint_via_metrics(value : UInt32, modifier : @font.Modifier) -> UInt32 {
  let metrics = @font.Metrics::new(cell_baseline=value)
  apply_one(metrics, CellBaseline, modifier)
  metrics.cell_baseline()
}

///|
fn apply_int_via_metrics(value : Int32, modifier : @font.Modifier) -> Int32 {
  let metrics = @font.Metrics::new(overline_position=value)
  apply_one(metrics, OverlinePosition, modifier)
  metrics.overline_position()
}

///|
fn apply_double_via_metrics(
  value : Double,
  modifier : @font.Modifier,
) -> Double {
  let metrics = @font.Metrics::new(face_y=value)
  apply_one(metrics, FaceY, modifier)
  metrics.face_y()
}

///|
test "Modifier: application and clamps via Metrics::apply" {
  assert_eq(apply_uint_via_metrics(100U, Percent(0.8)), 80U)
  assert_eq(apply_uint_via_metrics(100U, Percent(1.8)), 180U)
  assert_eq(apply_int_via_metrics(10, Percent(0.5)), 5)
  assert_eq(apply_uint_via_metrics(100U, Absolute(-100)), 0U)
  assert_eq(apply_uint_via_metrics(100U, Absolute(-120)), 0U)
  assert_eq(apply_uint_via_metrics(100U, Absolute(100)), 200U)
  assert_eq(apply_uint_via_metrics(4294967290U, Absolute(10)), 4294967295U)
  assert_eq(apply_int_via_metrics(3, Absolute(-5)), -2)
  assert_eq(apply_int_via_metrics(-2147483648, Absolute(-1)), -2147483648)
  assert_eq(apply_int_via_metrics(2147483647, Absolute(1)), 2147483647)
  assert_eq(apply_double_via_metrics(3.0, Percent(-1.0)), 0.0)
}
