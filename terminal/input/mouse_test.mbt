///|
test "mouse/event sends motion" {
  guard !@input.MouseEvent::None.sends_motion() else {
    fail("none should not send motion")
  }
  guard !@input.MouseEvent::Normal.sends_motion() else {
    fail("normal should not send motion")
  }
  guard @input.MouseEvent::Button.sends_motion() else {
    fail("button should send motion")
  }
  guard @input.MouseEvent::Any.sends_motion() else {
    fail("any should send motion")
  }
}
