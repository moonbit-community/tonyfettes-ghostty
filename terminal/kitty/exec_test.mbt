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

  // Store image with number I=7 (allocates lowest free positive id 1U)
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,I=7,f=24,s=1,v=1;QUFB").response(),
    Some(b"\x1B_Gi=1,I=7;OK\x1B\\"),
  )

  // Display with neither image ID nor number emits no addressed response
  assert_eq(run_kitty_apc(state, scrollback, b"Ga=p").response(), None)
  guard collect_placements(graphics).length() == 0 else {
    fail("expected unaddressed display not to create placement")
  }

  // Display by image number I=7 as virtual placement
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=p,I=7,p=4,U=1").response(),
    Some(b"\x1B_Gi=1,I=7,p=4;OK\x1B\\"),
  )
  let placements = collect_placements(graphics)
  guard placements.length() == 1 &&
    placements[0].image_id() == 1U &&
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
    run_kitty_apc(state, scrollback, b"Ga=p,i=1,U=1,P=1").response(),
    Some(b"\x1B_Gi=1;EINVAL: virtual placement cannot refer to a parent\x1B\\"),
  )

  // Delete newest by image number and placement ID
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=n,I=7,p=4"))
  guard collect_placements(graphics).length() == 0 else {
    fail("expected newest delete to remove placement")
  }

  // Out-of-bounds cursor pin fails terminal state preparation
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=p,i=1", cursor_x=65535, cursor_y=0).response(),
    Some(b"\x1B_Gi=1;EINVAL: failed to prepare terminal state\x1B\\"),
  )

  // Unimplemented delete selector (d=Z) stays no-op
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=Z,z=1"))
  guard graphics.image(1U) is Some(_) else {
    fail("expected unimplemented delete selector to keep image")
  }
}

///|
test "kitty graphics exec/sans-io external mediums query transmit and errors" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let mediums = @kitty.MediumSupport::new(
    file=true,
    temporary_file=true,
    shared_memory=true,
  )
  let graphics = state.view(
    screen=Primary,
    metrics=fn() {
      @kitty.ScreenMetrics::new(
        grid=scrollback.active_grid(),
        scrollback~,
        width_px=800U,
        height_px=480U,
      )
    },
    mediums~,
  )
  guard graphics.supports_file_medium() &&
    graphics.supports_temporary_file_medium() &&
    graphics.supports_shared_memory_medium() else {
    fail("expected configured medium capabilities on graphics view")
  }

  // Selective capability rejects disabled medium immediately without suspending.
  let file_only = @kitty.MediumSupport::new(file=true)
  guard parse_kitty_apc(b"Ga=q,t=s,f=32,i=1,s=1,v=1;L2tpdHR5LXNobS0x")
    is Some(shm_probe) else {
    fail("expected valid shm probe command")
  }
  match
    state.execute_step(
      shm_probe,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums=file_only,
    ) {
    Done(res) =>
      assert_eq(
        res.response(),
        Some(b"\x1B_Gi=1;EINVAL: unsupported medium\x1B\\"),
      )
    NeedMedium(_) => fail("disabled medium must not suspend")
  }

  // Query on t=s suspends, returns OK on complete_medium without storing image.
  guard state.execute_step(
      shm_probe,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(shm_pending) else {
    fail("expected shm query to suspend")
  }
  let shm_req = shm_pending.request()
  assert_eq(shm_req.medium(), SharedMemory)
  assert_eq(shm_req.path(), b"/kitty-shm-1")
  assert_eq(shm_req.offset(), 0U)
  // Uncompressed 1x1 RGBA shm derives exact 4-byte pixel size when S=0.
  assert_eq(shm_req.size(), 4U)
  assert_eq(shm_req.max_bytes(), graphics.image_storage_limit())
  let query_res = state.complete_medium(
    shm_pending,
    b"\x01\x02\x03\x04",
    grid=scrollback.active_grid(),
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=800U,
    height_px=480U,
  )
  assert_eq(query_res.response(), Some(b"\x1B_Gi=1;OK\x1B\\"))
  assert_eq(graphics.image(1U), None)

  // Pre-pause validation rejects empty path and NUL byte in path immediately.
  for
    bad_apc in [
      b"Ga=t,t=f,f=32,i=2,s=1,v=1;", b"Ga=t,t=f,f=32,i=2,s=1,v=1;YQB+",
    ] {
    guard parse_kitty_apc(bad_apc) is Some(cmd) else {
      fail("expected parseable command for \{bad_apc}")
    }
    match
      state.execute_step(
        cmd,
        grid=scrollback.active_grid(),
        scrollback~,
        cursor_x=0,
        cursor_y=0,
        width_px=800U,
        height_px=480U,
        mediums~,
      ) {
      Done(res) =>
        assert_eq(res.response(), Some(b"\x1B_Gi=2;EINVAL: invalid data\x1B\\"))
      NeedMedium(_) => fail("invalid path must fail before suspending")
    }
  }

  // Declared size S > storage limit fails with EFBIG before suspending.
  guard parse_kitty_apc(b"Ga=t,t=f,f=32,i=2,s=1,v=1,S=320000001;L3RtcC9pbWc=")
    is Some(oversized_cmd) else {
    fail("expected oversized S command to parse")
  }
  match
    state.execute_step(
      oversized_cmd,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    ) {
    Done(res) =>
      assert_eq(
        res.response(),
        Some(b"\x1B_Gi=2;EFBIG: image data too large\x1B\\"),
      )
    NeedMedium(_) => fail("oversized S must fail before suspending")
  }

  // Offset/size metadata and zlib-compressed t=t transmit-and-display.
  let raw_rgba = b"\xff\x00\x00\x80\x00\xff\x00\xff"
  let z_rgba = @zlib.compress(raw_rgba)
  let z_len = z_rgba.length().reinterpret_as_uint()
  let tx_apc = @utf8.encode(
    "Ga=T,t=t,f=32,o=z,i=5,p=6,s=2,v=1,O=16,S=\{z_len},c=2,r=1;L3RtcC9pbWc=",
  )
  guard parse_kitty_apc(tx_apc) is Some(tx_cmd) else {
    fail("expected valid temp-file transmit command")
  }
  guard state.execute_step(
      tx_cmd,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(tx_pending) else {
    fail("expected temp-file transmit to suspend")
  }
  let tx_req = tx_pending.request()
  assert_eq(tx_req.medium(), TemporaryFile)
  assert_eq(tx_req.path(), b"/tmp/img")
  assert_eq(tx_req.offset(), 16U)
  assert_eq(tx_req.size(), z_len)
  let tx_res = state.complete_medium(
    tx_pending,
    z_rgba,
    grid=scrollback.active_grid(),
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=800U,
    height_px=480U,
  )
  assert_eq(tx_res.response(), Some(b"\x1B_Gi=5,p=6;OK\x1B\\"))
  guard tx_res.cursor_advance() is Some(advance) &&
    advance.cols() == 2U &&
    advance.index_rows() == 1 else {
    fail("expected cursor advance on completed a=T")
  }
  guard graphics.image(5U) is Some(img) && img.data() == raw_rgba else {
    fail("expected decompressed image data in state")
  }

  // Host error mapping for all MediumError variants and quiet modes.
  let error_cases : Array[(Bytes, @kitty.MediumError, Bytes)] = [
    (
      b"Ga=q,t=f,f=32,i=10,s=1,v=1;L3RtcC9pbWc=",
      NotFound,
      b"\x1B_Gi=10;ENOENT: file not found\x1B\\",
    ),
    (
      b"Ga=q,t=s,f=32,i=11,s=1,v=1;L2tpdHR5LXNobS0x",
      NotFound,
      b"\x1B_Gi=11;ENOENT: shared memory object not found\x1B\\",
    ),
    (
      b"Ga=q,t=t,f=32,i=12,s=1,v=1;L3RtcC9pbWc=",
      PermissionDenied,
      b"\x1B_Gi=12;EACCES: permission denied\x1B\\",
    ),
    (
      b"Ga=q,t=f,f=32,i=13,s=1,v=1;L3RtcC9pbWc=",
      TooLarge,
      b"\x1B_Gi=13;EFBIG: image data too large\x1B\\",
    ),
    (
      b"Ga=q,t=f,f=32,i=14,s=1,v=1;L3RtcC9pbWc=",
      IoError,
      b"\x1B_Gi=14;EIO: failed to read medium\x1B\\",
    ),
    (
      b"Ga=q,t=f,f=32,i=15,s=1,v=1;L3RtcC9pbWc=",
      Unsupported,
      b"\x1B_Gi=15;EINVAL: unsupported medium\x1B\\",
    ),
  ]
  for entry in error_cases {
    guard parse_kitty_apc(entry.0) is Some(cmd) else {
      fail("expected error case command to parse")
    }
    guard state.execute_step(
        cmd,
        grid=scrollback.active_grid(),
        scrollback~,
        cursor_x=0,
        cursor_y=0,
        width_px=800U,
        height_px=480U,
        mediums~,
      )
      is NeedMedium(pending) else {
      fail("expected error case to suspend")
    }
    assert_eq(
      state.fail_medium(pending, entry.1, scrollback~).response(),
      Some(entry.2),
    )
  }

  // q=2 suppresses error responses.
  guard parse_kitty_apc(b"Ga=q,q=2,t=f,f=32,i=16,s=1,v=1;L3RtcC9pbWc=")
    is Some(quiet_cmd) else {
    fail("expected quiet command to parse")
  }
  guard state.execute_step(
      quiet_cmd,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(quiet_pending) else {
    fail("expected quiet command to suspend")
  }
  assert_eq(
    state.fail_medium(quiet_pending, NotFound, scrollback~).response(),
    None,
  )
}

///|
test "kitty graphics exec/external medium protocol edge cases" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let mediums = @kitty.MediumSupport::all()
  let graphics = state.view(
    screen=Primary,
    metrics=fn() {
      @kitty.ScreenMetrics::new(
        grid=scrollback.active_grid(),
        scrollback~,
        width_px=800U,
        height_px=480U,
      )
    },
    mediums~,
  )

  // 1. Conflicting i and I on query must fail before suspending.
  guard parse_kitty_apc(b"Ga=q,i=1,I=2,t=f,f=24,s=1,v=1;L3RtcC9pbWc=")
    is Some(conflict_q) else {
    fail("expected conflicting query to parse")
  }
  match
    state.execute_step(
      conflict_q,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    ) {
    Done(res) =>
      assert_eq(
        res.response(),
        Some(
          b"\x1B_Gi=1,I=2;EINVAL: image ID and number are mutually exclusive\x1B\\",
        ),
      )
    NeedMedium(_) => fail("conflicting i/I query must not suspend")
  }

  // 2. Uncompressed RGB shm derives size=3 (ignoring padding); compressed/PNG shm keeps size=0.
  guard parse_kitty_apc(b"Ga=q,t=s,f=24,i=2,s=1,v=1;L2tpdHR5LXNobS0x")
    is Some(rgb_shm_q) else {
    fail("expected RGB shm query to parse")
  }
  guard state.execute_step(
      rgb_shm_q,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(rgb_pending) else {
    fail("expected RGB shm query to suspend")
  }
  assert_eq(rgb_pending.request().size(), 3U)
  assert_eq(
    state
    .complete_medium(
      rgb_pending,
      b"\x01\x02\x03",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=2;OK\x1B\\"),
  )

  guard parse_kitty_apc(b"Ga=q,t=s,o=z,f=24,i=3,s=1,v=1;L2tpdHR5LXNobS0x")
    is Some(z_shm_q) else {
    fail("expected compressed shm query to parse")
  }
  guard state.execute_step(
      z_shm_q,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(z_pending) else {
    fail("expected compressed shm query to suspend")
  }
  assert_eq(z_pending.request().size(), 0U)
  ignore(state.fail_medium(z_pending, NotFound, scrollback~))

  // 3. Exact declared size S is enforced: S=4 with 3 bytes fails with EINVAL.
  guard parse_kitty_apc(b"Ga=t,t=f,f=24,i=4,s=1,v=1,S=4;L3RtcC9pbWc=")
    is Some(exact_s_cmd) else {
    fail("expected S=4 file transmit to parse")
  }
  guard state.execute_step(
      exact_s_cmd,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(exact_pending) &&
    exact_pending.request().size() == 4U else {
    fail("expected S=4 file transmit to suspend with size=4")
  }
  assert_eq(
    state
    .complete_medium(
      exact_pending,
      b"\x01\x02\x03",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=4;EINVAL: invalid data\x1B\\"),
  )
  assert_eq(graphics.image(4U), None)

  // 4. Non-direct transmission abandons an in-progress direct chunked load.
  ignore(
    run_kitty_apc(state, scrollback, b"Ga=t,t=d,f=24,i=8,s=1,v=1,m=1;QQ=="),
  )
  guard parse_kitty_apc(b"Ga=t,t=f,f=24,i=9,s=1,v=1;L3RtcC9pbWc=")
    is Some(file_after_chunk) else {
    fail("expected file transmit after chunk to parse")
  }
  guard state.execute_step(
      file_after_chunk,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(after_chunk_pending) &&
    after_chunk_pending.request().path() == b"/tmp/img" else {
    fail("expected external transmit to abandon chunked load and suspend")
  }
  assert_eq(
    state
    .complete_medium(
      after_chunk_pending,
      b"XYZ",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=9;OK\x1B\\"),
  )
  assert_eq(graphics.image(8U), None)
  guard graphics.image(9U) is Some(img9) && img9.data() == b"XYZ" else {
    fail("expected abandoned chunk to let image 9 load cleanly")
  }

  // 5. Replacing an explicit image ID deletes old placements on both success and failure.
  ignore(
    run_kitty_apc(state, scrollback, b"Ga=T,t=d,f=24,i=20,p=3,s=1,v=1;QUFB"),
  )
  assert_eq(collect_placements(graphics).length(), 1)

  // Query on i=20 must NOT remove image 20 or its placement.
  guard parse_kitty_apc(b"Ga=q,t=f,f=24,i=20,s=1,v=1;L3RtcC9pbWc=")
    is Some(query20) else {
    fail("expected query on i=20 to parse")
  }
  guard state.execute_step(
      query20,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(query20_pending) else {
    fail("expected query on i=20 to suspend")
  }
  ignore(state.fail_medium(query20_pending, NotFound, scrollback~))
  guard graphics.image(20U) is Some(_) &&
    collect_placements(graphics).length() == 1 else {
    fail("query must not remove existing image or placement")
  }

  // Successful file-backed a=t replacement removes old placement 3.
  guard parse_kitty_apc(b"Ga=t,t=f,f=24,i=20,s=1,v=1;L3RtcC9pbWc=")
    is Some(replace20) else {
    fail("expected replacement a=t on i=20 to parse")
  }
  guard state.execute_step(
      replace20,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(replace20_pending) else {
    fail("expected replacement a=t on i=20 to suspend")
  }
  assert_eq(
    state
    .complete_medium(
      replace20_pending,
      b"BBB",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=20;OK\x1B\\"),
  )
  guard graphics.image(20U) is Some(replaced20) &&
    replaced20.data() == b"BBB" &&
    collect_placements(graphics).length() == 0 else {
    fail("expected successful replacement to drop old placements")
  }

  // Failed file-backed replacement removes replaced image and its placements.
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=20,p=4;"))
  assert_eq(collect_placements(graphics).length(), 1)
  guard state.execute_step(
      replace20,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(replace20_pending2) else {
    fail("expected second replacement on i=20 to suspend")
  }
  assert_eq(
    state.fail_medium(replace20_pending2, NotFound, scrollback~).response(),
    Some(b"\x1B_Gi=20;ENOENT: file not found\x1B\\"),
  )
  guard graphics.image(20U) is None &&
    collect_placements(graphics).length() == 0 else {
    fail("expected failed replacement to delete old image and placements")
  }
}

///|
test "kitty graphics exec/stateless pending medium, direct replacements, and O(1) numbered IDs" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let mediums = @kitty.MediumSupport::all()
  let graphics = state.view(
    screen=Primary,
    metrics=fn() {
      @kitty.ScreenMetrics::new(
        grid=scrollback.active_grid(),
        scrollback~,
        width_px=800U,
        height_px=480U,
      )
    },
    mediums~,
  )

  // 1. Sequential execute_step calls return PendingMedium values completed in order.
  guard parse_kitty_apc(b"Ga=t,t=f,f=24,i=1,s=1,v=1;L3RtcC9pbWc=") is Some(cmd1) &&
    parse_kitty_apc(b"Ga=t,t=f,f=24,i=2,s=1,v=1;L3RtcC90dHk=") is Some(cmd2) else {
    fail("expected two file transmit commands to parse")
  }
  guard state.execute_step(
      cmd1,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(pending1) else {
    fail("expected first execute_step call to return PendingMedium")
  }
  assert_eq(pending1.request().path(), b"/tmp/img")
  assert_eq(
    state
    .complete_medium(
      pending1,
      b"AAA",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )
  guard state.execute_step(
      cmd2,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(pending2) else {
    fail("expected second execute_step call to return PendingMedium")
  }
  assert_eq(pending2.request().path(), b"/tmp/tty")
  assert_eq(
    state
    .complete_medium(
      pending2,
      b"BBB",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=2;OK\x1B\\"),
  )
  guard graphics.image(1U) is Some(img1) &&
    img1.data() == b"AAA" &&
    graphics.image(2U) is Some(img2) &&
    img2.data() == b"BBB" else {
    fail("expected both sequential pending mediums to complete cleanly")
  }

  // 2. Direct single-shot replacement of an assigned ID clears old placements.
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=3;"))
  assert_eq(collect_placements(graphics).length(), 1)
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,t=d,f=24,i=1,s=1,v=1;Q0ND").response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )
  guard graphics.image(1U) is Some(direct_rep) &&
    direct_rep.data() == b"CCC" &&
    collect_placements(graphics).length() == 0 else {
    fail("expected direct replacement a=t,i=1 to remove old placements")
  }

  // 3. Abandoning a chunked explicit-ID replacement deletes the old image and placement.
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=3;"))
  assert_eq(collect_placements(graphics).length(), 1)
  ignore(
    run_kitty_apc(state, scrollback, b"Ga=t,t=d,f=24,i=1,s=1,v=1,m=1;QQ=="),
  )
  guard state.execute_step(
      cmd2,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(pending2_again) else {
    fail("expected file transmit to abandon chunked replacement and suspend")
  }
  assert_eq(graphics.image(1U), None)
  assert_eq(collect_placements(graphics).length(), 0)
  assert_eq(
    state
    .complete_medium(
      pending2_again,
      b"BBB",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=2;OK\x1B\\"),
  )

  // 4. Preparation failure on explicit-ID replacement deletes old image and placement.
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=2,p=5;"))
  assert_eq(collect_placements(graphics).length(), 1)
  guard parse_kitty_apc(b"Ga=t,t=f,f=24,i=2,s=1,v=1;") is Some(bad_replace) else {
    fail("expected empty-path replacement command to parse")
  }
  match
    state.execute_step(
      bad_replace,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    ) {
    Done(res) =>
      assert_eq(res.response(), Some(b"\x1B_Gi=2;EINVAL: invalid data\x1B\\"))
    NeedMedium(_) => fail("empty path must fail before suspending")
  }
  guard graphics.image(2U) is None && collect_placements(graphics).length() == 0 else {
    fail(
      "expected preparation failure on replacement to delete image 2 and its placements",
    )
  }

  // 5. Implicit ID allocation skips IDs already occupied by explicit client images.
  ignore(
    run_kitty_apc(
      state, scrollback, b"Ga=T,t=d,f=24,i=2147483647,p=1,s=1,v=1;QUFB",
    ),
  )
  guard parse_kitty_apc(b"Ga=T,t=f,f=24,s=1,v=1;L3RtcC9pbWc=")
    is Some(implicit_file) else {
    fail("expected implicit-id file transmit to parse")
  }
  guard state.execute_step(
      implicit_file,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(implicit_pending) else {
    fail("expected implicit-id file transmit to suspend")
  }
  ignore(
    state.complete_medium(
      implicit_pending,
      b"ZZZ",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    ),
  )
  guard graphics.image(2147483647U) is Some(client_img) &&
    client_img.data() == b"AAA" &&
    graphics.image(2147483648U) is Some(auto_img) &&
    auto_img.data() == b"ZZZ" else {
    fail(
      "expected automatic ID allocation to skip occupied client ID 2147483647",
    )
  }

  // 6. Numbered external image allocates lowest free positive ID (1U), not 2147483649U.
  guard parse_kitty_apc(b"Ga=t,t=f,f=24,I=123,s=1,v=1;L3RtcC9pbWc=")
    is Some(numbered_file) else {
    fail("expected numbered external transmit to parse")
  }
  guard state.execute_step(
      numbered_file,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(numbered_pending) else {
    fail("expected numbered external transmit to suspend")
  }
  assert_eq(
    state
    .complete_medium(
      numbered_pending,
      b"NNN",
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=1,I=123;OK\x1B\\"),
  )

  // 7. Negative S / O values are rejected at parse time instead of defaulting to 0.
  for
    bad_range in [
      b"Ga=t,t=f,f=24,i=30,s=1,v=1,S=-1;L3RtcC9pbWc=", b"Ga=t,t=f,f=24,i=30,s=1,v=1,O=-3;L3RtcC9pbWc=",
      b"Ga=t,t=f,f=24,i=30,s=1,v=1,S=-1,O=-3;L3RtcC9pbWc=",
    ] {
    guard parse_kitty_apc(bad_range) is None else {
      fail("expected negative S/O to be rejected: \{bad_range}")
    }
  }

  // 8. External PNG with invalid/truncated payload is rejected without storing an image.
  let truncated_png = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x23\x28\x00\x00\x23\x28"
  guard parse_kitty_apc(b"Ga=t,t=f,f=100,i=31;L3RtcC9pbWc=") is Some(png_cmd) else {
    fail("expected png file transmit to parse")
  }
  guard state.execute_step(
      png_cmd,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
      mediums~,
    )
    is NeedMedium(png_pending) else {
    fail("expected png file transmit to suspend")
  }
  assert_eq(
    state
    .complete_medium(
      png_pending,
      truncated_png,
      grid=scrollback.active_grid(),
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=800U,
      height_px=480U,
    )
    .response(),
    Some(b"\x1B_Gi=31;EINVAL: invalid data\x1B\\"),
  )
  assert_eq(graphics.image(31U), None)

  // 9. Dense numbered allocations stay O(1) amortized (2,000 uploads).
  let dense = @kitty.State::new()
  let dense_scrollback = @screen.PageList::new(24, 80, 0)
  for expected_id in 1U..<=2000U {
    let res = run_kitty_apc(
      dense, dense_scrollback, b"Ga=t,I=1,f=24,s=1,v=1;QUFB",
    )
    if expected_id == 1U {
      assert_eq(res.response(), Some(b"\x1B_Gi=1,I=1;OK\x1B\\"))
    } else if expected_id == 2000U {
      assert_eq(res.response(), Some(b"\x1B_Gi=2000,I=1;OK\x1B\\"))
    }
  }

  // 10. Chunked replacement uses the initial chunk's image ID (not the final chunk's).
  let chunk_state = @kitty.State::new()
  let chunk_scrollback = @screen.PageList::new(24, 80, 0)
  let chunk_graphics = chunk_state.view(
    screen=Primary,
    metrics=fn() {
      @kitty.ScreenMetrics::new(
        grid=chunk_scrollback.active_grid(),
        scrollback=chunk_scrollback,
        width_px=800U,
        height_px=480U,
      )
    },
    mediums~,
  )
  ignore(
    run_kitty_apc(
      chunk_state, chunk_scrollback, b"Ga=T,t=d,f=24,i=1,p=1,s=1,v=1;QUFB",
    ),
  )
  ignore(
    run_kitty_apc(
      chunk_state, chunk_scrollback, b"Ga=T,t=d,f=24,i=2,p=2,s=1,v=1;QkJC",
    ),
  )
  assert_eq(collect_placements(chunk_graphics).length(), 2)
  // Normal final chunk with only m=0 clears old placements of i=1.
  ignore(
    run_kitty_apc(
      chunk_state, chunk_scrollback, b"Ga=t,t=d,f=24,i=1,s=1,v=1,m=1;Q0M=",
    ),
  )
  assert_eq(
    run_kitty_apc(chunk_state, chunk_scrollback, b"Gm=0;Qw==").response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )
  guard chunk_graphics.image(1U) is Some(c1) &&
    c1.data() == b"CCC" &&
    chunk_graphics.image(2U) is Some(_) &&
    collect_placements(chunk_graphics).length() == 1 else {
    fail("expected chunked replacement of i=1 to remove only i=1 placements")
  }
  // Final chunk specifying a different i=2 must NOT delete unrelated image 2.
  ignore(run_kitty_apc(chunk_state, chunk_scrollback, b"Ga=p,i=1,p=1;"))
  ignore(
    run_kitty_apc(
      chunk_state, chunk_scrollback, b"Ga=t,t=d,f=24,i=1,s=1,v=1,m=1;REQ=",
    ),
  )
  assert_eq(
    run_kitty_apc(chunk_state, chunk_scrollback, b"Gi=2,m=0;RA==").response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )
  guard chunk_graphics.image(1U) is Some(c1b) &&
    c1b.data() == b"DDD" &&
    chunk_graphics.image(2U) is Some(c2) &&
    c2.data() == b"BBB" &&
    collect_placements(chunk_graphics).length() == 1 else {
    fail("expected final chunk i=2 not to delete unrelated image 2")
  }
}
