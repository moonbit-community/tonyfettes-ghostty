///|
/// Cursor movement requested by a non-virtual Kitty placement display command.
struct CursorAdvance {
  index_rows : Int32
  pin : @screen.PageListPin
  cols : UInt32
}

///|
pub fn CursorAdvance::index_rows(self : CursorAdvance) -> Int32 {
  self.index_rows
}

///|
pub fn CursorAdvance::pin(self : CursorAdvance) -> @screen.PageListPin {
  self.pin
}

///|
pub fn CursorAdvance::cols(self : CursorAdvance) -> UInt32 {
  self.cols
}

///|
/// Pure outcome of executing one Kitty graphics command against `State`.
struct ExecResult {
  response : Bytes?
  cursor_advance : CursorAdvance?
}

///|
pub fn ExecResult::response(self : ExecResult) -> Bytes? {
  self.response
}

///|
pub fn ExecResult::cursor_advance(self : ExecResult) -> CursorAdvance? {
  self.cursor_advance
}

///|
fn encode_kitty_response(
  quiet : KittyGraphicsQuiet,
  response : KittyGraphicsResponse?,
) -> Bytes? {
  match response {
    Some(value) => {
      let should_write = match quiet {
        No => !value.empty()
        Ok => !value.ok()
        Failures => false
      }
      if should_write {
        let encoded = value.encode()
        if encoded.length() > 0 {
          Some(encoded)
        } else {
          None
        }
      } else {
        None
      }
    }
    None => None
  }
}

///|
/// Execute a parsed Kitty graphics APC command synchronously against this
/// screen's graphics state (direct in-band medium only), returning any PTY
/// response bytes and requested cursor advance.
pub fn State::execute(
  self : State,
  command : Command,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> ExecResult {
  match
    self.execute_step(
      command,
      grid~,
      scrollback~,
      cursor_x~,
      cursor_y~,
      width_px~,
      height_px~,
      mediums=MediumSupport::none(),
    ) {
    Done(result) => result
    NeedMedium(_) => { response: None, cursor_advance: None, }
  }
}

///|
/// Execute a parsed Kitty graphics APC command in Sans-IO mode.
///
/// When the command uses an external transmission medium (`t=f`, `t=t`, or
/// `t=s`) enabled in `mediums`, this validates the header and returns
/// `NeedMedium(pending)` without storing any pending state inside `State`.
/// Finish the returned `PendingMedium` with `complete_medium` or `fail_medium`
/// before executing any subsequent commands against the same `State` (unless
/// `State::full_reset` discards the suspended command). Interleaving multiple
/// in-flight `PendingMedium` operations or concurrent commands against the same
/// `State` is unsupported.
pub fn State::execute_step(
  self : State,
  command : Command,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
  mediums~ : MediumSupport = MediumSupport::none(),
) -> ExecStep {
  match command.control {
    Query(transmission) =>
      execute_query_step(transmission, command.quiet, command.data, mediums)
    Transmit(transmission) =>
      self.execute_transmit_step(
        transmission,
        command.quiet,
        None,
        command.data,
        mediums,
        grid~,
        scrollback~,
        cursor_x~,
        cursor_y~,
        width_px~,
        height_px~,
      )
    TransmitAndDisplay(value) =>
      self.execute_transmit_step(
        value.transmission,
        command.quiet,
        Some(value.display),
        command.data,
        mediums,
        grid~,
        scrollback~,
        cursor_x~,
        cursor_y~,
        width_px~,
        height_px~,
      )
    Display(display) => {
      let (response, advance) = self.execute_display(
        display,
        grid~,
        scrollback~,
        cursor_x~,
        cursor_y~,
        width_px~,
        height_px~,
      )
      Done({
        response: encode_kitty_response(command.quiet, Some(response)),
        cursor_advance: advance,
      })
    }
    Delete(delete) => {
      self.execute_delete(delete, scrollback)
      Done({ response: None, cursor_advance: None, })
    }
    Unsupported(action) => {
      ignore(action)
      Done({
        response: encode_kitty_response(
          command.quiet,
          Some(
            KittyGraphicsResponse::new(message=b"ERROR: unimplemented action"),
          ),
        ),
        cursor_advance: None,
      })
    }
  }
}

///|
/// Resume and finish a suspended external medium command returned by
/// `execute_step` with the bytes loaded by the host.
pub fn State::complete_medium(
  self : State,
  pending : PendingMedium,
  data : Bytes,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> ExecResult {
  let response = KittyGraphicsResponse::new(
    id=pending.transmission.image_id,
    image_number=pending.transmission.image_number,
    placement_id=pending.transmission.placement_id,
  )
  let cleanup_replaced_image = fn() {
    if pending.kind is Transmit(_) && pending.transmission.image_id > 0U {
      self.delete_by_id(scrollback, pending.transmission.image_id, 0U, true)
    }
  }
  if data.length().to_uint64() > pending.request.max_bytes.to_uint64() {
    cleanup_replaced_image()
    response.message = medium_error_message(pending.request.medium, TooLarge)
    return {
      response: encode_kitty_response(pending.quiet, Some(response)),
      cursor_advance: None,
    }
  }
  if pending.request.size > 0U &&
    data.length().to_uint64() != pending.request.size.to_uint64() {
    cleanup_replaced_image()
    response.message = kitty_graphics_error_message(InvalidData)
    return {
      response: encode_kitty_response(pending.quiet, Some(response)),
      cursor_advance: None,
    }
  }

  match pending.kind {
    Query => {
      let header = kitty_graphics_image_header(pending.transmission)
      ignore(finalize_kitty_graphics_bytes(header, data, 0UL)) catch {
        error => response.message = kitty_graphics_error_message(error)
      }
      {
        response: encode_kitty_response(pending.quiet, Some(response)),
        cursor_advance: None,
      }
    }
    Transmit(display) => {
      let header = kitty_graphics_image_header(pending.transmission)
      if header.id == 0U {
        if header.number > 0U {
          header.id = self.allocate_explicit_image_id()
        } else {
          header.id = self.allocate_implicit_image_id()
          header.implicit_id = true
        }
      }
      let seq = self.reserve_transmit_seq()
      try finalize_kitty_graphics_bytes(header, data, seq) catch {
        error => {
          cleanup_replaced_image()
          response.message = kitty_graphics_error_message(error)
          {
            response: encode_kitty_response(pending.quiet, Some(response)),
            cursor_advance: None,
          }
        }
      } noraise {
        image => {
          let (finished, advance) = self.finish_transmit(
            pending.transmission.image_id,
            pending.transmission.image_number,
            pending.transmission.placement_id,
            image,
            display,
            grid~,
            scrollback~,
            cursor_x~,
            cursor_y~,
            width_px~,
            height_px~,
          )
          {
            response: encode_kitty_response(pending.quiet, Some(finished)),
            cursor_advance: advance,
          }
        }
      }
    }
  }
}

///|
/// Finish a suspended external medium command returned by `execute_step` with
/// a host error.
///
/// When failing an external transmission that targets an existing explicit
/// image ID, removes that replaced image and its placements per upstream
/// semantics.
pub fn State::fail_medium(
  self : State,
  pending : PendingMedium,
  error : MediumError,
  scrollback~ : @screen.PageList,
) -> ExecResult {
  if pending.kind is Transmit(_) && pending.transmission.image_id > 0U {
    self.delete_by_id(scrollback, pending.transmission.image_id, 0U, true)
  }

  let response = KittyGraphicsResponse::new(
    id=pending.transmission.image_id,
    image_number=pending.transmission.image_number,
    placement_id=pending.transmission.placement_id,
    message=medium_error_message(pending.request.medium, error),
  )
  {
    response: encode_kitty_response(pending.quiet, Some(response)),
    cursor_advance: None,
  }
}

///|
fn execute_query_step(
  transmission : KittyImageTransmission,
  quiet : KittyGraphicsQuiet,
  data : Bytes,
  mediums : MediumSupport,
) -> ExecStep {
  let result = KittyGraphicsResponse::new(
    id=transmission.image_id,
    image_number=transmission.image_number,
    placement_id=transmission.placement_id,
  )
  if transmission.image_id > 0U && transmission.image_number > 0U {
    result.message = b"EINVAL: image ID and number are mutually exclusive"
    return Done({
      response: encode_kitty_response(quiet, Some(result)),
      cursor_advance: None,
    })
  }
  if transmission.image_id == 0U {
    result.message = b"EINVAL: image ID required"
    return Done({
      response: encode_kitty_response(quiet, Some(result)),
      cursor_advance: None,
    })
  }

  if external_medium(transmission.medium) is Some(medium) {
    return try
      prepare_external_medium_request(transmission, medium, data, mediums)
    catch {
      error => {
        result.message = kitty_graphics_error_message(error)
        Done({
          response: encode_kitty_response(quiet, Some(result)),
          cursor_advance: None,
        })
      }
    } noraise {
      request => NeedMedium({ kind: Query, transmission, quiet, request, })
    }
  }

  try {
    kitty_graphics_validate_transmission_header(transmission)
    let header = kitty_graphics_image_header(transmission)
    ignore(finalize_kitty_graphics_bytes(header, data, 0UL))
  } catch {
    error => result.message = kitty_graphics_error_message(error)
  }
  Done({
    response: encode_kitty_response(quiet, Some(result)),
    cursor_advance: None,
  })
}

///|
fn State::execute_transmit_step(
  self : State,
  transmission : KittyImageTransmission,
  quiet : KittyGraphicsQuiet,
  display : KittyImageDisplay?,
  data : Bytes,
  mediums : MediumSupport,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> ExecStep {
  let response = KittyGraphicsResponse::new(
    id=transmission.image_id,
    image_number=transmission.image_number,
    placement_id=transmission.placement_id,
  )
  if transmission.image_id > 0U && transmission.image_number > 0U {
    response.message = b"EINVAL: image ID and number are mutually exclusive"
    return Done({
      response: encode_kitty_response(quiet, Some(response)),
      cursor_advance: None,
    })
  }

  if transmission.medium != Direct {
    if self.loading is Some(abandoned) {
      if abandoned.explicit_id {
        self.delete_by_id(scrollback, abandoned.image.id, 0U, true)
      }
      self.loading = None
    }
  }

  match self.loading {
    Some(loading) => {
      let effective_quiet = match quiet {
        No => loading.quiet
        Ok | Failures => quiet
      }
      if quiet != No {
        loading.quiet = quiet
      }
      loading.append(data)

      if transmission.more_chunks {
        self.loading = Some(loading)
        return Done({ response: None, cursor_advance: None, })
      }

      let pending_display = loading.display
      let replace_id = if loading.explicit_id { loading.image.id } else { 0U }
      let seq = self.reserve_transmit_seq()
      self.loading = None
      try finalize_kitty_graphics_loading(loading, seq) catch {
        error => {
          if loading.explicit_id {
            self.delete_by_id(scrollback, loading.image.id, 0U, true)
          }
          let loading_response = KittyGraphicsResponse::new(
            id=replace_id,
            image_number=loading.image.number,
            placement_id=loading.placement_id,
            message=kitty_graphics_error_message(error),
          )
          Done({
            response: encode_kitty_response(
              effective_quiet,
              Some(loading_response),
            ),
            cursor_advance: None,
          })
        }
      } noraise {
        image => {
          let (finished, advance) = self.finish_transmit(
            replace_id,
            loading.image.number,
            loading.placement_id,
            image,
            pending_display,
            grid~,
            scrollback~,
            cursor_x~,
            cursor_y~,
            width_px~,
            height_px~,
          )
          Done({
            response: encode_kitty_response(effective_quiet, Some(finished)),
            cursor_advance: advance,
          })
        }
      }
    }
    None => {
      if external_medium(transmission.medium) is Some(medium) {
        return try
          prepare_external_medium_request(transmission, medium, data, mediums)
        catch {
          error => {
            if transmission.image_id > 0U {
              self.delete_by_id(scrollback, transmission.image_id, 0U, true)
            }
            response.message = kitty_graphics_error_message(error)
            Done({
              response: encode_kitty_response(quiet, Some(response)),
              cursor_advance: None,
            })
          }
        } noraise {
          request =>
            NeedMedium({
              kind: Transmit(display),
              transmission,
              quiet,
              request,
            })
        }
      }
      try kitty_graphics_validate_transmission_header(transmission) catch {
        error => {
          response.message = kitty_graphics_error_message(error)
          Done({
            response: encode_kitty_response(quiet, Some(response)),
            cursor_advance: None,
          })
        }
      } noraise {
        _ =>
          if transmission.more_chunks {
            let loading = KittyGraphicsLoadingImage::new(
              transmission, data, quiet, display,
            )
            if loading.image.id == 0U {
              if loading.image.number > 0U {
                loading.image.id = self.allocate_explicit_image_id()
              } else {
                loading.image.id = self.allocate_implicit_image_id()
                loading.image.implicit_id = true
              }
            }
            self.loading = Some(loading)
            Done({ response: None, cursor_advance: None, })
          } else {
            let header = kitty_graphics_image_header(transmission)
            if header.id == 0U {
              if header.number > 0U {
                header.id = self.allocate_explicit_image_id()
              } else {
                header.id = self.allocate_implicit_image_id()
                header.implicit_id = true
              }
            }
            let seq = self.reserve_transmit_seq()
            try finalize_kitty_graphics_bytes(header, data, seq) catch {
              error => {
                if transmission.image_id > 0U {
                  self.delete_by_id(scrollback, transmission.image_id, 0U, true)
                }
                response.message = kitty_graphics_error_message(error)
                Done({
                  response: encode_kitty_response(quiet, Some(response)),
                  cursor_advance: None,
                })
              }
            } noraise {
              image => {
                let (finished, advance) = self.finish_transmit(
                  transmission.image_id,
                  transmission.image_number,
                  transmission.placement_id,
                  image,
                  display,
                  grid~,
                  scrollback~,
                  cursor_x~,
                  cursor_y~,
                  width_px~,
                  height_px~,
                )
                Done({
                  response: encode_kitty_response(quiet, Some(finished)),
                  cursor_advance: advance,
                })
              }
            }
          }
      }
    }
  }
}

///|
fn State::finish_transmit(
  self : State,
  replace_id : UInt32,
  image_number : UInt32,
  placement_id : UInt32,
  image : Image,
  display : KittyImageDisplay?,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> (KittyGraphicsResponse, CursorAdvance?) {
  if replace_id > 0U {
    self.delete_by_id(scrollback, replace_id, 0U, true)
  }
  self.add_image(scrollback, image)

  let mut result = KittyGraphicsResponse::new(
    id=replace_id,
    image_number~,
    placement_id~,
  )
  let mut advance : CursorAdvance? = None
  match display {
    Some(value) => {
      let display_copy = value
      display_copy.image_id = image.id
      let (display_result, display_advance) = self.execute_display(
        display_copy,
        grid~,
        scrollback~,
        cursor_x~,
        cursor_y~,
        width_px~,
        height_px~,
      )
      result = display_result
      advance = display_advance
    }
    None => ()
  }

  if image.implicit_id {
    return (KittyGraphicsResponse::new(), advance)
  }

  result.id = image.id
  (result, advance)
}

///|
fn State::execute_display(
  self : State,
  display : KittyImageDisplay,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> (KittyGraphicsResponse, CursorAdvance?) {
  // Parsed placement-offset metadata is preserved even though the current
  // MoonBit host surface does not apply those variants yet.
  ignore(display.parent_placement_id)
  ignore(display.horizontal_offset)
  ignore(display.vertical_offset)
  let result = KittyGraphicsResponse::new(
    id=display.image_id,
    image_number=display.image_number,
    placement_id=display.placement_id,
  )
  if display.image_id == 0U && display.image_number == 0U {
    result.message = b"EINVAL: image ID or number required"
    return (result, None)
  }

  let image = if display.image_id != 0U {
    self.image_by_id(display.image_id)
  } else {
    self.image_by_number(display.image_number)
  }
  let image = match image {
    Some(value) => value
    None => {
      result.message = b"ENOENT: image not found"
      return (result, None)
    }
  }
  result.id = image.id

  if display.virtual_placement && display.parent_id > 0U {
    result.message = b"EINVAL: virtual placement cannot refer to a parent"
    return (result, None)
  }

  let location = if display.virtual_placement {
    KittyGraphicsPlacementLocation::Virtual
  } else {
    match
      scrollback.track_pin_at_point(
        grid,
        Active(@screen.Coordinate::new(cursor_x, cursor_y.to_uint())),
      ) {
      Some(pin) => Pin(pin)
      None => {
        result.message = b"EINVAL: failed to prepare terminal state"
        return (result, None)
      }
    }
  }

  let placement = self.add_placement(
    scrollback,
    image.id,
    display.placement_id,
    location,
    display,
  )
  let advance = compute_cursor_advance(
    placement, image, display, grid, width_px, height_px,
  )
  (result, advance)
}

///|
fn compute_cursor_advance(
  placement : KittyGraphicsPlacement,
  image : Image,
  display : KittyImageDisplay,
  grid : @screen.ScreenGridState,
  width_px : UInt32,
  height_px : UInt32,
) -> CursorAdvance? {
  if display.cursor_movement == None || placement.is_virtual() {
    return None
  }
  match placement.location {
    Pin(pin) => {
      let size = placement.grid_size(
        image,
        grid.cols(),
        grid.rows(),
        width_px,
        height_px,
      )
      Some({ index_rows: size.rows.reinterpret_as_int(), pin, cols: size.cols, })
    }
    Virtual => None
  }
}

///|
fn State::execute_delete(
  self : State,
  delete : KittyGraphicsDelete,
  scrollback : @screen.PageList,
) -> Unit {
  match delete {
    All(delete_images) => self.delete_all(scrollback, delete_images)
    Id(value) =>
      self.delete_by_id(
        scrollback,
        value.image_id,
        value.placement_id,
        value.delete,
      )
    Newest(value) =>
      self.delete_newest(
        scrollback,
        value.image_number,
        value.placement_id,
        value.delete,
      )
    IntersectCursor(delete) => ignore(delete)
    AnimationFrames(delete) => ignore(delete)
    IntersectCell(value) => {
      ignore(value.delete)
      ignore(value.x)
      ignore(value.y)
    }
    IntersectCellZ(value) => {
      ignore(value.delete)
      ignore(value.x)
      ignore(value.y)
      ignore(value.z)
    }
    Range(value) => {
      ignore(value.delete)
      ignore(value.first)
      ignore(value.last)
    }
    Column(value) => {
      ignore(value.delete)
      ignore(value.x)
    }
    Row(value) => {
      ignore(value.delete)
      ignore(value.y)
    }
    Z(value) => {
      ignore(value.delete)
      ignore(value.z)
    }
  }
}
