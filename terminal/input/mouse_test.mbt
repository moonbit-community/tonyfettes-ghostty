///|
test "mouse/event sends motion" {
  guard !@input.mouse_event_sends_motion(None) else {
    fail("none should not send motion")
  }
  guard !@input.mouse_event_sends_motion(Normal) else {
    fail("normal should not send motion")
  }
  guard @input.mouse_event_sends_motion(Button) else {
    fail("button should send motion")
  }
  guard @input.mouse_event_sends_motion(Any) else {
    fail("any should send motion")
  }
}
