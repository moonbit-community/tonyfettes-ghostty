///|
fn StreamTerminalBridgeState::handle_apc_end(
  self : StreamTerminalBridgeState,
) -> Unit {
  match self.apc_handler.end() {
    Some(Kitty(command)) => self.apply_kitty_graphics(command)
    None => ()
  }
}

///|
fn StreamTerminalBridgeState::apply_kitty_graphics(
  self : StreamTerminalBridgeState,
  command : KittyGraphicsCommand,
) -> Unit {
  match command.control {
    Query(transmission) =>
      self.write_kitty_graphics_response(
        command.quiet,
        Some(self.execute_kitty_graphics_query(transmission, command.data)),
      )
    Transmit(transmission) => {
      let (quiet, response) = self.execute_kitty_graphics_transmit(
        transmission,
        command.quiet,
        None,
        command.data,
      )
      self.write_kitty_graphics_response(quiet, response)
    }
    TransmitAndDisplay(value) => {
      let (quiet, response) = self.execute_kitty_graphics_transmit(
        value.transmission,
        command.quiet,
        Some(value.display),
        command.data,
      )
      self.write_kitty_graphics_response(quiet, response)
    }
    Display(display) =>
      self.write_kitty_graphics_response(
        command.quiet,
        Some(self.execute_kitty_graphics_display(display)),
      )
    Delete(delete) => self.execute_kitty_graphics_delete(delete)
    Unsupported(action) => {
      ignore(action)
      self.write_kitty_graphics_response(
        command.quiet,
        Some(KittyGraphicsResponse::new(message=b"ERROR: unimplemented action")),
      )
    }
  }
}

///|
fn StreamTerminalBridgeState::write_kitty_graphics_response(
  self : StreamTerminalBridgeState,
  quiet : KittyGraphicsQuiet,
  response : KittyGraphicsResponse?,
) -> Unit {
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
          self.write_pty(encoded)
        }
      }
    }
    None => ()
  }
}

///|
fn StreamTerminalBridgeState::execute_kitty_graphics_query(
  self : StreamTerminalBridgeState,
  transmission : KittyImageTransmission,
  data : Bytes,
) -> KittyGraphicsResponse {
  // These parsed fields are preserved for upstream parity, but this bridge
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
      match
        finalize_kitty_graphics_loading(
          loading,
          0UL,
          decode_png?=self.effects.decode_png(),
        ) {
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
fn StreamTerminalBridgeState::execute_kitty_graphics_transmit(
  self : StreamTerminalBridgeState,
  transmission : KittyImageTransmission,
  quiet : KittyGraphicsQuiet,
  display : KittyImageDisplay?,
  data : Bytes,
) -> (KittyGraphicsQuiet, KittyGraphicsResponse?) {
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
    return (quiet, Some(response))
  }

  match self.screen.kitty_graphics.loading {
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
        self.screen.kitty_graphics.loading = Some(loading)
        return (effective_quiet, None)
      }

      let pending_display = loading.display
      let seq = self.screen.kitty_graphics.reserve_transmit_seq()
      self.screen.kitty_graphics.loading = None
      match
        finalize_kitty_graphics_loading(
          loading,
          seq,
          decode_png?=self.effects.decode_png(),
        ) {
        Ok(image) => {
          let finished = self.finish_kitty_graphics_transmit(
            transmission, image, pending_display,
          )
          (effective_quiet, Some(finished))
        }
        Err(error) => {
          response.message = kitty_graphics_error_message(error)
          (effective_quiet, Some(response))
        }
      }
    }
    None =>
      match kitty_graphics_validate_transmission_header(transmission) {
        Some(error) => {
          response.message = kitty_graphics_error_message(error)
          (quiet, Some(response))
        }
        None => {
          let loading = KittyGraphicsLoadingImage::new(
            transmission, data, quiet, display,
          )
          if loading.image.id == 0U {
            loading.image.id = self.screen.kitty_graphics.allocate_image_id()
            if loading.image.number == 0U {
              loading.image.implicit_id = true
            }
          }

          if transmission.more_chunks {
            self.screen.kitty_graphics.loading = Some(loading)
            (quiet, None)
          } else {
            let seq = self.screen.kitty_graphics.reserve_transmit_seq()
            match
              finalize_kitty_graphics_loading(
                loading,
                seq,
                decode_png?=self.effects.decode_png(),
              ) {
              Ok(image) => {
                let finished = self.finish_kitty_graphics_transmit(
                  transmission, image, display,
                )
                (quiet, Some(finished))
              }
              Err(error) => {
                response.message = kitty_graphics_error_message(error)
                (quiet, Some(response))
              }
            }
          }
        }
      }
  }
}

///|
fn StreamTerminalBridgeState::finish_kitty_graphics_transmit(
  self : StreamTerminalBridgeState,
  transmission : KittyImageTransmission,
  image : KittyGraphicsImage,
  display : KittyImageDisplay?,
) -> KittyGraphicsResponse {
  self.screen.kitty_graphics.add_image(image)

  let mut result = KittyGraphicsResponse::new(
    id=transmission.image_id,
    image_number=transmission.image_number,
    placement_id=transmission.placement_id,
  )
  match display {
    Some(value) => {
      let display_copy = value
      display_copy.image_id = image.id
      result = self.execute_kitty_graphics_display(display_copy)
    }
    None => ()
  }

  if image.implicit_id {
    return KittyGraphicsResponse::new()
  }

  result.id = image.id
  result
}

///|
fn StreamTerminalBridgeState::execute_kitty_graphics_display(
  self : StreamTerminalBridgeState,
  display : KittyImageDisplay,
) -> KittyGraphicsResponse {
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
    return result
  }

  let image = if display.image_id != 0U {
    self.screen.kitty_graphics.image_by_id(display.image_id)
  } else {
    self.screen.kitty_graphics.image_by_number(display.image_number)
  }
  let image = match image {
    Some(value) => value
    None => {
      result.message = b"ENOENT: image not found"
      return result
    }
  }
  result.id = image.id

  if display.virtual_placement && display.parent_id > 0U {
    result.message = b"EINVAL: virtual placement cannot refer to a parent"
    return result
  }

  let location = if display.virtual_placement {
    KittyGraphicsPlacementLocation::Virtual
  } else {
    match self.kitty_graphics_cursor_pin() {
      Some(pin) => Pin(pin)
      None => {
        result.message = b"EINVAL: failed to prepare terminal state"
        return result
      }
    }
  }

  let placement = self.screen.kitty_graphics.add_placement(
    self.screen.scrollback,
    image.id,
    display.placement_id,
    location,
    display,
  )
  self.apply_kitty_graphics_cursor_movement(placement, image, display)
  result
}

///|
fn StreamTerminalBridgeState::execute_kitty_graphics_delete(
  self : StreamTerminalBridgeState,
  delete : KittyGraphicsDelete,
) -> Unit {
  match delete {
    All(delete_images) =>
      self.screen.kitty_graphics.delete_all(
        self.screen.scrollback,
        delete_images,
      )
    Id(value) =>
      self.screen.kitty_graphics.delete_by_id(
        self.screen.scrollback,
        value.image_id,
        value.placement_id,
        value.delete,
      )
    Newest(value) =>
      self.screen.kitty_graphics.delete_newest(
        self.screen.scrollback,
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

///|
fn StreamTerminalBridgeState::kitty_graphics_cursor_pin(
  self : StreamTerminalBridgeState,
) -> @screen.PageListPin? {
  self.screen.scrollback.track_pin_at_point(
    self.screen.grid,
    Active(
      @screen.Coordinate::new(
        self.screen.cursor.x(),
        self.screen.cursor.y().to_uint(),
      ),
    ),
  )
}

///|
fn StreamTerminalBridgeState::apply_kitty_graphics_cursor_movement(
  self : StreamTerminalBridgeState,
  placement : KittyGraphicsPlacement,
  image : KittyGraphicsImage,
  display : KittyImageDisplay,
) -> Unit {
  if display.cursor_movement == None || placement.is_virtual() {
    return
  }

  let size = placement.grid_size(
    image,
    self.screen.grid.cols,
    self.screen.grid.rows,
    self.width_px,
    self.height_px,
  )
  let mut remaining = size.rows.reinterpret_as_int()
  while remaining > 0 {
    self.index()
    remaining -= 1
  }

  match placement.location {
    Pin(pin) =>
      match self.screen.scrollback.pin_x(pin) {
        Some(x) => {
          let target_col = (x.to_int() + size.cols.reinterpret_as_int() + 1).to_uint16()
          self.screen.cursor.set_cursor_pos(
            self.screen.cursor.y() + 1,
            target_col,
            false,
          )
        }
        None => ()
      }
    Virtual => ()
  }
}
