///|
test "kitty graphics wb/skips placements whose backing image is missing" {
  let state = State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let grid = scrollback.active_grid()
  let pin = scrollback.pin(grid, Active(@screen.Coordinate::new(0, 0))).unwrap()
  state.placements = [
    {
      image_id: 9U,
      placement_id: 1U,
      external: true,
      location: Pin(pin),
      x_offset: 0U,
      y_offset: 0U,
      source_x: 0U,
      source_y: 0U,
      source_width: 0U,
      source_height: 0U,
      columns: 1U,
      rows: 1U,
      z: 0,
    },
  ]

  let graphics = state.view(screen=Primary, metrics=fn() {
    ScreenMetrics::new(grid~, scrollback~, width_px=0U, height_px=0U)
  })
  guard !(graphics.placement_iterator().next() is Some(_)) else {
    fail("expected missing-image placements to be skipped")
  }
}

///|
test "kitty graphics wb/add_image enforces cumulative storage limit by evicting oldest" {
  let state = State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let grid = scrollback.active_grid()
  let img1 : Image = {
    id: 1U,
    number: 0U,
    width: 1U,
    height: 1U,
    format: Rgba,
    compression: None,
    data: Bytes::make(60, b'\x01'),
    implicit_id: false,
    transmit_seq: 1UL,
  }
  let img2 : Image = {
    id: 2U,
    number: 0U,
    width: 1U,
    height: 1U,
    format: Rgba,
    compression: None,
    data: Bytes::make(60, b'\x02'),
    implicit_id: false,
    transmit_seq: 2UL,
  }
  state.add_image(scrollback, img1, limit=100UL)
  let pin = scrollback.pin(grid, Active(@screen.Coordinate::new(0, 0))).unwrap()
  ignore(
    state.add_placement(scrollback, 1U, 1U, Pin(pin), KittyImageDisplay::new()),
  )
  assert_eq(state.total_bytes, 60UL)
  assert_eq(state.placements.length(), 1)

  // Adding 60B with 100B budget evicts oldest image 1 and its placement.
  state.add_image(scrollback, img2, limit=100UL)
  assert_eq(state.total_bytes, 60UL)
  assert_eq(state.image_by_id(1U), None)
  guard state.image_by_id(2U) is Some(_) && state.placements.length() == 0 else {
    fail(
      "expected eviction of image 1 and its placements to keep budget <= 100",
    )
  }
  // Evicted ID 1 is immediately reusable by allocate_explicit_image_id.
  assert_eq(state.allocate_explicit_image_id(), 1U)

  // Mixed-placement priority: older placed image is preserved over newer unplaced image.
  let mixed = State::new()
  let mixed_scrollback = @screen.PageList::new(24, 80, 0)
  let mixed_grid = mixed_scrollback.active_grid()
  let placed_old : Image = {
    id: 10U,
    number: 0U,
    width: 1U,
    height: 1U,
    format: Rgba,
    compression: None,
    data: Bytes::make(50, b'\x0A'),
    implicit_id: false,
    transmit_seq: 1UL,
  }
  let unplaced_new : Image = {
    id: 11U,
    number: 0U,
    width: 1U,
    height: 1U,
    format: Rgba,
    compression: None,
    data: Bytes::make(50, b'\x0B'),
    implicit_id: false,
    transmit_seq: 2UL,
  }
  let incoming : Image = {
    id: 12U,
    number: 0U,
    width: 1U,
    height: 1U,
    format: Rgba,
    compression: None,
    data: Bytes::make(50, b'\x0C'),
    implicit_id: false,
    transmit_seq: 3UL,
  }
  mixed.add_image(mixed_scrollback, placed_old, limit=100UL)
  let mixed_pin = mixed_scrollback
    .pin(mixed_grid, Active(@screen.Coordinate::new(0, 0)))
    .unwrap()
  ignore(
    mixed.add_placement(
      mixed_scrollback,
      10U,
      1U,
      Pin(mixed_pin),
      KittyImageDisplay::new(),
    ),
  )
  mixed.add_image(mixed_scrollback, unplaced_new, limit=100UL)
  mixed.add_image(mixed_scrollback, incoming, limit=100UL)
  guard mixed.image_by_id(10U) is Some(_) &&
    mixed.image_by_id(11U) is None &&
    mixed.image_by_id(12U) is Some(_) &&
    mixed.placements.length() == 1 else {
    fail("expected unplaced image 11 to be evicted before placed image 10")
  }
}
