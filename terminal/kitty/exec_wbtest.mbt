///|
test "kitty graphics exec/response quiet and transmit error branches" {
  let state = State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let grid = scrollback.active_grid()

  assert_eq(
    encode_kitty_response(Failures, Some(KittyGraphicsResponse::new(id=1U))),
    None,
  )
  assert_eq(
    encode_kitty_response(Ok, Some(KittyGraphicsResponse::new(id=1U))),
    None,
  )
  assert_eq(encode_kitty_response(No, Some(KittyGraphicsResponse::new())), None)
  assert_eq(
    encode_kitty_response(
      Ok,
      Some(KittyGraphicsResponse::new(id=2U, message=b"ERR")),
    ),
    Some(b"\x1B_Gi=2;ERR\x1B\\"),
  )

  let query_missing = KittyImageTransmission::new()
  query_missing.format = Rgb
  query_missing.width = 1U
  query_missing.height = 1U
  guard state.execute_query(query_missing, b"\x00\x01\x02").message ==
    b"EINVAL: image ID required" else {
    fail("expected query image-id validation")
  }

  let query_medium = KittyImageTransmission::new()
  query_medium.image_id = 1U
  query_medium.medium = File
  guard state.execute_query(query_medium, b"").message ==
    b"EINVAL: unsupported medium" else {
    fail("expected query medium validation")
  }

  let query_invalid = KittyImageTransmission::new()
  query_invalid.image_id = 2U
  query_invalid.format = Rgb
  query_invalid.width = 1U
  query_invalid.height = 1U
  guard state.execute_query(query_invalid, b"\x00").message ==
    b"EINVAL: invalid data" else {
    fail("expected query payload validation")
  }

  let conflicting = KittyImageTransmission::new()
  conflicting.image_id = 1U
  conflicting.image_number = 2U
  let (conflicting_quiet, conflicting_response, _) = state.execute_transmit(
    conflicting,
    No,
    None,
    b"",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard conflicting_quiet == No &&
    conflicting_response is Some(value) &&
    value.message == b"EINVAL: image ID and number are mutually exclusive" else {
    fail("expected mutually-exclusive transmit validation")
  }

  let chunked = KittyImageTransmission::new()
  chunked.format = Rgb
  chunked.width = 1U
  chunked.height = 1U
  chunked.image_id = 9U
  chunked.more_chunks = true
  let (chunk_quiet, chunk_response, _) = state.execute_transmit(
    chunked,
    Ok,
    None,
    b"\x00",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard chunk_quiet == Ok &&
    chunk_response is None &&
    state.loading is Some(loading_started) &&
    loading_started.quiet == Ok else {
    fail("expected initial chunked transmit state")
  }

  let continuation = KittyImageTransmission::new()
  continuation.more_chunks = true
  let (continuation_quiet, continuation_response, _) = state.execute_transmit(
    continuation,
    No,
    None,
    b"\x01",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard continuation_quiet == Ok &&
    continuation_response is None &&
    state.loading is Some(loading_continued) &&
    loading_continued.data.length() == 2 else {
    fail("expected continued chunk accumulation")
  }

  let final_chunk = KittyImageTransmission::new()
  let (final_quiet, final_response, _) = state.execute_transmit(
    final_chunk,
    Failures,
    None,
    b"",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard final_quiet == Failures &&
    final_response is Some(value) &&
    value.message == b"EINVAL: invalid data" &&
    state.loading is None else {
    fail("expected final chunk validation error")
  }

  let unsupported = KittyImageTransmission::new()
  unsupported.medium = File
  let (_, unsupported_response, _) = state.execute_transmit(
    unsupported,
    No,
    None,
    b"",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard unsupported_response is Some(value) &&
    value.message == b"EINVAL: unsupported medium" else {
    fail("expected transmit header validation")
  }

  let invalid_fresh = KittyImageTransmission::new()
  invalid_fresh.format = Rgb
  invalid_fresh.width = 1U
  invalid_fresh.height = 1U
  invalid_fresh.image_id = 10U
  let (_, invalid_fresh_response, _) = state.execute_transmit(
    invalid_fresh,
    No,
    None,
    b"\x00",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard invalid_fresh_response is Some(value) &&
    value.message == b"EINVAL: invalid data" else {
    fail("expected non-chunked transmit payload validation")
  }

  let implicit = KittyImageTransmission::new()
  implicit.format = Rgb
  implicit.width = 1U
  implicit.height = 1U
  let (_, implicit_response, _) = state.execute_transmit(
    implicit,
    No,
    None,
    b"\x00\x01\x02",
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard implicit_response is Some(value) &&
    value.empty() &&
    state.images().length() >= 1 &&
    state.images()[state.images().length() - 1].implicit_id else {
    fail("expected implicit-id transmit behavior")
  }
}

///|
test "kitty graphics exec/display and delete edge branches" {
  let state = State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  let grid = scrollback.active_grid()
  state.add_image(sample_kitty_image(id=3U, number=7U, transmit_seq=4UL))

  let missing = KittyImageDisplay::new()
  guard state.execute_display(
      missing,
      grid~,
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=0U,
      height_px=0U,
    ).0.message ==
    b"EINVAL: image ID or number required" else {
    fail("expected display identity validation")
  }

  let by_number = KittyImageDisplay::new()
  by_number.image_number = 7U
  by_number.virtual_placement = true
  by_number.placement_id = 4U
  let (by_number_result, _) = state.execute_display(
    by_number,
    grid~,
    scrollback~,
    cursor_x=0,
    cursor_y=0,
    width_px=0U,
    height_px=0U,
  )
  guard by_number_result.id == 3U &&
    state.placements().length() == 1 &&
    state.placements()[0].is_virtual() else {
    fail("expected display lookup by image number")
  }

  let absent = KittyImageDisplay::new()
  absent.image_id = 99U
  guard state.execute_display(
      absent,
      grid~,
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=0U,
      height_px=0U,
    ).0.message ==
    b"ENOENT: image not found" else {
    fail("expected display missing-image validation")
  }

  let parented = KittyImageDisplay::new()
  parented.image_id = 3U
  parented.virtual_placement = true
  parented.parent_id = 1U
  guard state.execute_display(
      parented,
      grid~,
      scrollback~,
      cursor_x=0,
      cursor_y=0,
      width_px=0U,
      height_px=0U,
    ).0.message ==
    b"EINVAL: virtual placement cannot refer to a parent" else {
    fail("expected display parent validation")
  }

  state.execute_delete(
    Newest({ delete: false, image_number: 7U, placement_id: 4U, }),
    scrollback,
  )
  guard state.placements().length() == 0 else {
    fail("expected newest delete helper usage")
  }

  let pinned = KittyImageDisplay::new()
  pinned.image_id = 3U
  guard state.execute_display(
      pinned,
      grid~,
      scrollback~,
      cursor_x=65535,
      cursor_y=0,
      width_px=0U,
      height_px=0U,
    ).0.message ==
    b"EINVAL: failed to prepare terminal state" else {
    fail("expected cursor-pin validation")
  }

  state.execute_delete(Z({ delete: true, z: 1, }), scrollback)
  guard state.images().length() == 1 else {
    fail("expected unimplemented delete selectors to stay no-op")
  }
}
