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

///|
test "stream/csi fast path matches byte-by-byte across variants and splits" {
  let samples : Array[Bytes] = [
    b"\x1B[m\x1B[H\x1B[c\x1B[J\x1B[K\x1B[A", b"\x1B[0m\x1B[1m\x1B[32m\x1B[97m\x1B[107m\x1B[999m\x1B[38m",
    b"\x1B[1;32m\x1B[1;999m\x1B[38;5m\x1B[1;m\x1B[;1m", b"\x1B[2J\x1B[2K\x1B[18t\x1B[99t\x1B[12;1H\x1B[65536C",
    b"\x1B[>q\x1B[>c\x1B[?7$p\x1B[?40000$p\x1B[?1049h\x1B[?25l\x1B[2 q", b"\x1B[4:3m\x1B[38:2::1:2:3m\x1B[:1m\x1B[??1m",
    b"\x1B[1\n2m\x1B[1\x18A\x1B[1\x1B[2m", b"\x1B[1;2;3;4;5;6;7;8;9;10;11;12;13;14;15;16;17;18;19;20;21;22;23;24;25mX",
  ]
  for sample in samples {
    let (ref_stream, ref_actions) = new_whitebox_stream()
    for b in sample {
      ref_stream.next(b)
    }

    let (whole_stream, whole_actions) = new_whitebox_stream()
    whole_stream.next_slice(sample)
    guard whole_actions == ref_actions else {
      fail("expected whole next_slice CSI parity for \{sample}")
    }

    for split in 0..<=sample.length() {
      let (split_stream, split_actions) = new_whitebox_stream()
      split_stream.next_slice(sample[0:split].to_owned())
      split_stream.next_slice(sample[split:].to_owned())
      guard split_actions == ref_actions else {
        fail("expected split=\{split} next_slice CSI parity for \{sample}")
      }
    }
  }
}
