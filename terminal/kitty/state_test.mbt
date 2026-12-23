///|
test "kitty graphics state/image replacement and newest lookup" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=800U,
      height_px=480U,
    )
  })

  // Allocate two images sharing number I=7; second (2147483648U) is newest.
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,I=7,f=24,s=1,v=1;QUFB").response(),
    Some(b"\x1B_Gi=2147483647,I=7;OK\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,I=7,f=24,s=1,v=1;QkJC").response(),
    Some(b"\x1B_Gi=2147483648,I=7;OK\x1B\\"),
  )
  // Replace explicit ID=1 with updated data
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=1,f=24,s=1,v=1;QUFB").response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=1,f=24,s=1,v=1;Q0ND").response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )

  guard graphics.image(1U) is Some(replaced) && replaced.data() == b"CCC" else {
    fail("expected image replacement by id")
  }
  // Display by I=7 resolves to the newest image (2147483648U)
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=p,I=7,U=1").response(),
    Some(b"\x1B_Gi=2147483648,I=7;OK\x1B\\"),
  )
}

///|
test "kitty graphics state/internal and external placements" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(3, 10, 10)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=100U,
      height_px=60U,
    )
  })
  ignore(run_kitty_apc(state, scrollback, b"Ga=t,i=1,f=24,s=1,v=1;QUFB"))

  // Two internal placements (p=0) get distinct internal IDs 0 and 1
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1"))
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1"))
  // External placement p=9 (virtual) then replaced by p=9 (pinned, c=2, r=1)
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=9,U=1"))
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=9,c=2,r=1"))

  let placements = collect_placements(graphics)
  guard placements.length() == 3 &&
    placements[0].placement_id() == 0U &&
    placements[1].placement_id() == 1U &&
    placements[2].placement_id() == 9U &&
    !placements[2].is_virtual() &&
    placements[2].columns() == 2U &&
    placements[2].rows() == 1U else {
    fail("expected internal auto-ids and external placement replacement")
  }
}

///|
test "kitty graphics state/delete helpers" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(3, 10, 10)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=100U,
      height_px=60U,
    )
  })

  ignore(run_kitty_apc(state, scrollback, b"Ga=T,i=1,p=4,f=24,s=1,v=1;QUFB"))
  ignore(run_kitty_apc(state, scrollback, b"Ga=T,I=2,p=5,f=24,s=1,v=1;QkJC"))
  let second_id = 2147483647U

  // Deleting an unrelated placement on image 2 with d=I keeps the still-used image
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=I,i=2147483647,p=99"))
  guard graphics.image(second_id) is Some(_) else {
    fail("expected used image to remain present")
  }

  // Delete placement p=4 on image 1 with d=I frees now-unused image 1
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=I,i=1,p=4"))
  guard collect_placements(graphics).length() == 1 && graphics.image(1U) is None else {
    fail("expected delete-by-id with delete-unused")
  }

  // Non-deleting newest delete d=n removes placement while keeping image 2
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=n,I=2"))
  guard collect_placements(graphics).length() == 0 &&
    graphics.image(second_id) is Some(_) else {
    fail("expected newest delete to keep image when requested")
  }

  // d=A clears all images and placements
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=A"))
  guard graphics.image(second_id) is None &&
    collect_placements(graphics).length() == 0 else {
    fail("expected delete-all to clear state")
  }
}

///|
test "kitty graphics state/png decoding validation and geometry" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=800U,
      height_px=480U,
    )
  })

  // Malformed PNG bytes return invalid data
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=2,f=100;UVVKRA==").response(),
    Some(b"\x1B_Gi=2;EINVAL: invalid data\x1B\\"),
  )

  // Valid 1x1 semi-transparent NRGBA PNG decodes to straight RGBA out of the box
  let rgba_src = @images.NRGBA::new(@images.rect(0, 0, 1, 1))
  rgba_src.pix[0] = b'\x10'
  rgba_src.pix[1] = b'\x20'
  rgba_src.pix[2] = b'\x30'
  rgba_src.pix[3] = b'\x40'
  let png_bytes = @png.encode(NRGBA(rgba_src))
  let png_cmd = Buffer()
  png_cmd.write_bytesview(b"Ga=t,i=2,f=100;")
  png_cmd.write_bytesview(@utf8.encode(@base64.encode(png_bytes)))
  assert_eq(
    run_kitty_apc(state, scrollback, png_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=2;OK\x1B\\"),
  )
  guard graphics.image(2U) is Some(png_image) &&
    png_image.width() == 1U &&
    png_image.height() == 1U &&
    png_image.format() == Rgba &&
    png_image.data() == b"\x10\x20\x30\x40" else {
    fail("expected built-in png decoder to produce straight RGBA pixels")
  }

  // Opaque RGB, 16-bit NRGBA64 (preserving straight RGB at alpha=0), and Grayscale PNGs
  let rgb_src = @images.RGBA::new(@images.rect(0, 0, 2, 1))
  rgb_src.pix[0] = b'\xAA'
  rgb_src.pix[1] = b'\xBB'
  rgb_src.pix[2] = b'\xCC'
  rgb_src.pix[3] = b'\xFF'
  rgb_src.pix[4] = b'\x01'
  rgb_src.pix[5] = b'\x02'
  rgb_src.pix[6] = b'\x03'
  rgb_src.pix[7] = b'\xFF'
  let rgb_png_cmd = Buffer()
  rgb_png_cmd.write_bytesview(b"Ga=t,i=15,f=100;")
  rgb_png_cmd.write_bytesview(
    @utf8.encode(@base64.encode(@png.encode(RGBA(rgb_src)))),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, rgb_png_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=15;OK\x1B\\"),
  )
  guard graphics.image(15U) is Some(rgb_png_img) &&
    rgb_png_img.width() == 2U &&
    rgb_png_img.height() == 1U &&
    rgb_png_img.format() == Rgba &&
    rgb_png_img.data() == b"\xAA\xBB\xCC\xFF\x01\x02\x03\xFF" else {
    fail("expected opaque RGB PNG to decode to RGBA")
  }

  let nrgba64_src = @images.NRGBA64::new(@images.rect(0, 0, 1, 1))
  nrgba64_src.pix[0] = b'\x12'
  nrgba64_src.pix[1] = b'\x34'
  nrgba64_src.pix[2] = b'\x56'
  nrgba64_src.pix[3] = b'\x78'
  nrgba64_src.pix[4] = b'\x9A'
  nrgba64_src.pix[5] = b'\xBC'
  nrgba64_src.pix[6] = b'\x00'
  nrgba64_src.pix[7] = b'\x00'
  let nrgba64_cmd = Buffer()
  nrgba64_cmd.write_bytesview(b"Ga=t,i=16,f=100;")
  nrgba64_cmd.write_bytesview(
    @utf8.encode(@base64.encode(@png.encode(NRGBA64(nrgba64_src)))),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, nrgba64_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=16;OK\x1B\\"),
  )
  guard graphics.image(16U) is Some(nrgba64_img) &&
    nrgba64_img.data() == b"\x12\x56\x9A\x00" else {
    fail("expected 16-bit NRGBA64 PNG to preserve straight RGB high bytes")
  }

  let gray_src = @images.Gray::new(@images.rect(0, 0, 2, 1))
  gray_src.pix[0] = b'\x2A'
  gray_src.pix[1] = b'\xE0'
  let gray_cmd = Buffer()
  gray_cmd.write_bytesview(b"Ga=t,i=17,f=100;")
  gray_cmd.write_bytesview(
    @utf8.encode(@base64.encode(@png.encode(Gray(gray_src)))),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, gray_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=17;OK\x1B\\"),
  )
  guard graphics.image(17U) is Some(gray_img) &&
    gray_img.data() == b"\x2A\x2A\x2A\xFF\xE0\xE0\xE0\xFF" else {
    fail("expected grayscale PNG to expand to RGBA")
  }

  // Oversized PNG headers are rejected before decoding (width > 10000 and RGBA > storage limit)
  assert_eq(
    run_kitty_apc(
      state, scrollback, b"Ga=t,i=3,f=100;iVBORw0KGgoAAAANSUhEUgAAJxEAAAABCAYAAACXHN81AAAAAElFTkSuQmCC",
    ).response(),
    Some(b"\x1B_Gi=3;EINVAL: dimensions too large\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(
      state, scrollback, b"Ga=t,i=3,f=100;iVBORw0KGgoAAAANSUhEUgAAIygAACMoCAYAAABt1XK6AAAAAElFTkSuQmCC",
    ).response(),
    Some(b"\x1B_Gi=3;EINVAL: dimensions too large\x1B\\"),
  )

  // Validation error messages: invalid zlib, missing dims, oversized dims, medium
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=4,o=z,f=24,s=1,v=1;QUFB").response(),
    Some(b"\x1B_Gi=4;EINVAL: invalid data\x1B\\"),
  )
  // Valid zlib-compressed 2x1 RGBA transmission (single-shot + chunked + output limit)
  let raw_rgba = b"\xff\x00\x00\x80\x00\xff\x00\xff"
  let z_rgba = @zlib.compress(raw_rgba)
  let z_b64 = @utf8.encode(@base64.encode(z_rgba))
  let z_cmd = Buffer()
  z_cmd.write_bytesview(b"Ga=t,i=11,o=z,f=32,s=2,v=1;")
  z_cmd.write_bytesview(z_b64)
  assert_eq(
    run_kitty_apc(state, scrollback, z_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=11;OK\x1B\\"),
  )
  guard graphics.image(11U) is Some(z_img) &&
    z_img.width() == 2U &&
    z_img.height() == 1U &&
    z_img.format() == Rgba &&
    z_img.compression() == None &&
    z_img.data() == raw_rgba else {
    fail("expected zlib-compressed RGBA image to decompress cleanly")
  }
  // Multi-chunk zlib transmission
  let split = z_b64.length() / 2
  let chunk1 = Buffer()
  chunk1.write_bytesview(b"Ga=t,i=12,o=z,f=32,s=2,v=1,m=1;")
  chunk1.write_bytesview(z_b64[:split])
  let chunk2 = Buffer()
  chunk2.write_bytesview(b"Ga=t,m=0;")
  chunk2.write_bytesview(z_b64[split:])
  assert_eq(
    run_kitty_apc(state, scrollback, chunk1.to_bytes()).response(),
    None,
  )
  assert_eq(
    run_kitty_apc(state, scrollback, chunk2.to_bytes()).response(),
    Some(b"\x1B_Gi=12;OK\x1B\\"),
  )
  guard graphics.image(12U) is Some(z_chunk_img) &&
    z_chunk_img.data() == raw_rgba else {
    fail("expected chunked zlib transmission to decompress cleanly")
  }
  // Output exceeding expected dimensions (1x1 RGBA = 4 bytes, payload is 8 bytes) fails
  let bomb_cmd = Buffer()
  bomb_cmd.write_bytesview(b"Ga=t,i=13,o=z,f=32,s=1,v=1;")
  bomb_cmd.write_bytesview(z_b64)
  assert_eq(
    run_kitty_apc(state, scrollback, bomb_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=13;EINVAL: invalid data\x1B\\"),
  )
  // Valid zlib-compressed PNG transmission
  let z_png = @zlib.compress(png_bytes)
  let z_png_cmd = Buffer()
  z_png_cmd.write_bytesview(b"Ga=t,i=14,o=z,f=100;")
  z_png_cmd.write_bytesview(@utf8.encode(@base64.encode(z_png)))
  assert_eq(
    run_kitty_apc(state, scrollback, z_png_cmd.to_bytes()).response(),
    Some(b"\x1B_Gi=14;OK\x1B\\"),
  )
  guard graphics.image(14U) is Some(z_png_img) &&
    z_png_img.data() == b"\x10\x20\x30\x40" else {
    fail("expected zlib-compressed PNG transmission to decompress and decode")
  }
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=4;").response(),
    Some(b"\x1B_Gi=4;EINVAL: dimensions required\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=4,f=24,s=10001,v=1;").response(),
    Some(b"\x1B_Gi=4;EINVAL: dimensions too large\x1B\\"),
  )
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=4,t=f").response(),
    Some(b"\x1B_Gi=4;EINVAL: unsupported medium\x1B\\"),
  )

  // 4x2 RGB image (24 bytes = "AAAAAAAAAAAAAAAAAAAAAAAA" base64 -> 32 'A's)
  assert_eq(
    run_kitty_apc(
      state, scrollback, b"Ga=t,i=1,f=24,s=4,v=2;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
    ).response(),
    Some(b"\x1B_Gi=1;OK\x1B\\"),
  )
  // Source rect clamping & explicit source height
  ignore(
    run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=1,x=1,y=0,w=2,X=5,Y=3,z=-1"),
  )
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=2,U=1,h=1"))
  // Native pixel size & ceil grid sizing with offsets
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=3,U=1,X=5,Y=3"))
  // Out-of-bounds source_x -> zero pixel size
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=4,U=1,x=4,c=1"))
  // Width-only aspect ratio scaling (4x2 image, 10px cell width -> 2 cols = 20x10)
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=5,U=1,c=2"))
  // Explicit cols & rows sizing (c=3, r=2 -> 30x40)
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=6,U=1,c=3,r=2"))
  // Explicit cols=2, rows=3 with OOB source -> 20x60
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=7,U=1,x=4,y=2,c=2,r=3"))
  // Height-only aspect ratio scaling with offsets (r=2 -> 40px high, 80px wide; +1/+2 offset -> 9x3 grid)
  ignore(run_kitty_apc(state, scrollback, b"Ga=p,i=1,p=8,X=1,Y=2,r=2"))

  let placements = collect_placements(graphics)
  guard placements.length() == 8 else {
    fail("expected 8 placements for geometry checks")
  }

  let s0 = placements[0].source_rect()
  guard s0.x() == 1U && s0.y() == 0U && s0.width() == 2U && s0.height() == 2U else {
    fail("expected source-rect clamping")
  }
  guard placements[1].source_rect().height() == 1U else {
    fail("expected explicit source height")
  }
  let p2 = placements[2].pixel_size()
  let g2 = placements[2].grid_size()
  guard p2.width() == 4U &&
    p2.height() == 2U &&
    g2.cols() == 1U &&
    g2.rows() == 1U else {
    fail("expected native pixel size and ceil grid size")
  }
  let p3 = placements[3].pixel_size()
  guard p3.width() == 0U && p3.height() == 0U else {
    fail("expected zero-sized source rect handling")
  }
  let p4 = placements[4].pixel_size()
  guard p4.width() == 20U && p4.height() == 10U else {
    fail("expected width-only aspect sizing")
  }
  let g5 = placements[5].grid_size()
  guard g5.cols() == 3U && g5.rows() == 2U else {
    fail("expected explicit grid sizing")
  }
  let p6 = placements[6].pixel_size()
  guard placements[6].is_virtual() && p6.width() == 20U && p6.height() == 60U else {
    fail("expected explicit row and column pixel sizing")
  }
  let p7 = placements[7].pixel_size()
  let g7 = placements[7].grid_size()
  guard !placements[7].is_virtual() &&
    p7.height() == 40U &&
    p7.width() == 80U &&
    g7.cols() == 9U &&
    g7.rows() == 3U else {
    fail("expected height-only aspect and ceil grid sizing with offsets")
  }

  // Zero-dimension terminal metrics yield zero pixel/grid sizes
  let zero_graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=0U,
      height_px=0U,
    )
  })
  let zero_placements = collect_placements(zero_graphics)
  guard zero_placements[4].grid_size().cols() == 0U &&
    zero_placements[4].grid_size().rows() == 0U &&
    zero_placements[6].pixel_size().width() == 0U &&
    zero_placements[6].pixel_size().height() == 0U else {
    fail("expected zero-dimension metrics to clamp sizes")
  }
}

///|
test "kitty graphics state/full reset clears images placements and pending chunks" {
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(3, 10, 10)
  let graphics = state.view(screen=Primary, metrics=fn() {
    @kitty.ScreenMetrics::new(
      grid=scrollback.active_grid(),
      scrollback~,
      width_px=100U,
      height_px=60U,
    )
  })

  ignore(run_kitty_apc(state, scrollback, b"Ga=T,i=5,f=24,s=1,v=1;QUFB"))
  // Start a pending chunked transmission
  ignore(run_kitty_apc(state, scrollback, b"Ga=t,i=6,f=24,s=1,v=1,m=1;QQ=="))

  state.full_reset(scrollback)
  guard graphics.image(5U) is None && collect_placements(graphics).length() == 0 else {
    fail("expected full reset to clear images and placements")
  }
  // Pending chunked transmission was cleared, so a continuation fails dimensions check
  assert_eq(
    run_kitty_apc(state, scrollback, b"Ga=t,i=6,m=0;QQ==").response(),
    Some(b"\x1B_Gi=6;EINVAL: dimensions required\x1B\\"),
  )

  // No-op deletes on empty state remain safe
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=n,I=99"))
  ignore(run_kitty_apc(state, scrollback, b"Ga=d,d=a"))
  guard collect_placements(graphics).length() == 0 else {
    fail("expected no-op deletes on empty state")
  }
}
