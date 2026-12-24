///|
fn next_placement(
  graphics : @terminal.KittyGraphics,
  layer~ : @kitty.PlacementLayer = All,
) -> @terminal.KittyPlacement raise {
  let iter = graphics.placement_iterator(layer~)
  match iter.next() {
    Some(placement) => placement
    None => fail("expected kitty graphics placement")
  }
}

///|
fn placement_count(
  graphics : @terminal.KittyGraphics,
  layer~ : @kitty.PlacementLayer = All,
) -> Int32 {
  let iter = graphics.placement_iterator(layer~)
  let mut count = 0
  while iter.next() is Some(_) {
    count += 1
  }
  count
}

///|
test "kitty graphics/exposes empty owner defaults" {
  let terminal = @terminal.Terminal::new()
  let graphics = terminal.kitty_graphics()

  guard graphics.image_storage_limit() == 320_000_000U &&
    !graphics.supports_file_medium() &&
    !graphics.supports_temporary_file_medium() &&
    !graphics.supports_shared_memory_medium() &&
    graphics.image(999U) == None &&
    !(graphics.placement_iterator().next() is Some(_)) else {
    fail("expected default kitty graphics owner state")
  }
}

///|
test "kitty graphics/png transmit decodes via built-in decoder" {
  let terminal = @terminal.Terminal::new()
  let terminal_stream = terminal.vt_stream()
  terminal_stream.next_slice(
    b"\x1B_Ga=t,t=d,f=100,i=1;iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGMQUDBwAAABRQChUYYmTwAAAABJRU5ErkJggg==\x1B\\",
  )
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B_Gi=1;OK\x1B\\")])

  let image = terminal.kitty_graphics().image(1U).unwrap()
  guard image.id() == 1U &&
    image.width() == 1U &&
    image.height() == 1U &&
    image.format() == Rgba &&
    image.compression() == None &&
    image.data() == b"\x10\x20\x30\x40" else {
    fail("expected png image transmit to decode via built-in decoder")
  }

  terminal_stream.next_slice(b"\x1B_Ga=t,t=d,f=100,i=2;QUJD\x1B\\")
  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B_Gi=2;EINVAL: invalid data\x1B\\"),
  ])
  guard terminal.kitty_graphics().image(2U) == None else {
    fail("expected invalid png payload to be rejected")
  }
}

///|
test "kitty graphics/image lookup and placement geometry match transmitted state" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)

  stream.next_slice(
    b"\x1B_Ga=T,t=d,f=24,i=1,p=1,s=1,v=2,c=10,r=1;////////\x1B\\",
  )

  let graphics = terminal.kitty_graphics()
  let image = graphics.image(1U).unwrap()
  let placement = next_placement(graphics)
  let rect = placement.rect().unwrap()
  let pixel_size = placement.pixel_size()
  let grid_size = placement.grid_size()
  let viewport = placement.viewport_position().unwrap()
  let source_rect = placement.source_rect()
  let render_info = placement.render_info()

  guard image.id() == 1U &&
    image.number() == 0U &&
    image.width() == 1U &&
    image.height() == 2U &&
    image.format() == Rgb &&
    image.compression() == None &&
    image.data().length() == 6 &&
    placement.image().id() == 1U &&
    placement.image_id() == 1U &&
    placement.placement_id() == 1U &&
    !placement.is_virtual() &&
    placement.x_offset() == 0U &&
    placement.y_offset() == 0U &&
    placement.source_x() == 0U &&
    placement.source_y() == 0U &&
    placement.source_width() == 0U &&
    placement.source_height() == 0U &&
    placement.columns() == 10U &&
    placement.rows() == 1U &&
    placement.z() == 0 &&
    rect.rectangle() &&
    terminal.point_from_pin(rect.start(), Screen) ==
    Some(@screen.Coordinate::new(0, 0U)) &&
    terminal.point_from_pin(rect.end(), Screen) ==
    Some(@screen.Coordinate::new(9, 0U)) &&
    pixel_size.width() == 100U &&
    pixel_size.height() == 20U &&
    grid_size.cols() == 10U &&
    grid_size.rows() == 1U &&
    viewport.col() == 0 &&
    viewport.row() == 0 &&
    source_rect.x() == 0U &&
    source_rect.y() == 0U &&
    source_rect.width() == 1U &&
    source_rect.height() == 2U &&
    render_info.pixel_size() == pixel_size &&
    render_info.grid_size() == grid_size &&
    render_info.viewport_position() == Some(viewport) &&
    render_info.source_rect() == source_rect else {
    fail("expected translated kitty graphics geometry surface")
  }

  let iter = graphics.placement_iterator()
  ignore(iter.next())
  guard !(iter.next() is Some(_)) else {
    fail("expected exactly one placement")
  }

  terminal.untrack_selection(rect)
}

///|
test "kitty graphics/placement pin survives column resize reflow" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=8, rows=3, cell_width_px=10U, cell_height_px=20U)

  stream.next_slice(
    b"\x1B_Ga=T,t=d,f=24,i=1,p=1,s=1,v=2,c=2,r=1;////////\x1B\\",
  )

  let placement = next_placement(terminal.kitty_graphics())
  terminal.resize(columns=4, rows=3, cell_width_px=10U, cell_height_px=20U)
  let rect = placement.rect().unwrap()
  let viewport = placement.viewport_position().unwrap()
  guard terminal.point_from_pin(rect.start(), Screen) ==
    Some(@screen.Coordinate::new(0, 0U)) &&
    viewport.col() == 0 &&
    viewport.row() == 0 else {
    fail("expected kitty placement pin to remap across column reflow")
  }

  terminal.untrack_selection(rect)
}

///|
test "kitty graphics/source rect and virtual placement stay typed" {
  let terminal = @terminal.Terminal::new()
  let terminal_stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)

  terminal_stream.next_slice(b"\x1B_Ga=t,t=d,f=24,i=1,s=1,v=2;////////\x1B\\")
  terminal_stream.next_slice(b"\x1B_Ga=p,i=1,p=7,x=0,y=1,w=1,h=1;\x1B\\")
  terminal_stream.next_slice(b"\x1B_Ga=p,U=1,i=1,p=8;\x1B\\")

  let graphics = terminal.kitty_graphics()
  let explicit = next_placement(graphics)
  let virtual_iter = graphics.placement_iterator()
  ignore(virtual_iter.next())
  let virtual_placement = virtual_iter.next().unwrap()

  let explicit_source = explicit.source_rect()
  let virtual_rect_missing = match virtual_placement.rect() {
    None => true
    Some(_) => false
  }
  guard explicit_source.x() == 0U &&
    explicit_source.y() == 1U &&
    explicit_source.width() == 1U &&
    explicit_source.height() == 1U &&
    explicit.render_info().source_rect() == explicit.source_rect() &&
    virtual_placement.is_virtual() &&
    virtual_rect_missing &&
    virtual_placement.viewport_position() == None else {
    fail("expected explicit source rect and virtual placement behavior")
  }
}

///|
test "kitty graphics/zero cell metrics keep geometry absent" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=0U, cell_height_px=0U)

  stream.next_slice(b"\x1B_Ga=T,t=d,f=24,i=1,p=1,s=1,v=2;////////\x1B\\")

  let placement = next_placement(terminal.kitty_graphics())
  let pixel_size = placement.pixel_size()
  let grid_size = placement.grid_size()
  let rect_missing = match placement.rect() {
    None => true
    Some(_) => false
  }
  guard pixel_size.width() == 1U &&
    pixel_size.height() == 2U &&
    grid_size.cols() == 0U &&
    grid_size.rows() == 0U &&
    rect_missing &&
    placement.viewport_position() == None &&
    placement.render_info().viewport_position() == None else {
    fail("expected zero pixel cell metrics to suppress grid geometry")
  }
}

///|
test "kitty graphics/stale placements drop coordinate queries after reset" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=5, cell_width_px=10U, cell_height_px=20U)

  stream.next_slice(b"\n\n\n\n\n\n\n\n\n\n")
  stream.next_slice(
    b"\x1B_Ga=T,t=d,f=24,i=1,p=1,s=1,v=2,c=1,r=1;////////\x1B\\",
  )

  let graphics = terminal.kitty_graphics()
  let placement = next_placement(graphics)
  terminal.reset()
  let rect_missing = match placement.rect() {
    None => true
    Some(_) => false
  }
  guard rect_missing &&
    placement.viewport_position() == None &&
    graphics.image(1U) == None &&
    placement_count(graphics) == 0 else {
    fail("expected reset to invalidate stale placement and graphics queries")
  }
}

///|
test "kitty graphics/layer filters and inactive screen handles stay queryable" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)
  stream.next_slice(b"\x1B_Ga=t,t=d,f=24,i=1,s=1,v=2;////////\x1B\\")
  stream.next_slice(b"\x1B_Ga=p,i=1,p=1,c=1,r=1,z=5;\x1B\\")
  stream.next_slice(b"\x1B_Ga=p,i=1,p=2,c=1,r=1,z=-1;\x1B\\")
  stream.next_slice(b"\x1B_Ga=p,i=1,p=3,c=1,r=1,z=-1073741825;\x1B\\")

  let primary = terminal.kitty_graphics()
  let primary_placement = next_placement(primary)
  guard placement_count(primary) == 3 &&
    placement_count(primary, layer=AboveText) == 1 &&
    placement_count(primary, layer=BelowText) == 1 &&
    placement_count(primary, layer=BelowBackground) == 1 else {
    fail("expected kitty placement layer filtering")
  }

  terminal.mode_set(AltScreenLegacy, true)
  let alternate = terminal.kitty_graphics()
  guard alternate.image(1U) == None &&
    !(alternate.placement_iterator().next() is Some(_)) &&
    primary.image(1U) is Some(_) &&
    primary_placement.image_id() == 1U &&
    primary_placement.rect().unwrap().rectangle() else {
    fail(
      "expected primary kitty graphics handle to survive active-screen switch",
    )
  }
}

///|
test "kitty graphics/alternate owner survives screen switches" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)

  terminal.mode_set(AltScreenLegacy, true)
  stream.next_slice(
    b"\x1B_Ga=T,t=d,f=24,i=7,p=9,s=1,v=2,c=2,r=1;////////\x1B\\",
  )

  let alternate = terminal.kitty_graphics()
  let alternate_placement = next_placement(alternate)
  terminal.mode_set(AltScreenLegacy, false)

  let rect = alternate_placement.rect().unwrap()
  let viewport = alternate_placement.viewport_position().unwrap()
  guard alternate.image(7U).unwrap().id() == 7U &&
    alternate_placement.image_id() == 7U &&
    alternate_placement.placement_id() == 9U &&
    rect.rectangle() &&
    viewport.col() == 0 &&
    viewport.row() == 0 else {
    fail("expected alternate-screen kitty graphics handles to stay live")
  }
}

///|
test "kitty graphics/viewport position tracks visible and off-screen placements" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=5, cell_width_px=10U, cell_height_px=20U)

  stream.next_slice(b"\x1B_Ga=t,t=d,f=24,i=1,s=1,v=2;////////\x1B\\")
  stream.next_slice(b"\x1B_Ga=p,i=1,p=1,c=1,r=2;\x1B\\")
  stream.next_slice(b"\n\n\n")

  let partially_visible = next_placement(terminal.kitty_graphics())
  let partial_position = partially_visible.viewport_position().unwrap()
  guard partial_position.col() == 0 && partial_position.row() < 0 else {
    fail(
      "expected partially off-screen placement to keep negative viewport row",
    )
  }

  stream.next_slice(b"\n\n\n\n\n\n\n")
  guard next_placement(terminal.kitty_graphics()).viewport_position() == None else {
    fail("expected fully off-screen placement to report no viewport position")
  }
}

///|
test "kitty graphics/rgba placement clamps to screen bounds" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=5, cell_width_px=10U, cell_height_px=20U)

  stream.next_slice(
    b"\x1B_Ga=T,t=d,f=32,i=3,p=4,s=1,v=1,c=200,r=10;AAAAAA==\x1B\\",
  )

  let placement = next_placement(terminal.kitty_graphics())
  let image = placement.image()
  let rect = placement.rect().unwrap()
  let viewport = placement.viewport_position().unwrap()
  guard image.format() == Rgba else { fail("expected rgba image format") }
  guard image.compression() == None else {
    fail("expected uncompressed rgba image")
  }
  guard image.data().length() == 4 else { fail("expected four rgba bytes") }
  guard placement.grid_size().cols() == 200U else {
    fail("expected explicit rgba columns to be preserved")
  }
  guard placement.grid_size().rows() == 10U else {
    fail("expected explicit rgba rows to be preserved")
  }
  guard rect.rectangle() else {
    fail("expected rgba placement rect to stay rectangular")
  }
  guard placement.render_info().viewport_position() == Some(viewport) else {
    fail("expected rgba render info to retain viewport position")
  }
}

///|
test "kitty graphics/no-op delete selectors preserve visible state" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=80, rows=5, cell_width_px=10U, cell_height_px=20U)

  stream.next_slice(b"\x1B_Ga=t,t=d,f=24,i=1,s=1,v=2;////////\x1B\\")
  stream.next_slice(b"\x1B_Ga=p,i=1,p=1,c=1,r=1;\x1B\\")

  let graphics = terminal.kitty_graphics()
  guard graphics.image(1U) is Some(_) && placement_count(graphics) == 1 else {
    fail("expected initial kitty graphics state")
  }

  for
    sequence in [
      b"\x1B_Ga=d,d=c;\x1B\\", b"\x1B_Ga=d,d=f;\x1B\\", b"\x1B_Ga=d,d=p,x=0,y=0;\x1B\\",
      b"\x1B_Ga=d,d=q,x=0,y=0,z=0;\x1B\\", b"\x1B_Ga=d,d=R,x=0,y=0;\x1B\\", b"\x1B_Ga=d,d=X,x=0;\x1B\\",
      b"\x1B_Ga=d,d=Y,y=0;\x1B\\",
    ] {
    stream.next_slice(sequence)
  }

  let placement = next_placement(graphics)
  guard graphics.image(1U) is Some(_) &&
    placement_count(graphics) == 1 &&
    placement.image_id() == 1U &&
    placement.rect().unwrap().rectangle() else {
    fail("expected no-op kitty delete selectors to preserve image state")
  }
}

///|
test "kitty graphics/query chunked transmit quiet and delete lifecycle" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()

  stream.next_slice(b"\x1B_Ga=q,t=d,f=24,i=7,s=1,v=2;////////\x1B\\")
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B_Gi=7;OK\x1B\\")])
  guard terminal.kitty_graphics().image(7U) == None else {
    fail("expected query to avoid storage mutation")
  }

  stream.next_slice(b"\x1B_Ga=t,t=d,f=24,q=1,m=1,i=9,s=1,v=2;////\x1B\\")
  stream.next_slice(b"\x1B_Gm=0;////\x1B\\")
  assert_eq(terminal.take_effects(), [])
  guard terminal.kitty_graphics().image(9U) is Some(image) &&
    image.width() == 1U &&
    image.height() == 2U &&
    image.data().length() == 6 else {
    fail("expected chunked transmit finalization")
  }

  stream.next_slice(b"\x1B_Ga=f;\x1B\\")
  assert_eq(terminal.take_effects(), [])

  stream.next_slice(
    b"\x1B_Ga=T,t=d,f=24,i=1,p=2,s=1,v=2,c=3,r=1;////////\x1B\\",
  )
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B_Gi=1,p=2;OK\x1B\\")])
  guard terminal.cursor_x() == 3 && terminal.cursor_y() == 1 else {
    fail("expected cursor movement after placement display")
  }

  stream.next_slice(b"\x1B_Ga=p,i=1,p=0,c=2,r=1;\x1B\\")
  assert_eq(placement_count(terminal.kitty_graphics()), 2)

  stream.next_slice(b"\x1B_Ga=d,d=i,i=1,p=2;\x1B\\")
  assert_eq(placement_count(terminal.kitty_graphics()), 1)

  stream.next_slice(b"\x1B_Ga=d,d=A;\x1B\\")
  guard terminal.kitty_graphics().image(1U) == None &&
    terminal.kitty_graphics().image(9U) == None &&
    placement_count(terminal.kitty_graphics()) == 0 else {
    fail("expected delete-all to clear stored graphics")
  }
}

///|
test "kitty graphics/sans-io stream step handles probes transmit display and following text" {
  let terminal = @terminal.Terminal::new(
    kitty_mediums=@kitty.MediumSupport::all(),
  )
  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)
  let graphics = terminal.kitty_graphics()
  guard graphics.supports_file_medium() &&
    graphics.supports_temporary_file_medium() &&
    graphics.supports_shared_memory_medium() else {
    fail("expected terminal kitty graphics view to expose enabled mediums")
  }

  // Single PTY buffer containing:
  // 1. t=f probe (succeeds)
  // 2. t=s probe (fails with ENOENT)
  // 3. t=t transmit-and-display (succeeds, advances cursor)
  // 4. follow-up a=p display of the newly transmitted image
  // 5. trailing plain text "OK"
  let pty_chunk = b"\x1B_Ga=q,t=f,f=32,i=1,s=1,v=1;L3RtcC9pbWc=\x1B\\\x1B_Ga=q,t=s,f=32,i=2,s=1,v=1;L2tpdHR5LXNobS0x\x1B\\\x1B_Ga=T,t=t,f=24,i=7,p=1,s=1,v=2,c=3,r=1,O=4,S=6;L3RtcC90dHk=\x1B\\\x1B_Ga=p,i=7,p=2,c=2,r=1;\x1B\\OK"
  let stream = terminal.vt_stream()
  let seen_requests : Array[@kitty.MediumRequest] = []

  let mut rest = pty_chunk[:]
  while rest.length() > 0 {
    match stream.next_slice_step(rest) {
      Done => break
      NeedKittyMedium(request~, consumed~) => {
        seen_requests.push(request)
        // Re-stepping while paused is idempotent and consumes 0 bytes.
        assert_eq(
          stream.next_slice_step(rest[consumed:]),
          NeedKittyMedium(request~, consumed=0),
        )
        assert_eq(stream.pending_kitty_medium(), Some(request))
        match request.medium() {
          File => stream.complete_kitty_medium(b"\x01\x02\x03\x04")
          SharedMemory => stream.fail_kitty_medium(NotFound)
          TemporaryFile =>
            stream.complete_kitty_medium(b"\x10\x20\x30\x40\x50\x60")
        }
        assert_eq(stream.pending_kitty_medium(), None)
        rest = rest[consumed:]
      }
    }
  }

  assert_eq(seen_requests.length(), 3)
  assert_eq(seen_requests[0].medium(), File)
  assert_eq(seen_requests[0].path(), b"/tmp/img")
  assert_eq(seen_requests[1].medium(), SharedMemory)
  assert_eq(seen_requests[1].path(), b"/kitty-shm-1")
  assert_eq(seen_requests[2].medium(), TemporaryFile)
  assert_eq(seen_requests[2].path(), b"/tmp/tty")
  assert_eq(seen_requests[2].offset(), 4U)
  assert_eq(seen_requests[2].size(), 6U)

  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B_Gi=1;OK\x1B\\"),
    WritePty(b"\x1B_Gi=2;ENOENT: shared memory object not found\x1B\\"),
    WritePty(b"\x1B_Gi=7,p=1;OK\x1B\\"),
    WritePty(b"\x1B_Gi=7,p=2;OK\x1B\\"),
  ])
  // Probes do not store images; t=t image 7 is stored with 2 placements.
  assert_eq(graphics.image(1U), None)
  assert_eq(graphics.image(2U), None)
  guard graphics.image(7U) is Some(img) &&
    img.data() == b"\x10\x20\x30\x40\x50\x60" else {
    fail("expected temp-file image 7 to be stored")
  }
  assert_eq(placement_count(graphics), 2)
  // "OK" printed after the two placements advanced the cursor.
  let formatted = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      trim=true,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  ).format()
  assert_eq(@utf8.decode_lossy(formatted), "\n\n     OK")
}

///|
test "kitty graphics/sans-io handles alt screen split ST sync fallback and reset" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.set_kitty_mediums(
    @kitty.MediumSupport::new(file=true, shared_memory=true),
  )
  guard terminal.kitty_graphics().supports_file_medium() &&
    !terminal.kitty_graphics().supports_temporary_file_medium() &&
    terminal.kitty_graphics().supports_shared_memory_medium() else {
    fail("expected set_kitty_mediums to update capability flags")
  }

  // Synchronous next_slice never stalls on external mediums; it rejects them.
  stream.next_slice(b"\x1B_Ga=q,t=f,f=32,i=1,s=1,v=1;L3RtcC9pbWc=\x1B\\")
  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B_Gi=1;EINVAL: unsupported medium\x1B\\"),
  ])
  assert_eq(stream.pending_kitty_medium(), None)

  // AltScreen with ST (`ESC \`) split across two PTY reads.
  terminal.mode_set(AltScreenLegacy, true)
  let part1 = b"\x1B_Ga=T,t=s,f=32,i=9,p=1,s=1,v=1;L2tpdHR5LXNobS0x\x1B"
  let part2 = b"\\Z"
  match stream.next_slice_step(part1) {
    NeedKittyMedium(request~, consumed~) => {
      assert_eq(request.medium(), SharedMemory)
      assert_eq(consumed, part1.length())
    }
    Done => fail("expected pause at ESC terminator of split ST")
  }
  stream.complete_kitty_medium(b"\x01\x02\x03\x04")
  assert_eq(stream.next_slice_step(part2), Done)
  assert_eq(terminal.take_effects(), [WritePty(b"\x1B_Gi=9,p=1;OK\x1B\\")])
  guard terminal.kitty_graphics().image(9U) is Some(alt_img) &&
    alt_img.data() == b"\x01\x02\x03\x04" else {
    fail("expected shm image stored on alternate screen")
  }

  // Terminal::reset while paused clears pending medium safely.
  match
    stream.next_slice_step(
      b"\x1B_Ga=q,t=f,f=32,i=10,s=1,v=1;L3RtcC9pbWc=\x1B\\",
    ) {
    NeedKittyMedium(_) => ()
    Done => fail("expected pause before reset")
  }
  terminal.reset()
  assert_eq(stream.pending_kitty_medium(), None)
  stream.complete_kitty_medium(b"\x01\x02\x03\x04")
  assert_eq(terminal.take_effects(), [])
  assert_eq(stream.next_slice_step(b"A"), Done)
}

///|
test "kitty graphics/capability updates and screen clear unblocks stepping" {
  let terminal = @terminal.Terminal::new()
  let initial_view = terminal.kitty_graphics()
  guard !initial_view.supports_file_medium() &&
    !initial_view.supports_temporary_file_medium() &&
    !initial_view.supports_shared_memory_medium() else {
    fail("expected defaults on initial graphics view")
  }

  terminal.set_kitty_mediums(@kitty.MediumSupport::all())
  let updated_view = terminal.kitty_graphics()
  guard updated_view.supports_file_medium() &&
    updated_view.supports_temporary_file_medium() &&
    updated_view.supports_shared_memory_medium() else {
    fail("expected updated graphics view to reflect set_kitty_mediums")
  }

  // Clearing AltScreen while a medium request is pending must clear pause state.
  let stream = terminal.vt_stream()
  terminal.mode_set(AltScreen, true)
  guard stream.next_slice_step(
      b"\x1B_Ga=q,t=f,f=32,i=1,s=1,v=1;L3RtcC9pbWc=\x1B\\",
    )
    is NeedKittyMedium(_) else {
    fail("expected pending medium on alternate screen")
  }
  terminal.mode_set(AltScreen, false)
  assert_eq(stream.pending_kitty_medium(), None)
  assert_eq(stream.next_slice_step(b"ABC"), Done)
  let plain = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      trim=true,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  ).format()
  assert_eq(@utf8.decode_lossy(plain), "ABC")
}

///|
test "kitty graphics/sans-io defers C1 IND after APC exit until medium completes" {
  let terminal = @terminal.Terminal::new(
    kitty_mediums=@kitty.MediumSupport::all(),
  )
  terminal.resize(columns=80, rows=24, cell_width_px=10U, cell_height_px=20U)
  let stream = terminal.vt_stream()

  // C1 IND (0x84) interrupts APC: ApcEnd pauses a=T (C=1) at row 0, and Index
  // must run AFTER the placement is created at row 0.
  let input = b"\x1B_Ga=T,t=f,f=24,i=1,p=1,s=1,v=1,C=1;L3RtcC9pbWc=\x84"
  match stream.next_slice_step(input) {
    NeedKittyMedium(request~, consumed~) => {
      assert_eq(request.medium(), File)
      assert_eq(consumed, input.length())
    }
    Done => fail("expected pause on external a=T interrupted by C1 IND")
  }
  assert_eq(terminal.cursor_y(), 0)

  stream.complete_kitty_medium(b"\x01\x02\x03")
  let placement = next_placement(terminal.kitty_graphics())
  let pos = placement.viewport_position().unwrap()
  assert_eq(pos.row(), 0)
  assert_eq(pos.col(), 0)
  // Deferred C1 IND moved the cursor to row 1 after the placement completed.
  assert_eq(terminal.cursor_y(), 1)

  // Reset while a deferred C1 IND is pending must discard the stale Index action.
  terminal.reset()
  guard stream.next_slice_step(input) is NeedKittyMedium(_) else {
    fail("expected second pause on external a=T interrupted by C1 IND")
  }
  terminal.reset()
  // No-op completion after reset must not fire the stale Index either.
  stream.complete_kitty_medium(b"\x01\x02\x03")
  assert_eq(terminal.cursor_y(), 0)
  assert_eq(stream.next_slice_step(b"A"), Done)
  assert_eq(terminal.cursor_y(), 0)
  assert_eq(terminal.cursor_x(), 1)

  // Switching screens while paused invalidates the pending request and discards
  // deferred post-APC VT actions cleanly.
  terminal.reset()
  let s_primary = terminal.vt_stream()
  let adv_input = b"\x1B_Ga=T,t=f,f=24,i=8,p=1,s=1,v=1,c=2,r=1;L3RtcC9pbWc=\x84"
  guard s_primary.next_slice_step(adv_input) is NeedKittyMedium(_) else {
    fail("expected primary stream to pause on external a=T + C1 IND")
  }
  terminal.mode_set(AltScreenLegacy, true)
  assert_eq(s_primary.pending_kitty_medium(), None)
  s_primary.complete_kitty_medium(b"\x01\x02\x03")
  assert_eq(terminal.active_screen(), Alternate)
  assert_eq(terminal.cursor_x(), 0)
  assert_eq(terminal.cursor_y(), 0)
  assert_eq(terminal.kitty_graphics().image(8U), None)
  terminal.mode_set(AltScreenLegacy, false)
  assert_eq(terminal.kitty_graphics().image(8U), None)

  // Switching to synchronous next_slice while paused rejects the outstanding
  // request before draining deferred post-APC VT actions (C1 IND).
  terminal.reset()
  ignore(terminal.take_effects())
  let s_sync = terminal.vt_stream()
  guard s_sync.next_slice_step(input) is NeedKittyMedium(_) else {
    fail("expected stream to pause on external a=T + C1 IND")
  }
  s_sync.next_slice(b"")
  assert_eq(s_sync.pending_kitty_medium(), None)
  assert_eq(terminal.cursor_y(), 1)
  assert_eq(terminal.take_effects(), [
    WritePty(b"\x1B_Gi=1,p=1;EINVAL: unsupported medium\x1B\\"),
  ])
  // Late completion is a no-op and cannot place the rejected image on row 1.
  s_sync.complete_kitty_medium(b"\x01\x02\x03")
  assert_eq(terminal.kitty_graphics().image(1U), None)
}
