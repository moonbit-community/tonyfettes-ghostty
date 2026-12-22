///|
test "focus/encode events" {
  assert_eq(@input.FocusEvent::Gained.encode(), b"\x1B[I")
  assert_eq(@input.FocusEvent::Lost.encode(), b"\x1B[O")
}
