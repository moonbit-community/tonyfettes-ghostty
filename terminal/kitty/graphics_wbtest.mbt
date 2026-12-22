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
