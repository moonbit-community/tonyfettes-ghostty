///|
test "kitty graphics exec/response quiet and transmit error branches" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=0U,
      height_px=0U,
    )
  })

  // Quiet modes: q=1 suppresses OK but keeps errors; q=2 suppresses all.
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,q=1,i=1,f=24,s=1,v=1;QUFB").response(),
    None,
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,q=2,i=1,f=24,s=1,v=1;QUFB").response(),
    None,
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,q=1,i=2,f=24,s=1,v=1;QQ==").response(),
    Some(b"\x1B_Gi=2;EINVAL: invalid data\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,q=2,i=2,f=24,s=1,v=1;QQ==").response(),
    None,
  )

  // Query validation errors
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,I=1,f=24,s=1,v=1;QUFB").response(),
    Some(b"\x1B_GI=1;EINVAL: image ID required\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,i=1,t=f").response(),
    Some(b"\x1B_Gi=1;EINVAL: unsupported medium\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=q,i=2,f=24,s=1,v=1;QQ==").response(),
    Some(b"\x1B_Gi=2;EINVAL: invalid data\x1B\\"),
  )

  // Mutually exclusive image ID and number
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=1,I=2,f=24,s=1,v=1;QUFB").response(),
    Some(
      b"\x1B_Gi=1,I=2;EINVAL: image ID and number are mutually exclusive\x1B\\",
    ),
  )

  // Chunked transmit: quiet propagation, continuation, and failure cleanup
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,q=1,i=9,f=24,s=1,v=1,m=1;QQ==").response(),
    None,
  )
  assert_eq(run_kitty_apc(state, scrollback, b"Ga=t,m=1;QQ==").response(), None)
  // Final chunk with q=2 suppresses the invalid-data error and clears loading
  assert_eq(run_kitty_apc(state, scrollback, b"Ga=t,q=2,m=0;").response(), None)
  guard graphics.image(9U) is None else {
    fail("expected failed chunked transmit not to store image")
  }
  // Loading state was cleared so a fresh chunked transmit with q=1 reports error
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,q=1,i=9,f=24,s=1,v=1,m=1;QQ==").response(),
    None,
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=9,m=0;").response(),
    Some(b"\x1B_Gi=9;EINVAL: invalid data\x1B\\"),
  )

  // Header & non-chunked payload validation on transmit
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=10,t=f").response(),
    Some(b"\x1B_Gi=10;EINVAL: unsupported medium\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=10,f=24,s=1,v=1;QQ==").response(),
    Some(b"\x1B_Gi=10;EINVAL: invalid data\x1B\\"),
  )

  // Implicit-ID transmit stays silent and allocates starting at 2147483647U
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,f=24,s=1,v=1;QUFB").response(),
    None,
  )
  guard graphics.image(2147483647U) is Some(implicit_img) &&
    implicit_img.id() == 2147483647U &&
    implicit_img.data() == b"AAA" else {
    fail("expected implicit-id transmit to allocate image starting at 2^31-1")
  }
}

///|
test "kitty graphics exec/display and delete edge branches" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=0U,
      height_px=0U,
    )
  })

  // Store image with number I=7 (allocates implicit id 2147483647U)
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,I=7,f=24,s=1,v=1;QUFB").response(),
    Some(b"\x1B_Gi=2147483647,I=7;OK\x1B\\"),
  )

  // Display with neither image ID nor number emits no addressed response
  assert_eq(run_kitty_apc(state, scrollback, b"Ga=p").response(), None)
  guard collect_placements(graphics).length() == 0 else {
    fail("expected unaddressed display not to create placement")
  }

  // Display by image number I=7 as virtual placement
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=p,I=7,p=4,U=1").response(),
    Some(b"\x1B_Gi=2147483647,I=7,p=4;OK\x1B\\"),
  )
  let placements = collect_placements(graphics)
  guard placements.length() == 1 &&
    placements[0].image_id() == 2147483647U &&
    placements[0].is_virtual() else {
    fail("expected virtual display lookup by image number")
  }

  // Missing image returns ENOENT
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=p,i=99").response(),
    Some(b"\x1B_Gi=99;ENOENT: image not found\x1B\\"),
  )

  // Virtual placement with parent fails validation
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=p,i=2147483647,U=1,P=1").response(),
    Some(
      b"\x1B_Gi=2147483647;EINVAL: virtual placement cannot refer to a parent\x1B\\",
    ),
  )

  // Delete newest by image number and placement ID
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=n,I=7,p=4"))
  guard collect_placements(graphics).length() == 0 else {
    fail("expected newest delete to remove placement")
  }

  // Out-of-bounds cursor pin fails terminal state preparation
  assert_eq(
    run_kitty_apc(
      state,
      scrollback,
      b"Ga=p,i=2147483647",
      cursor_x=65535,
      cursor_y=0,
    ).response(),
    Some(b"\x1B_Gi=2147483647;EINVAL: failed to prepare terminal state\x1B\\"),
  )

  // Unimplemented delete selector (d=Z) stays no-op
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=Z,z=1"))
  guard graphics.image(2147483647U) is Some(_) else {
    fail("expected unimplemented delete selector to keep image")
  }
}
