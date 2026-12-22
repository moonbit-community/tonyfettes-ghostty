///|
test "osc/private color helper rejects negative palette index and next_slice parity" {
  guard ansi_target_from_index(Osc4, -1) == None else {
    fail("expected negative palette index to be rejected")
  }

  // Verify OscParser::next_slice matches byte-by-byte parsing across every
  // split point for titles, colors, invalid prefixes, and overflow boundaries.
  let samples : Array[(Bytes, Byte?)] = [
    (b"0;hello world", Some(0x07)),
    (b"4;1;rgb:0102/0304/0506;2;#1e1e2e", Some(0x1B)),
    (b"10;rgb:ffff/0000/0000;?", Some(0x07)),
    (b"999;unsupported", Some(0x07)),
    (b"52;c;YWJjZGVm", Some(0x07)),
  ]
  for sample in samples {
    let bytes = sample.0
    let term = sample.1
    let ref_parser = OscParser::new()
    for byte in bytes {
      ref_parser.next(byte)
    }
    let expected = ref_parser.end(term)
    for split in 0..<=bytes.length() {
      let sliced = OscParser::new()
      sliced.next_slice(bytes[0:split])
      sliced.next_slice(bytes[split:])
      guard sliced.end(term) == expected else {
        fail("expected next_slice parity at split=\{split} for \{bytes}")
      }
    }
  }

  // Non-allocating OSC overflow boundary: OscMaxBuf - 1 (2047) fits, 2048 invalidates.
  let max_fit_buf = Buffer(capacity=2052)
  max_fit_buf.write_bytesview(b"0;")
  for _ in 0..<(OscMaxBuf - 1) {
    max_fit_buf.write_byte(b'a')
  }
  let max_fit = max_fit_buf.contents()
  let fit_parser = OscParser::new()
  fit_parser.next_slice(max_fit)
  guard fit_parser.end(Some(0x07)) is Some(ChangeWindowTitle(title)) &&
    title.length() == OscMaxBuf - 1 else {
    fail("expected OscMaxBuf - 1 payload to fit via next_slice")
  }
  max_fit_buf.write_byte(b'b')
  let overflow_parser = OscParser::new()
  overflow_parser.next_slice(max_fit_buf.contents())
  guard overflow_parser.end(Some(0x07)) is None else {
    fail("expected OscMaxBuf payload to invalidate via next_slice")
  }
}
