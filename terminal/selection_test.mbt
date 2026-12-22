///|
test "selection/preserves endpoints and rectangle flag" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=8, rows=4, cell_width_px=0U, cell_height_px=0U)
  stream.next_slice(b"abcd\r\nefgh")

  let start = terminal.pin(Active(@screen.Coordinate::new(1, 0U))).unwrap()
  let end_ = terminal.pin(Active(@screen.Coordinate::new(2, 1U))).unwrap()
  let selection = @terminal.Selection::new(start, end_, true)

  guard terminal.point_from_pin(selection.start(), Active) ==
    Some(@screen.Coordinate::new(1, 0U)) else {
    fail("expected selection start to be preserved")
  }
  guard terminal.point_from_pin(selection.end(), Active) ==
    Some(@screen.Coordinate::new(2, 1U)) else {
    fail("expected selection end to be preserved")
  }
  guard selection.rectangle() else {
    fail("expected selection rectangle flag to be preserved")
  }
  terminal.untrack_selection(selection)
}

///|
test "selection/untrack invalidates public pin handle" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"abc")

  let pin = terminal.pin(Active(@screen.Coordinate::new(1, 0U))).unwrap()
  terminal.untrack_pin(pin)
  guard terminal.point_from_pin(pin, Active) == None else {
    fail("expected untracked pin handle to stop resolving")
  }
}

///|
test "selection/pin handles keep their screen owner across alt screen" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=4, rows=2, cell_width_px=0U, cell_height_px=0U)
  stream.next_slice(b"abc")
  let primary = terminal
    .selection(
      start=Active(@screen.Coordinate::new(0, 0U)),
      end=Active(@screen.Coordinate::new(2, 0U)),
      rectangle=false,
    )
    .unwrap()

  terminal.mode_set(AltScreenLegacy, true)
  stream.next_slice(b"xyz")
  let alternate = terminal
    .selection(
      start=Active(@screen.Coordinate::new(0, 0U)),
      end=Active(@screen.Coordinate::new(2, 0U)),
      rectangle=false,
    )
    .unwrap()

  guard terminal.point_from_pin(primary.start(), Active) == None else {
    fail("expected primary pin to stop resolving while alternate is active")
  }
  guard terminal.point_from_pin(alternate.start(), Active) ==
    Some(@screen.Coordinate::new(0, 0U)) else {
    fail("expected alternate pin to resolve on alternate screen")
  }

  terminal.untrack_selection(primary)
  guard terminal.point_from_pin(alternate.start(), Active) ==
    Some(@screen.Coordinate::new(0, 0U)) else {
    fail("expected untracking primary selection to leave alternate pins intact")
  }

  terminal.untrack_selection(alternate)
}

///|
test "selection/supports non-rectangular selections" {
  let terminal = @terminal.Terminal::new()
  let selection = terminal
    .selection(
      start=Active(@screen.Coordinate::new(0, 0U)),
      end=Viewport(@screen.Coordinate::new(0, 0U)),
      rectangle=false,
    )
    .unwrap()
  guard !selection.rectangle() else {
    fail("expected line selection to remain non-rectangular")
  }
  terminal.untrack_selection(selection)
}

///|
test "selection/rejects points outside the page list" {
  let terminal = @terminal.Terminal::new()
  let missing = terminal.selection(
    start=Active(@screen.Coordinate::new(0, 1000U)),
    end=Active(@screen.Coordinate::new(0, 0U)),
    rectangle=false,
  )
  guard (match missing {
    None => true
    Some(_) => false
  }) else {
    fail("expected out-of-range selection point to be rejected")
  }
}
