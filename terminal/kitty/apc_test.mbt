///|
fn feed_apc_bytes(handler : @kitty.ApcHandler, bytes : Bytes) -> Unit {
  for byte in bytes {
    handler.feed(byte)
  }
}

///|
fn parse_kitty_apc(bytes : Bytes) -> @kitty.Command? {
  let handler = @kitty.ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, bytes)
  match handler.end() {
    Some(Kitty(command)) => Some(command)
    None => None
  }
}

///|
fn run_kitty_apc(
  state : @kitty.State,
  scrollback : @screen.PageList,
  bytes : Bytes,
  cursor_x~ : UInt16 = 0,
  cursor_y~ : UInt16 = 0,
  width_px~ : UInt32 = 800U,
  height_px~ : UInt32 = 480U,
  decode_png? : (Bytes) -> @kitty.DecodedImage?,
) -> @kitty.ExecResult raise {
  guard parse_kitty_apc(bytes) is Some(command) else {
    fail("expected valid kitty APC command for \{bytes}")
  }
  state.execute(
    command,
    grid=scrollback.active_grid(),
    scrollback~,
    cursor_x~,
    cursor_y~,
    width_px~,
    height_px~,
    decode_png?,
  )
}

///|
fn collect_placements(graphics : @kitty.Graphics) -> Array[@kitty.Placement] {
  let iter = graphics.placement_iterator()
  let result : Array[@kitty.Placement] = []
  while iter.next() is Some(placement) {
    result.push(placement)
  }
  result
}

///|
test "apc/unknown command is ignored" {
  let handler = @kitty.ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Xabcdef1234")
  guard handler.end() is None else {
    fail("expected unknown APC to be ignored")
  }
}

///|
test "apc/malformed kitty command returns none" {
  let handler = @kitty.ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Gabcdef1234")
  guard handler.end() is None else {
    fail("expected malformed kitty APC to return no command")
  }
}

///|
test "apc/kitty overflow returns none" {
  let handler = @kitty.ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Ga=p,i=10000000000")
  guard handler.end() is None else {
    fail("expected kitty APC u32 overflow to return no command")
  }

  handler.start()
  feed_apc_bytes(handler, b"Ga=p,i=1,z=-9999999999")
  guard handler.end() is None else {
    fail("expected kitty APC i32 overflow to return no command")
  }
}

///|
test "apc/valid transmit and display executes into graphics state" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let result = run_kitty_apc(
    state, scrollback, b"Ga=T,t=d,f=24,i=1,p=2,s=1,v=2,c=10,r=1;////////",
  )
  guard result.response() == Some(b"\x1B_Gi=1,p=2;OK\x1B\\") else {
    fail("expected OK response for transmit-and-display")
  }

  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=800U,
      height_px=480U,
    )
  })
  guard graphics.image(1U) is Some(image) &&
    image.format() == Rgb &&
    image.width() == 1U &&
    image.height() == 2U &&
    image.data().length() == 6 else {
    fail("expected parsed transmission fields and decoded payload")
  }
  let placements = collect_placements(graphics)
  guard placements.length() == 1 &&
    placements[0].image_id() == 1U &&
    placements[0].placement_id() == 2U &&
    placements[0].columns() == 10U &&
    placements[0].rows() == 1U else {
    fail("expected parsed display fields")
  }
}

///|
test "apc/unsupported action stays typed and no-ops on execute" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let result = run_kitty_apc(state, scrollback, b"Ga=f,i=3;AAAA")
  guard result.response() is None && result.cursor_advance() is None else {
    fail("expected unsupported action to no-op cleanly")
  }
}

///|
test "apc/defaults and long unknown keys preserve upstream behavior" {
  // Payload-only kitty command defaults to RGBA transmit, which needs dimensions.
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let payload_only = run_kitty_apc(state, scrollback, b"G;QUFBQQ")
  guard payload_only.response() is None else {
    fail("expected unaddressed payload-only transmit to stay silent")
  }

  // Long unknown keys are ignored while valid RGB dimensions succeed.
  let ignored_long_key = run_kitty_apc(
    state, scrollback, b"Ghello=world,i=4,f=24,s=1,v=2;////////",
  )
  guard ignored_long_key.response() == Some(b"\x1B_Gi=4;OK\x1B\\") else {
    fail("expected long-key ignore behavior to allow transmit")
  }
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=800U,
      height_px=480U,
    )
  })
  guard graphics.image(4U) is Some(image) &&
    image.format() == Rgb &&
    image.width() == 1U &&
    image.height() == 2U else {
    fail("expected long-key ignored transmit to store RGB 1x2 image")
  }

  // Signed z-index on display is preserved.
  let display = run_kitty_apc(state, scrollback, b"Ga=p,i=4,p=1,z=-1,H=-2,V=-3")
  guard display.response() == Some(b"\x1B_Gi=4,p=1;OK\x1B\\") else {
    fail("expected signed display command to succeed")
  }
  let placements = collect_placements(graphics)
  guard placements.length() == 1 && placements[0].z() == -1 else {
    fail("expected signed z-index to be preserved")
  }
}

///|
test "apc/inactive handler and empty sessions return none" {
  let handler = @kitty.ApcHandler::new()
  handler.start()
  guard handler.end() is None else {
    fail("expected identify-without-bytes end to return none")
  }

  handler.feed(b'X')
  guard handler.end() is None else {
    fail("expected inactive feed and end to return none")
  }

  guard parse_kitty_apc(b"Ga=d,d=r") is None else {
    fail("expected invalid delete selector to fail")
  }
}

///|
test "apc/feed_slice matches byte-by-byte feed" {
  let handler = @kitty.ApcHandler::new()
  handler.feed_slice(b"Ga=t;QUFB")
  guard handler.end() is None else {
    fail("expected inactive feed_slice to be ignored")
  }

  handler.start()
  handler.feed_slice(b"")
  handler.feed_slice(b"Xignored")
  handler.feed_slice(b"more")
  guard handler.end() is None else {
    fail("expected unknown APC slice to be ignored")
  }

  handler.start()
  handler.feed_slice(b"Ga=q,t=d,f=24,i=5,s=1,v=1;")
  handler.feed_slice(b"QU")
  handler.feed_slice(b"FB")
  guard handler.end() is Some(Kitty(command)) else {
    fail("expected kitty command from feed_slice")
  }
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let result = state.execute(
    command,
    grid=scrollback.active_grid(),
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=800U,
    height_px=480U,
  )
  guard result.response() == Some(b"\x1B_Gi=5;OK\x1B\\") else {
    fail("expected decoded 3-byte payload from feed_slice query to pass")
  }
}
