///|
test "ascii/parse_u32_ascii covers bounds and invalid digits" {
  guard @ascii.parse_u32_ascii(b"42", 0, 2) == Some(42U) &&
    @ascii.parse_u32_ascii(b"4294967295", 0, 10) == Some(4294967295U) &&
    @ascii.parse_u32_ascii(b"", 0, 0) == None &&
    @ascii.parse_u32_ascii(b"4294967296", 0, 10) == None &&
    @ascii.parse_u32_ascii(b"a", 0, 1) == None &&
    @ascii.parse_u32_ascii(b"1x", 0, 2) == None else {
    fail("expected u32 ascii parsing branches")
  }
}

///|
test "ascii/parse_i32_ascii covers bounds signs and invalid digits" {
  guard @ascii.parse_i32_ascii(b"-1", 0, 2) == Some(-1) &&
    @ascii.parse_i32_ascii(b"2147483647", 0, 10) == Some(2147483647) &&
    @ascii.parse_i32_ascii(b"-2147483648", 0, 11) == Some(-2147483648) &&
    @ascii.parse_i32_ascii(b"", 0, 0) == None &&
    @ascii.parse_i32_ascii(b"-", 0, 1) == None &&
    @ascii.parse_i32_ascii(b"-2147483649", 0, 11) == None &&
    @ascii.parse_i32_ascii(b"a", 0, 1) == None &&
    @ascii.parse_i32_ascii(b"1x", 0, 2) == None else {
    fail("expected i32 ascii parsing branches")
  }
}
