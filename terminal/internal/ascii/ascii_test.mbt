///|
fn bytes_array(bytes : Bytes) -> Array[Byte] {
  let result : Array[Byte] = []
  for byte in bytes {
    result.push(byte)
  }
  result
}

///|
test "ascii/parse_i32_ascii rejects empty slice" {
  guard @ascii.parse_i32_ascii(b"", 0, 0) == None else {
    fail("expected empty i32 slice to return none")
  }
}

///|
test "ascii/parse_kitty_graphics_u32 covers bounds and invalid digits" {
  guard @ascii.parse_kitty_graphics_u32(bytes_array(b"42")) == Some(42U) &&
    @ascii.parse_kitty_graphics_u32(bytes_array(b"4294967295")) ==
    Some(4294967295U) &&
    @ascii.parse_kitty_graphics_u32(bytes_array(b"")) == None &&
    @ascii.parse_kitty_graphics_u32(bytes_array(b"4294967296")) == None &&
    @ascii.parse_kitty_graphics_u32(bytes_array(b"a")) == None &&
    @ascii.parse_kitty_graphics_u32(bytes_array(b"1x")) == None else {
    fail("expected kitty graphics u32 parsing branches")
  }
}

///|
test "ascii/parse_kitty_graphics_i32 covers bounds signs and invalid digits" {
  guard @ascii.parse_kitty_graphics_i32(bytes_array(b"-1")) == Some(-1) &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"2147483647")) ==
    Some(2147483647) &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"-2147483648")) ==
    Some(-2147483648) &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"")) == None &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"-")) == None &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"-2147483649")) == None &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"a")) == None &&
    @ascii.parse_kitty_graphics_i32(bytes_array(b"1x")) == None else {
    fail("expected kitty graphics i32 parsing branches")
  }
}
