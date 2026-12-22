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
/// Execute a parsed Kitty graphics APC command against this screen's graphics
/// state, returning any PTY response bytes and requested cursor advance.
pub fn State::execute(
  self : State,
  command : Command,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
  decode_png? : (Bytes) -> DecodedImage?,
) -> ExecResult {
  match command.control {
    Query(transmission) => {
      let response = self.execute_query(transmission, command.data, decode_png?)
      {
        response: encode_kitty_response(command.quiet, Some(response)),
        cursor_advance: None,
      }
    }
    Transmit(transmission) => {
      let (quiet, response, advance) = self.execute_transmit(
        transmission,
        command.quiet,
        None,
        command.data,
        grid~,
        scrollback~,
        cursor_x~,
        cursor_y~,
        width_px~,
        height_px~,
        decode_png?,
      )
      {
        response: encode_kitty_response(quiet, response),
        cursor_advance: advance,
      }
    }
    TransmitAndDisplay(value) => {
      let (quiet, response, advance) = self.execute_transmit(
        value.transmission,
        command.quiet,
        Some(value.display),
        command.data,
        grid~,
        scrollback~,
        cursor_x~,
        cursor_y~,
        width_px~,
        height_px~,
        decode_png?,
      )
      {
        response: encode_kitty_response(quiet, response),
        cursor_advance: advance,
      }
    }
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
      {
        response: encode_kitty_response(command.quiet, Some(response)),
        cursor_advance: advance,
      }
    }
    Delete(delete) => {
      self.execute_delete(delete, scrollback)
      { response: None, cursor_advance: None, }
    }
    Unsupported(action) => {
      ignore(action)
      {
        response: encode_kitty_response(
          command.quiet,
          Some(
            KittyGraphicsResponse::new(message=b"ERROR: unimplemented action"),
          ),
        ),
        cursor_advance: None,
      }
    }
  }
}

///|
fn State::execute_query(
  self : State,
  transmission : KittyImageTransmission,
  data : Bytes,
  decode_png? : (Bytes) -> DecodedImage?,
) -> KittyGraphicsResponse {
  ignore(self)
  // These parsed fields are preserved for upstream parity, but this state
  // currently only validates direct in-band payloads.
  ignore(transmission.size)
  ignore(transmission.offset)
  let result = KittyGraphicsResponse::new(
    id=transmission.image_id,
    image_number=transmission.image_number,
    placement_id=transmission.placement_id,
  )
  if transmission.image_id == 0U {
    result.message = b"EINVAL: image ID required"
    return result
  }

  match kitty_graphics_validate_transmission_header(transmission) {
    Some(error) => {
      result.message = kitty_graphics_error_message(error)
      result
    }
    None => {
      let loading = KittyGraphicsLoadingImage::new(transmission, data, No, None)
      match finalize_kitty_graphics_loading(loading, 0UL, decode_png?) {
        Ok(_) => result
        Err(error) => {
          result.message = kitty_graphics_error_message(error)
          result
        }
      }
    }
  }
}

///|
fn State::execute_transmit(
  self : State,
  transmission : KittyImageTransmission,
  quiet : KittyGraphicsQuiet,
  display : KittyImageDisplay?,
  data : Bytes,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
  decode_png? : (Bytes) -> DecodedImage?,
) -> (KittyGraphicsQuiet, KittyGraphicsResponse?, CursorAdvance?) {
  // Offset/declared-size transport semantics are not modeled yet, but the
  // parsed header stays faithful to upstream.
  ignore(transmission.size)
  ignore(transmission.offset)
  let response = KittyGraphicsResponse::new(
    id=transmission.image_id,
    image_number=transmission.image_number,
    placement_id=transmission.placement_id,
  )
  if transmission.image_id > 0U && transmission.image_number > 0U {
    response.message = b"EINVAL: image ID and number are mutually exclusive"
    return (quiet, Some(response), None)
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
        return (effective_quiet, None, None)
      }

      let pending_display = loading.display
      let seq = self.reserve_transmit_seq()
      self.loading = None
      match finalize_kitty_graphics_loading(loading, seq, decode_png?) {
        Ok(image) => {
          let (finished, advance) = self.finish_transmit(
            transmission,
            image,
            pending_display,
            grid~,
            scrollback~,
            cursor_x~,
            cursor_y~,
            width_px~,
            height_px~,
          )
          (effective_quiet, Some(finished), advance)
        }
        Err(error) => {
          response.message = kitty_graphics_error_message(error)
          (effective_quiet, Some(response), None)
        }
      }
    }
    None =>
      match kitty_graphics_validate_transmission_header(transmission) {
        Some(error) => {
          response.message = kitty_graphics_error_message(error)
          (quiet, Some(response), None)
        }
        None => {
          let loading = KittyGraphicsLoadingImage::new(
            transmission, data, quiet, display,
          )
          if loading.image.id == 0U {
            loading.image.id = self.allocate_image_id()
            if loading.image.number == 0U {
              loading.image.implicit_id = true
            }
          }

          if transmission.more_chunks {
            self.loading = Some(loading)
            (quiet, None, None)
          } else {
            let seq = self.reserve_transmit_seq()
            match finalize_kitty_graphics_loading(loading, seq, decode_png?) {
              Ok(image) => {
                let (finished, advance) = self.finish_transmit(
                  transmission,
                  image,
                  display,
                  grid~,
                  scrollback~,
                  cursor_x~,
                  cursor_y~,
                  width_px~,
                  height_px~,
                )
                (quiet, Some(finished), advance)
              }
              Err(error) => {
                response.message = kitty_graphics_error_message(error)
                (quiet, Some(response), None)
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
  transmission : KittyImageTransmission,
  image : Image,
  display : KittyImageDisplay?,
  grid~ : @screen.ScreenGridState,
  scrollback~ : @screen.PageList,
  cursor_x~ : @screen.CellCountInt,
  cursor_y~ : @screen.CellCountInt,
  width_px~ : UInt32,
  height_px~ : UInt32,
) -> (KittyGraphicsResponse, CursorAdvance?) {
  self.add_image(image)

  let mut result = KittyGraphicsResponse::new(
    id=transmission.image_id,
    image_number=transmission.image_number,
    placement_id=transmission.placement_id,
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
