///|
test "kitty graphics command/parser rejects invalid inputs and handles base64" {
  // Invalid top-level syntax and option values
  for
    invalid in [
      b"G", b"Ga=,i=1", b"Ga=;", b"Ga=", b"Ga=t,q=9", b"Ga=t;*", b"Ga=t,f=1", b"Ga=t,t=x",
      b"Ga=t,o=x", b"Ga=p,C=2", b"Ga=p,U=2", b"Ga=d,d=r,x=4,y=3", b"Ga=d,d=r,x=4",
      b"Ga=d,d=?", b"Ga=q,f=1", b"Ga=T,f=24,C=2", b"Ga=T,f=1", b"Ga=?", b"Ga=t,z=",
      b"Ga=t,z=-2147483649", b"Ga=t,i=256x",
    ] {
    guard parse_kitty_apc(invalid) is None else {
      fail("expected invalid kitty command to be rejected: \{invalid}")
    }
  }

  // Invalid base64 payloads
  for
    bad_b64 in [
      b"Ga=t;Q=", b"Ga=t;QQ=", b"Ga=t;QQ=Q", b"Ga=t;QQ==$", b"Ga=t;Q", b"Ga=t;QU FB",
      b"Ga=t;\xFF\xFE\xFD\xFC",
    ] {
    guard parse_kitty_apc(bad_b64) is None else {
      fail("expected invalid base64 payload to be rejected: \{bad_b64}")
    }
  }

  // Valid unpadded and padded base64 lengths (0, 1, 2, 3 bytes)
  let state = @kitty.State::new()
  let scrollback = @screen.PageList::new(24, 80, 0)
  for
    valid_b64 in [
      b"Ga=t,i=1,f=24,s=1,v=1;", b"Ga=t,i=1,f=24,s=1,v=1;QQ", b"Ga=t,i=1,f=24,s=1,v=1;QUE",
      b"Ga=t,i=1,f=24,s=1,v=1;QQ==",
    ] {
    let result = run_kitty_apc(state, scrollback, valid_b64)
    guard result.response() == Some(b"\x1B_Gi=1;EINVAL: invalid data\x1B\\") else {
      fail("expected valid base64 to parse and reach data-length check")
    }
  }
  let three_bytes = run_kitty_apc(
    state, scrollback, b"Ga=t,i=1,f=24,s=1,v=1;QUFB",
  )
  guard three_bytes.response() == Some(b"\x1B_Gi=1;OK\x1B\\") else {
    fail("expected 3-byte base64 RGB payload to succeed")
  }

  // Long key and long value ignore behavior + duplicate key override
  let long_val = run_kitty_apc(state, scrollback, b"Ga=123456789012;")
  guard long_val.response() is None else {
    fail("expected overlong action value to fall back to default transmit")
  }
  let long_key = run_kitty_apc(
    state, scrollback, b"Gabcdefghijkl=t,i=2,f=24,s=1,v=1;QUFB",
  )
  guard long_key.response() == Some(b"\x1B_Gi=2;OK\x1B\\") else {
    fail("expected overlong unknown key to be ignored")
  }
  let duplicate_key = run_kitty_apc(
    state, scrollback, b"Ga=t,i=1,i=8,f=24,s=1,v=1;QUFB",
  )
  guard duplicate_key.response() == Some(b"\x1B_Gi=8;OK\x1B\\") else {
    fail("expected repeated key to keep last value")
  }
}
