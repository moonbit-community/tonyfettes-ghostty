///|
struct WhiteboxRecorder {
  actions : Array[StreamAction]
}

///|
impl StreamHandler for WhiteboxRecorder with fn vt(self, action) {
  self.actions.push(action)
}

///|
impl StreamHandler for WhiteboxRecorder with fn print(self, codepoint) {
  self.actions.push(Print(codepoint))
}

///|
fn new_whitebox_stream() -> (Stream[WhiteboxRecorder], Array[StreamAction]) {
  let actions : Array[StreamAction] = []
  let recorder : WhiteboxRecorder = { actions, }
  (Stream::new(recorder), actions)
}

///|
test "stream/private non-utf8 print branch emits stream print" {
  let (stream, actions) = new_whitebox_stream()
  stream.next_non_utf8(b'x')
  guard actions == [Print(b'x'.to_uint())] else {
    fail("expected next_non_utf8 print branch to emit stream print")
  }
}
