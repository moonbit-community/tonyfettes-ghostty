///|
test "kitty graphics wb/skips placements whose backing image is missing" {
  let state = State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let grid = scrollback.active_grid()
  state.placements = [
    {
      image_id: 9U,
      placement_id: 1U,
      external: true,
      location: Pin(sample_kitty_pin(scrollback)),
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
test "kitty graphics wb/rect guards impossible zero-row state" {
  let scrollback = @screen.PageList::new(24, 80, 0)
  let grid = @screen.ScreenGridState::from_shared_storage(
    0,
    1,
    [],
    [],
    [],
    @screen.StyleTable::new(),
    @screen.HyperlinkTable::new(),
    @screen.GraphemeTable::new(),
  )

  let placement : Placement = {
    screen: Primary,
    metrics: fn() {
      ScreenMetrics::new(grid~, scrollback~, width_px=0U, height_px=0U)
    },
    image_snapshot: {
      id: 1U,
      number: 0U,
      width: 1U,
      height: 1U,
      format: Rgb,
      compression: None,
      data: b"\x00\x00\x00",
      implicit_id: false,
      transmit_seq: 0UL,
    },
    placement: {
      image_id: 1U,
      placement_id: 1U,
      external: true,
      location: Pin(sample_kitty_pin(scrollback)),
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
  }

  guard placement.rect() is None else {
    fail("expected zero-row synthetic state to trip the total-row guard")
  }
}
