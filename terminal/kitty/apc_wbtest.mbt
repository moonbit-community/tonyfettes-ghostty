///|
fn feed_apc_bytes(handler : ApcHandler, bytes : Bytes) -> Unit {
  for byte in bytes {
    handler.feed(byte)
  }
}

///|
test "apc/unknown command is ignored" {
  let handler = ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Xabcdef1234")
  guard handler.end() is None else {
    fail("expected unknown APC to be ignored")
  }
}

///|
test "apc/malformed kitty command returns none" {
  let handler = ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Gabcdef1234")
  guard handler.end() is None else {
    fail("expected malformed kitty APC to return no command")
  }
}

///|
test "apc/kitty overflow returns none" {
  let handler = ApcHandler::new()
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
test "apc/valid transmit and display yields typed output" {
  let handler = ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Ga=T,t=d,f=24,i=1,p=2,s=1,v=2,c=10,r=1;////////")
  guard handler.end() is Some(Kitty(command)) else {
    fail("expected typed kitty APC command")
  }

  guard command.quiet == No else { fail("expected default quiet mode") }
  guard command.control is TransmitAndDisplay(value) else {
    fail("expected transmit-and-display control")
  }
  guard value.transmission.format == Rgb &&
    value.transmission.medium == Direct &&
    value.transmission.image_id == 1U &&
    value.transmission.placement_id == 2U &&
    value.transmission.width == 1U &&
    value.transmission.height == 2U else {
    fail("expected parsed transmission fields")
  }
  guard value.display.image_id == 1U &&
    value.display.placement_id == 2U &&
    value.display.columns == 10U &&
    value.display.rows == 1U else {
    fail("expected parsed display fields")
  }
  guard command.data.length() == 6 else {
    fail("expected decoded kitty payload bytes")
  }
}

///|
test "apc/unsupported action is preserved as typed command" {
  let handler = ApcHandler::new()
  handler.start()
  feed_apc_bytes(handler, b"Ga=f,i=3;AAAA")
  guard handler.end() is Some(Kitty(command)) else {
    fail("expected unsupported kitty action to remain typed")
  }
  guard command.control is Unsupported(b'f') else {
    fail("expected unsupported action tag")
  }
}

///|
test "apc/parser helpers preserve upstream defaults" {
  guard parse_command_bytes(b";QUFBQQ") is Some(command) else {
    fail("expected payload-only kitty command")
  }
  guard command.control is Transmit(transmission) &&
    transmission.format == Rgba &&
    transmission.medium == Direct else {
    fail("expected default payload-only transmit command")
  }
  guard command.data == b"AAAA" else {
    fail("expected payload-only base64 decode")
  }

  guard parse_command_bytes(b"a=p,i=1,z=-1,H=-2,V=-3") is Some(display_command) else {
    fail("expected signed kitty display parse")
  }
  guard display_command.control is Display(display) &&
    display.z == -1 &&
    display.horizontal_offset == -2 &&
    display.vertical_offset == -3 else {
    fail("expected signed display fields")
  }

  guard parse_command_bytes(b"hello=world,f=24,s=1,v=2")
    is Some(ignored_long_key) else {
    fail("expected long unknown key to be ignored")
  }
  guard ignored_long_key.control is Transmit(transmit) &&
    transmit.format == Rgb &&
    transmit.width == 1U &&
    transmit.height == 2U else {
    fail("expected long-key ignore behavior")
  }
}

///|
test "apc/private helper branches and parser states" {
  let handler = ApcHandler::new()
  handler.start()
  guard handler.end() is None else {
    fail("expected identify-without-bytes end to return none")
  }

  guard @ascii.parse_i32_ascii(b"", 0, 0) == None else {
    fail("expected empty i32 slice to return none")
  }

  handler.feed(b'X')
  guard handler.state is Inactive else {
    fail("expected feed while inactive to be ignored")
  }
  guard handler.end() is None else {
    fail("expected inactive end to return none")
  }

  guard @ascii.parse_kitty_graphics_u32([b'4', b'2']) == Some(42U) else {
    fail("expected valid u32 parse")
  }
  guard @ascii.parse_kitty_graphics_u32([b'a']) == None else {
    fail("expected invalid u32 digit to fail")
  }
  guard @ascii.parse_kitty_graphics_i32([b'-', b'1']) == Some(-1) else {
    fail("expected negative i32 parse")
  }
  guard @ascii.parse_kitty_graphics_i32([b'a']) == None else {
    fail("expected invalid i32 digit to fail")
  }
  guard decode_kitty_graphics_base64(b"QUFB") == Some(b"AAA") else {
    fail("expected valid base64 decode")
  }
  guard decode_kitty_graphics_base64(b"%") == None else {
    fail("expected invalid base64 decode to fail")
  }
  guard parse_command_bytes(b"a=d,d=r") is None else {
    fail("expected invalid delete selector to fail")
  }
}

///|
test "apc/feed_slice matches byte-by-byte feed" {
  let handler = ApcHandler::new()
  handler.feed_slice(b"Ga=t;QUFB")
  guard handler.state is Inactive else {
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
  handler.feed_slice(b"Ga=q,t=d,f=24,s=1,v=1;")
  handler.feed_slice(b"QU")
  handler.feed_slice(b"FB")
  guard handler.end() is Some(Kitty(command)) else {
    fail("expected kitty command from feed_slice")
  }
  guard command.control is Query(_) && command.data == b"AAA" else {
    fail("expected decoded payload from feed_slice")
  }
}
