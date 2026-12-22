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
  self.actions.push(StreamPrint(codepoint))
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
  stream.parser.reset_ground()
  stream.next_non_utf8(b'x')
  guard actions == [StreamPrint(b'x'.to_uint())] else {
    fail("expected next_non_utf8 print branch to emit stream print")
  }
}

///|
test "stream/osc batch path matches byte-by-byte across terminators and splits" {
  let samples : Array[Bytes] = [
    b"\x1B]0;title\x07A", b"\x1B]0;title\x1B\\B", b"\x1B]0;ab\x00\x01cd\x07\x1B]4;1;rgb:0102/0304/0506\x07\x1B]11;#1e1e2e\x1B\\",
    b"\x1B]0;interrupted\x1B[1mX", b"\x1B]0;aborted\x18Y\x1B]0;sub\x1AZ", b"\x1B]0;\xE4\xB8\xAD\xE6\x96\x87\x07\x1B]2;ok\x1B]0;chained\x07",
  ]
  for sample in samples {
    let (ref_stream, ref_actions) = new_whitebox_stream()
    for b in sample {
      ref_stream.next(b)
    }

    let (whole_stream, whole_actions) = new_whitebox_stream()
    whole_stream.next_slice(sample)
    guard whole_actions == ref_actions else {
      fail("expected whole next_slice OSC parity for \{sample}")
    }

    for split in 0..<=sample.length() {
      let (split_stream, split_actions) = new_whitebox_stream()
      split_stream.next_slice(sample[0:split].to_owned())
      split_stream.next_slice(sample[split:].to_owned())
      guard split_actions == ref_actions else {
        fail("expected split=\{split} next_slice OSC parity for \{sample}")
      }
    }
  }
}
