///|
struct Recorder {
  actions : Array[@vt.StreamAction]
}

///|
impl StreamHandler for Recorder with fn vt(self, action) {
  self.actions.push(action)
}

///|
impl StreamHandler for Recorder with fn print(self, codepoint) {
  self.actions.push(StreamPrint(codepoint))
}

///|
fn new_stream() -> (@vt.Stream[Recorder], Array[@vt.StreamAction]) {
  let actions : Array[@vt.StreamAction] = []
  (@vt.Stream::new({ actions, }), actions)
}

///|
test "stream/print ascii" {
  let (stream, actions) = new_stream()
  stream.next(b'x')
  guard actions == [StreamPrint(b'x'.to_uint())] else {
    fail("expected ASCII print action")
  }
}

///|
test "stream/invalid utf8 emits replacement char" {
  let (stream, actions) = new_stream()
  stream.next_slice([0xFF])
  guard actions == [StreamPrint(0xFFFDU)] else {
    fail("expected replacement character action")
  }
}

///|
test "stream/incomplete utf8 completes across slices" {
  let (stream, actions) = new_stream()
  let expected_empty : Array[@vt.StreamAction] = []
  stream.next_slice([0xE0])
  guard actions == expected_empty else {
    fail("expected decoder to hold incomplete prefix")
  }

  stream.next_slice([0xA0])
  guard actions == expected_empty else {
    fail("expected decoder to keep waiting for final byte")
  }

  stream.next_slice([0x80])
  guard actions == [StreamPrint(0x800U)] else {
    fail("expected completed UTF-8 codepoint")
  }
}

///|
test "stream/c0 controls map to base actions" {
  let (stream, actions) = new_stream()
  let bytes : Bytes = [0x05, 0x07, 0x08, 0x09, 0x0A, 0x0D, 0x0E, 0x0F]
  for byte in bytes {
    stream.next(byte)
  }

  guard actions ==
    [
      StreamEnquiry,
      StreamBell,
      StreamBackspace,
      StreamHorizontalTab(1),
      StreamLinefeed,
      StreamCarriageReturn,
      StreamInvokeCharset({ bank: Gl, charset: G1, locking: false, }),
      StreamInvokeCharset({ bank: Gl, charset: G0, locking: false, }),
    ] else {
    fail("expected C0 controls to map to stream actions")
  }
}

///|
test "stream/ignored escape sequence does not block later text" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B(Bz")
  guard actions ==
    [
      StreamConfigureCharset({ slot: G0, charset: Ascii, }),
      StreamPrint(b'z'.to_uint()),
    ] else {
    fail("expected configured charset before later text")
  }
}

///|
test "stream/next handles escape state incrementally" {
  let (stream, actions) = new_stream()
  stream.next(0x1B)
  stream.next(b'[')
  stream.next(b'm')
  stream.next(b'z')
  guard actions == [StreamSetAttribute(Unset), StreamPrint(b'z'.to_uint())] else {
    fail("expected printable text after incremental CSI")
  }
}

///|
test "stream/invalid continuation retries same byte as ascii" {
  let (stream, actions) = new_stream()
  stream.next_slice([0xE2])
  stream.next_slice(b"A")
  guard actions == [StreamPrint(0xFFFDU), StreamPrint(b'A'.to_uint())] else {
    fail("expected replacement plus retried ASCII byte")
  }
}

///|
test "stream/incomplete escape at slice end leaves no actions" {
  let (stream, actions) = new_stream()
  stream.next(0x1B)
  stream.next_slice(b"[")
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected no actions for incomplete CSI slice")
  }
}

///|
test "stream/slice fast path can enter escape after printable text" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"a\x1B[")
  guard actions == [StreamPrint(b'a'.to_uint())] else {
    fail("expected printable prefix before incomplete CSI")
  }
}

///|
test "stream/ignored c0 and parser execute fallback stay silent" {
  let (stream, actions) = new_stream()
  stream.next(0x00)
  stream.next(0x01)
  stream.next(0x02)
  stream.next(0x1B)
  stream.next(0x18)
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected ignored control path to stay silent")
  }
}

///|
test "stream/csi placeholder returns to ground" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[1Hz")
  guard actions ==
    [StreamCursorPos({ row: 1, col: 1, }), StreamPrint(b'z'.to_uint())] else {
    fail("expected text after implemented CUP dispatch")
  }
}

///|
test "stream/osc dispatch subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]0;hi\x07z\x1B]2;ok\x1B\\!")
  guard actions ==
    [
      StreamWindowTitle("hi"),
      StreamPrint(b'z'.to_uint()),
      StreamWindowTitle("ok"),
      StreamPrint(b'!'.to_uint()),
    ] else {
    fail("expected window-title dispatch and later printable text")
  }
}

///|
test "stream/osc report pwd mouse shape and color operation subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B]7;file:///tmp\x07\x1B]22;pointer\x07\x1B]4;1;?\x1B\\",
  )
  guard actions ==
    [
      StreamReportPwd("file:///tmp"),
      StreamMouseShape(Pointer),
      StreamColorOperation(@vt.ColorCommand::new(Osc4, [Query(Palette(1))], St)),
    ] else {
    fail("expected report-pwd, mouse-shape, and color-operation actions")
  }
}

///|
test "stream/osc ignored and invalid commands stay silent" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B]1;icon\x07\x1B]22;nosuchshape\x07\x1B]99;ignored\x07z",
  )
  guard actions == [StreamPrint(b'z'.to_uint())] else {
    fail("expected ignored OSC forms to stay silent")
  }
}

///|
test "stream/osc clipboard dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]52;;?\x07z")
  guard actions.length() == 2 else {
    fail("expected clipboard action and later printable text")
  }
  guard actions.get(0) is Some(StreamClipboardContents(contents)) else {
    fail("expected clipboard OSC stream action")
  }
  guard contents.kind() == b'c' else { fail("expected clipboard kind payload") }
  guard contents.data() == "?" else { fail("expected clipboard data payload") }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after clipboard OSC")
  }
}

///|
test "stream/osc kitty color dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]21;foreground=?\x07z")
  guard actions.length() == 2 else {
    fail("expected kitty color action and later printable text")
  }
  guard actions.get(0) is Some(StreamKittyColorReport(command)) else {
    fail("expected kitty color OSC stream action")
  }
  guard command.requests() == [KittyQuery(KittySpecial(KittyForeground))] else {
    fail("expected kitty color payload")
  }
  guard command.terminator() == Bel else {
    fail("expected kitty color BEL terminator")
  }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after kitty color OSC")
  }
}

///|
test "stream/osc9 desktop notification dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]9;hello world\x07z")
  guard actions.length() == 2 else {
    fail("expected OSC 9 notification action and later printable text")
  }
  guard actions.get(0) is Some(StreamShowDesktopNotification(notification)) else {
    fail("expected OSC 9 desktop notification action")
  }
  guard notification.title() == "" else {
    fail("expected OSC 9 notification empty title")
  }
  guard notification.body() == "hello world" else {
    fail("expected OSC 9 notification body")
  }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after OSC 9 notification")
  }
}

///|
test "stream/osc9 progress report dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]9;4;1;50\x07z")
  guard actions.length() == 2 else {
    fail("expected OSC 9 progress action and later printable text")
  }
  guard actions.get(0) is Some(StreamProgressReport(report)) else {
    fail("expected OSC 9 progress report action")
  }
  guard report.state() == ConEmuProgressSet else {
    fail("expected OSC 9 progress set state")
  }
  guard report.progress() == Some(50) else {
    fail("expected OSC 9 progress payload")
  }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after OSC 9 progress report")
  }
}

///|
test "stream/osc9 long-tail no-op commands stay silent by upstream design" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B]9;1;250\x07\x1B]9;2;ok\x07\x1B]9;3;tab\x07\x1B]9;5\x07\x1B]9;6;macro\x07\x1B]9;7;proc\x07\x1B]9;8;PATH\x07\x1B]9;10;3\x07\x1B]9;11;note\x07z",
  )
  guard actions == [StreamPrint(b'z'.to_uint())] else {
    fail(
      "expected remaining OSC 9 long-tail commands to stay silent by upstream design",
    )
  }
}

///|
test "stream/osc9 report pwd and semantic prompt reuse existing dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]9;9;file:///tmp\x07\x1B]9;12;abc\x07z")
  guard actions.length() == 3 else {
    fail("expected OSC 9 compatibility dispatch plus printable text")
  }
  guard actions.get(0) == Some(StreamReportPwd("file:///tmp")) else {
    fail("expected OSC 9 cwd compatibility report-pwd action")
  }
  guard actions.get(1) is Some(StreamSemanticPrompt(prompt)) &&
    prompt.action() == FreshLineNewPrompt else {
    fail("expected OSC 9 semantic prompt compatibility action")
  }
  guard actions.get(2) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after OSC 9 compatibility dispatch")
  }
}

///|
test "stream/osc777 desktop notification dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]777;notify;Title;Body\x07z")
  guard actions.length() == 2 else {
    fail("expected OSC 777 notification action and later printable text")
  }
  guard actions.get(0) is Some(StreamShowDesktopNotification(notification)) else {
    fail("expected OSC 777 desktop notification action")
  }
  guard notification.title() == "Title" else {
    fail("expected OSC 777 notification title")
  }
  guard notification.body() == "Body" else {
    fail("expected OSC 777 notification body")
  }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after OSC 777 notification")
  }
}

///|
test "stream/osc1337 copy reuses clipboard dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]1337;Copy=:YWJjMTIz\x07z")
  guard actions.length() == 2 else {
    fail("expected clipboard bridge action and later printable text")
  }
  guard actions.get(0) is Some(StreamClipboardContents(contents)) &&
    contents.kind() == b'c' &&
    contents.data() == "YWJjMTIz" else {
    fail("expected OSC 1337 copy to reuse clipboard dispatch")
  }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after OSC 1337 copy dispatch")
  }
}

///|
test "stream/osc1337 current-dir reuses report-pwd dispatch" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]1337;CurrentDir=file:///tmp\x07z")
  guard actions == [StreamReportPwd("file:///tmp"), StreamPrint(b'z'.to_uint())] else {
    fail("expected OSC 1337 current-dir to reuse report-pwd dispatch")
  }
}

///|
test "stream/osc5522 kitty clipboard stays silent by upstream design" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]5522;type=read:status=OK;Qk9CUg==\x07z")
  guard actions == [StreamPrint(b'z'.to_uint())] else {
    fail(
      "expected OSC 5522 kitty clipboard path to stay silent by upstream design",
    )
  }
}

///|
test "stream/osc3008 and osc66 stay silent by upstream design" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]3008;start=myctx;type=shell\x07\x1B]66;s=2;ok\x07z")
  guard actions == [StreamPrint(b'z'.to_uint())] else {
    fail("expected OSC 3008 and OSC 66 to stay silent by upstream design")
  }
}

///|
test "stream/slice walker handles in-flight escape after printable prefix" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"a\x1B(B")
  guard actions ==
    [
      StreamPrint(b'a'.to_uint()),
      StreamConfigureCharset({ slot: G0, charset: Ascii, }),
    ] else {
    fail("expected slice walker to finish escape after printable prefix")
  }
}

///|
test "stream/osc semantic prompt dispatch and return to ground" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]133;A;aid=foo;cl=line\x07z")
  guard actions.length() == 2 else {
    fail("expected semantic prompt action and later printable text")
  }
  guard actions.get(0) is Some(StreamSemanticPrompt(prompt)) else {
    fail("expected semantic prompt stream action")
  }
  guard prompt.action() == FreshLineNewPrompt else {
    fail("expected semantic prompt action payload")
  }
  guard prompt.aid() == Some("foo") else {
    fail("expected semantic prompt aid payload")
  }
  guard prompt.cl() == Some(Line) else {
    fail("expected semantic prompt click payload")
  }
  guard actions.get(1) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after semantic prompt")
  }
}

///|
test "stream/osc hyperlink dispatch and return to ground" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B]8;id=foo;http://example.com\x07x\x1B]8;;\x07y")
  guard actions.length() == 4 else {
    fail("expected hyperlink actions and later printable text")
  }
  guard actions.get(0) is Some(StreamStartHyperlink(link)) &&
    link.uri() == "http://example.com" &&
    link.id() == Some("foo") else {
    fail("expected hyperlink start action")
  }
  guard actions.get(1) == Some(StreamPrint(b'x'.to_uint())) else {
    fail("expected printable text after hyperlink start")
  }
  guard actions.get(2) == Some(StreamEndHyperlink) else {
    fail("expected hyperlink end action")
  }
  guard actions.get(3) == Some(StreamPrint(b'y'.to_uint())) else {
    fail("expected printable text after hyperlink end")
  }
}

///|
test "stream/dcs passthrough emits lifecycle" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1BP1;2+qa\x1B\\z")
  guard actions.length() == 4 else {
    fail("expected DCS lifecycle passthrough plus later printable text")
  }
  guard actions.get(0) is Some(StreamDcsHook(hook)) else {
    fail("expected DCS hook action")
  }
  guard hook.intermediates() == [b'+'] else {
    fail("expected DCS hook intermediates")
  }
  guard hook.params() == [1, 2] else { fail("expected DCS hook params") }
  guard hook.final_byte() == b'q' else { fail("expected DCS hook final byte") }
  guard actions.get(1) == Some(StreamDcsPut(b'a')) else {
    fail("expected DCS put action")
  }
  guard actions.get(2) == Some(StreamDcsUnhook) else {
    fail("expected DCS unhook action")
  }
  guard actions.get(3) == Some(StreamPrint(b'z'.to_uint())) else {
    fail("expected printable text after DCS lifecycle")
  }
}

///|
test "stream/apc passthrough emits lifecycle" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B_a\x1B\\z")
  guard actions ==
    [
      StreamApcStart,
      StreamApcPut(b'a'),
      StreamApcEnd,
      StreamPrint(b'z'.to_uint()),
    ] else {
    fail("expected APC lifecycle passthrough plus later printable text")
  }
}

///|
test "stream/apc slice fast path matches byte-by-byte stream" {
  let payload = b"\x1B_Ga=q;QU\nFB\xA0QQ==\x1B\\ok\x1B_abc\x18def"
  let (slice_stream, slice_actions) = new_stream()
  slice_stream.next_slice(payload)

  let (byte_stream, byte_actions) = new_stream()
  for b in payload {
    byte_stream.next(b)
  }

  guard slice_actions == byte_actions else {
    fail("expected APC slice fast path to match byte-by-byte stream")
  }
}

///|
test "stream/esc configure charset subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B(B\x1B)A\x1B*0\x1B+B\x1B-B")
  guard actions ==
    [
      StreamConfigureCharset({ slot: G0, charset: Ascii, }),
      StreamConfigureCharset({ slot: G1, charset: British, }),
      StreamConfigureCharset({ slot: G2, charset: DecSpecial, }),
      StreamConfigureCharset({ slot: G3, charset: Ascii, }),
    ] else {
    fail("expected charset configuration subset")
  }
}

///|
test "stream/esc save restore and keypad mode" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B7\x1B8\x1B=\x1B>\x1B(7")
  guard actions ==
    [
      StreamSaveCursor,
      StreamRestoreCursor,
      StreamSetMode(KeypadKeys),
      StreamResetMode(KeypadKeys),
    ] else {
    fail("expected save/restore cursor and keypad mode actions")
  }
}

///|
test "stream/esc invoke charset subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1BN\x1BO\x1Bn\x1Bo\x1B~\x1B}\x1B|")
  guard actions ==
    [
      StreamInvokeCharset({ bank: Gl, charset: G2, locking: true, }),
      StreamInvokeCharset({ bank: Gl, charset: G3, locking: true, }),
      StreamInvokeCharset({ bank: Gl, charset: G2, locking: false, }),
      StreamInvokeCharset({ bank: Gl, charset: G3, locking: false, }),
      StreamInvokeCharset({ bank: Gr, charset: G1, locking: false, }),
      StreamInvokeCharset({ bank: Gr, charset: G2, locking: false, }),
      StreamInvokeCharset({ bank: Gr, charset: G3, locking: false, }),
    ] else {
    fail("expected ESC invoke-charset subset")
  }
}

///|
test "stream/c1 byte executes via parser when non-ground" {
  // While the parser is mid-sequence (non-ground) a C1 control byte is executed
  // through the VT "anywhere" transition: 0x84 (IND) -> ESC D -> Index. This is
  // the only path that reaches `execute`'s C1 branch now that ground-state lone
  // C1 bytes decode to U+FFFD (a C1 in ground never reaches the parser).
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[\x84")
  guard actions == [StreamIndex] else {
    fail("expected C1 IND in a CSI to execute as Index")
  }
}

///|
test "stream/lone c1 byte decodes to U+FFFD in ground state" {
  // A standalone 8-bit C1 control (0x8E here) is a UTF-8 continuation byte with
  // no lead, i.e. ill-formed UTF-8. Matching upstream's `nextUtf8`, the ground
  // path decodes it to U+FFFD and prints it rather than executing it as a C1
  // control. C1 controls only execute via the 7-bit `ESC <final>` form.
  let (stream, actions) = new_stream()
  stream.next_slice([0x8E])
  guard actions == [StreamPrint(0xFFFDU)] else {
    fail("expected lone C1 byte to decode to U+FFFD and print")
  }
}

///|
test "stream/unknown escape still returns to ground" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B%Gz")
  guard actions == [StreamPrint(b'z'.to_uint())] else {
    fail("expected printable text after unknown escape")
  }
}

///|
test "stream/csi cursor right subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[C\x1B[5C\x1B[5;4C\x1B[?3C")
  guard actions ==
    [StreamCursorRight(CursorMovement(1)), StreamCursorRight(CursorMovement(5))] else {
    fail("expected cursor-right subset")
  }
}

///|
test "stream/csi set and reset mode subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[?6h\x1B[?6l\x1B[4h\x1B[4l\x1B[>5h")
  guard actions ==
    [
      StreamSetMode(Origin),
      StreamResetMode(Origin),
      StreamSetMode(Insert),
      StreamResetMode(Insert),
    ] else {
    fail("expected SM/RM subset")
  }
}

///|
test "stream/csi erase display subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[?J\x1B[?1J\x1B[?2J\x1B[?3J\x1B[J\x1B[22J\x1B[99J\x1B[>0J\x1B[1;2J",
  )
  guard actions ==
    [
      StreamEraseDisplayBelow(true),
      StreamEraseDisplayAbove(true),
      StreamEraseDisplayComplete(true),
      StreamEraseDisplayScrollback(true),
      StreamEraseDisplayBelow(false),
      StreamEraseDisplayScrollComplete(false),
    ] else {
    fail("expected erase-display subset")
  }
}

///|
test "stream/csi erase line subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[?K\x1B[?1K\x1B[K\x1B[2K\x1B[4K\x1B[99K\x1B[<1K\x1B[1;2K",
  )
  guard actions ==
    [
      StreamEraseLineRight(true),
      StreamEraseLineLeft(true),
      StreamEraseLineRight(false),
      StreamEraseLineComplete(false),
      StreamEraseLineRightUnlessPendingWrap(false),
    ] else {
    fail("expected erase-line subset")
  }
}

///|
test "stream/csi cursor style subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[ q\x1B[1 q\x1B[?0 q\x1B[q\x1B[1;2 q")
  guard actions ==
    [StreamCursorStyle(Default), StreamCursorStyle(BlinkingBlock)] else {
    fail("expected cursor-style subset")
  }
}

///|
test "stream/csi tab control subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[W\x1B[0W\x1B[2W\x1B[5W\x1B[?2W\x1B[?5W\x1B[?1;2;3W")
  guard actions ==
    [
      StreamTabSet,
      StreamTabSet,
      StreamTabClearCurrent,
      StreamTabClearAll,
      StreamTabReset,
    ] else {
    fail("expected tab-control subset")
  }
}

///|
test "stream/csi tab clear subset and overflow regression" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[0g\x1B[3g\x1B[388888888888888888888888888888888888g")
  guard actions == [StreamTabClearCurrent, StreamTabClearAll] else {
    fail("expected tab-clear subset")
  }
}

///|
test "stream/csi tab clear ignores empty and multi-param forms" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[g\x1B[1;2g\x1B[0g")
  guard actions == [StreamTabClearCurrent] else {
    fail("expected unsupported tab-clear forms to stay silent")
  }
}

///|
test "stream/csi insert blanks subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[42@\x1B[0@\x1B[?42@")
  guard actions == [StreamInsertBlanks(42), StreamInsertBlanks(1)] else {
    fail("expected insert-blanks subset")
  }
}

///|
test "stream/csi insert blanks defaults and ignores multi-param forms" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[@\x1B[1;2@\x1B[3@")
  guard actions == [StreamInsertBlanks(1), StreamInsertBlanks(3)] else {
    fail("expected default insert-blanks and ignored multi-param form")
  }
}

///|
test "stream/csi shift escape subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[>s\x1B[>0s\x1B[>1s\x1B[>2s\x1B[1 s")
  guard actions ==
    [
      StreamMouseShiftCapture(false),
      StreamMouseShiftCapture(false),
      StreamMouseShiftCapture(true),
    ] else {
    fail("expected shift-escape subset")
  }
}

///|
test "stream/csi save and restore cursor controls" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[s\x1B[u\x1B[1s")
  guard actions ==
    [
      StreamLeftAndRightMarginAmbiguous,
      StreamRestoreCursor,
      StreamLeftAndRightMargin({ top_left: 1, bottom_right: 0, }),
    ] else {
    fail("expected save/restore cursor control subset")
  }
}

///|
test "stream/csi cursor motion subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[A\x1B[5k\x1B[B\x1B[2D\x1B[3j\x1B[G\x1B[\x60\x1B[7\x60\x1B[a\x1B[8a\x1B[d\x1B[9d\x1B[e\x1B[10e\x1B[1;2A\x1B[?3B",
  )
  guard actions ==
    [
      StreamCursorUp(CursorMovement(1)),
      StreamCursorUp(CursorMovement(5)),
      StreamCursorDown(CursorMovement(1)),
      StreamCursorLeft(CursorMovement(2)),
      StreamCursorLeft(CursorMovement(3)),
      StreamCursorCol(CursorMovement(1)),
      StreamCursorCol(CursorMovement(1)),
      StreamCursorCol(CursorMovement(7)),
      StreamCursorColRelative(CursorMovement(1)),
      StreamCursorColRelative(CursorMovement(8)),
      StreamCursorRow(CursorMovement(1)),
      StreamCursorRow(CursorMovement(9)),
      StreamCursorRowRelative(CursorMovement(1)),
      StreamCursorRowRelative(CursorMovement(10)),
    ] else {
    fail("expected cursor motion subset")
  }
}

///|
test "stream/csi cursor position and tab movement subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[E\x1B[2F\x1B[H\x1B[3H\x1B[4;5f\x1B[I\x1B[6Z\x1B[1;2H\x1B[1;2;3H\x1B[?3I",
  )
  guard actions ==
    [
      StreamCursorDown(CursorMovement(1)),
      StreamCarriageReturn,
      StreamCursorUp(CursorMovement(2)),
      StreamCarriageReturn,
      StreamCursorPos({ row: 1, col: 1, }),
      StreamCursorPos({ row: 3, col: 1, }),
      StreamCursorPos({ row: 4, col: 5, }),
      StreamHorizontalTab(1),
      StreamHorizontalTabBack(6),
      StreamCursorPos({ row: 1, col: 2, }),
    ] else {
    fail("expected cursor position and tab movement subset")
  }
}

///|
test "stream/csi editing count subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[L\x1B[2M\x1B[3P\x1B[S\x1B[4T\x1B[5X\x1B[b\x1B[6b\x1B[1;2L\x1B[?3P",
  )
  guard actions ==
    [
      StreamInsertLines(1),
      StreamDeleteLines(2),
      StreamDeleteChars(3),
      StreamScrollUp(1),
      StreamScrollDown(4),
      StreamEraseChars(5),
      StreamPrintRepeat(1),
      StreamPrintRepeat(6),
    ] else {
    fail("expected editing count subset")
  }
}

///|
test "stream/csi margins subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[r\x1B[3r\x1B[4;5r\x1B[s\x1B[6s\x1B[7;8s\x1B[1;2;3r\x1B[1;2;3s",
  )
  guard actions ==
    [
      StreamTopAndBottomMargin({ top_left: 0, bottom_right: 0, }),
      StreamTopAndBottomMargin({ top_left: 3, bottom_right: 0, }),
      StreamTopAndBottomMargin({ top_left: 4, bottom_right: 5, }),
      StreamLeftAndRightMarginAmbiguous,
      StreamLeftAndRightMargin({ top_left: 6, bottom_right: 0, }),
      StreamLeftAndRightMargin({ top_left: 7, bottom_right: 8, }),
    ] else {
    fail("expected margin subset")
  }
}

///|
test "stream/csi save and restore mode subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[?6s\x1B[?69;7s\x1B[?6r\x1B[?69;7r\x1B[?9999s\x1B[?9999r",
  )
  guard actions ==
    [
      StreamSaveMode(Origin),
      StreamSaveMode(EnableLeftAndRightMargin),
      StreamSaveMode(Wraparound),
      StreamRestoreMode(Origin),
      StreamRestoreMode(EnableLeftAndRightMargin),
      StreamRestoreMode(Wraparound),
    ] else {
    fail("expected save/restore mode subset")
  }
}

///|
test "stream/csi margin and mode invalid forms stay silent" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[>1r\x1B[>2s\x1B[1;2;3r\x1B[1;2;3s")
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected invalid margin and mode forms to stay silent")
  }
}

///|
test "stream/esc control and reset subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1BD\x1BE\x1BH\x1BM\x1BV\x1BW\x1BZ\x1Bc\x1B#8\x1B(8\x1B[8",
  )
  guard actions ==
    [
      StreamIndex,
      StreamNextLine,
      StreamTabSet,
      StreamReverseIndex,
      StreamProtectedModeIso,
      StreamProtectedModeOff,
      StreamDeviceAttributes(Primary),
      StreamFullReset,
      StreamDecaln,
    ] else {
    fail("expected ESC control and reset subset")
  }
}

///|
test "stream/csi device and protected subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[c\x1B[>c\x1B[=c\x1B[5n\x1B[?996n\x1B[>n\x1B[4$p\x1B[?9999$p\x1B[\"q\x1B[1\"q\x1B[2\"q\x1B[>q\x1B[0$}\x1B[1$}",
  )
  guard actions ==
    [
      StreamDeviceAttributes(Primary),
      StreamDeviceAttributes(Secondary),
      StreamDeviceAttributes(Tertiary),
      StreamDeviceStatus(OperatingStatus),
      StreamDeviceStatus(ColorScheme),
      StreamModifyKeyFormat(OtherKeysNumericExcept),
      StreamRequestMode(Insert),
      StreamRequestModeUnknown(@vt.mode_tag(9999, false)),
      StreamProtectedModeOff,
      StreamProtectedModeDec,
      StreamProtectedModeOff,
      StreamXtversion,
      StreamActiveStatusDisplay(Main),
      StreamActiveStatusDisplay(StatusLine),
    ] else {
    fail("expected CSI device and protected subset")
  }
}

///|
test "stream/csi device and protected invalid forms stay silent" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[1;2n\x1B[?5;6n\x1B[$p\x1B[1;2$p\x1B[3\"q\x1B[2$}\x1B[$}\x1B[?0$}\x1B[!c",
  )
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected invalid CSI device and protected forms to stay silent")
  }
}

///|
test "stream/csi sgr subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[m\x1B[1m\x1B[4:3m\x1B[38;2;1;2;3m\x1B[1:2m\x1B[58:5:9m",
  )
  guard actions ==
    [
      StreamSetAttribute(Unset),
      StreamSetAttribute(Bold),
      StreamSetAttribute(Underline(Curly)),
      StreamSetAttribute(DirectColorFg(@color.RGB::new(1, 2, 3))),
      StreamSetAttribute(Unknown({ full: [1, 2], partial: [1, 2], })),
      StreamSetAttribute(Color256Underline(9)),
    ] else {
    fail("expected CSI m SGR subset")
  }
}

///|
test "stream/csi modify key format subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[>m\x1B[>0m\x1B[>1m\x1B[>2m\x1B[>4m\x1B[>4;2m\x1B[>0;9m\x1B[>1;9m\x1B[>2;9m",
  )
  guard actions ==
    [
      StreamModifyKeyFormat(Legacy),
      StreamModifyKeyFormat(Legacy),
      StreamModifyKeyFormat(CursorKeys),
      StreamModifyKeyFormat(FunctionKeys),
      StreamModifyKeyFormat(OtherKeysNone),
      StreamModifyKeyFormat(OtherKeysNumeric),
      StreamModifyKeyFormat(Legacy),
      StreamModifyKeyFormat(CursorKeys),
      StreamModifyKeyFormat(FunctionKeys),
    ] else {
    fail("expected CSI > m modify-key-format subset")
  }
}

///|
test "stream/csi modify key format invalid forms stay silent" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[>3m\x1B[>5m\x1B[>4;1m\x1B[>4;2;3m\x1B[=1m\x1B[?4m\x1B[0~",
  )
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected invalid CSI > m forms to stay silent")
  }
}

///|
test "stream/csi kitty keyboard subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[?u\x1B[?1u\x1B[>u\x1B[>3u\x1B[<u\x1B[<5u\x1B[=u\x1B[=4u\x1B[=5;2u\x1B[=6;3u",
  )
  guard actions ==
    [
      StreamKittyKeyboardQuery,
      StreamKittyKeyboardQuery,
      StreamKittyKeyboardPush(KittyKeyboardFlags(0)),
      StreamKittyKeyboardPush(KittyKeyboardFlags(3)),
      StreamKittyKeyboardPop(1),
      StreamKittyKeyboardPop(5),
      StreamKittyKeyboardSet(KittyKeyboardFlags(0)),
      StreamKittyKeyboardSet(KittyKeyboardFlags(4)),
      StreamKittyKeyboardSetOr(KittyKeyboardFlags(5)),
      StreamKittyKeyboardSetNot(KittyKeyboardFlags(6)),
    ] else {
    fail("expected CSI u kitty keyboard subset")
  }
}

///|
test "stream/csi kitty keyboard upstream tolerance subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[>1;9u\x1B[<1;9u\x1B[=7;2;99u")
  guard actions ==
    [
      StreamKittyKeyboardPush(KittyKeyboardFlags(0)),
      StreamKittyKeyboardPop(1),
      StreamKittyKeyboardSetOr(KittyKeyboardFlags(7)),
    ] else {
    fail("expected CSI u tolerance subset")
  }
}

///|
test "stream/csi kitty keyboard invalid forms stay silent" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[>32u\x1B[=32u\x1B[=1;4u\x1B[!u")
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected invalid CSI u forms to stay silent")
  }
}

///|
test "stream/csi size report subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[14t\x1B[16t\x1B[18t\x1B[21t")
  guard actions ==
    [
      StreamSizeReport(Csi14t),
      StreamSizeReport(Csi16t),
      StreamSizeReport(Csi18t),
      StreamSizeReport(Csi21t),
    ] else {
    fail("expected XTWINOPS size-report subset")
  }
}

///|
test "stream/csi invalid size report forms stay silent" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[19t\x1B[14;1t\x1B[21;2t\x1B[>14t")
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected invalid CSI t size-report forms to stay silent")
  }
}

///|
test "stream/csi title stack subset" {
  let (stream, actions) = new_stream()
  stream.next_slice(
    b"\x1B[22;0t\x1B[22;2t\x1B[22;0;5t\x1B[23;0t\x1B[23;2t\x1B[23;0;5t",
  )
  guard actions ==
    [
      StreamTitlePush(0),
      StreamTitlePush(0),
      StreamTitlePush(5),
      StreamTitlePop(0),
      StreamTitlePop(0),
      StreamTitlePop(5),
    ] else {
    fail("expected title push/pop subset")
  }
}

///|
test "stream/csi title stack rejects unsupported scopes and arity" {
  let (stream, actions) = new_stream()
  stream.next_slice(b"\x1B[22;1t\x1B[23;1t\x1B[22t\x1B[23t\x1B[22;0;5;9t")
  let expected_empty : Array[@vt.StreamAction] = []
  guard actions == expected_empty else {
    fail("expected invalid title stack forms to stay silent")
  }
}

///|
test "stream/csi fast paths preserve events at every chunk split" {
  let inputs : Array[Bytes] = [
    b"a\x1b[31mred\x1b[0m\x1b[12;34H!", b"\x1b[38:2::240:143:104mA\x1b[1;4;0mB",
    b"\x1b[1\x07;2\x0aH\x1b[1\x0e;2\x0fH", b"\x1b[1\x10\x17\x19\x1c\x1f\x7f;2H",
    b"\x1b[12\x18z\x1b[34\x1ay\x1b[0m", b"\x1b[?2026$p\x1b[65536C\x1b[1:2H\x1b[0m",
    b"\xe4\xb8\xad\xe2\x1b[31mX\x1b[0m\xe4\xb8\xad", b"\x1b]0;title\x07\x1b[31m\x1bP1;2+qabc\x1b\\\x1b_apc\x1b\\",
    b"\x1b[1:2$\x1b\x1b[3m\x1b[0m",
  ]
  for input in inputs {
    let (byte_stream, expected) = new_stream()
    for byte in input {
      byte_stream.next(byte)
    }
    for split in 0..<=input.length() {
      let (chunk_stream, actual) = new_stream()
      chunk_stream.next_slice(input[:split].to_owned())
      chunk_stream.next_slice(input[split:].to_owned())
      assert_eq(actual, expected)
    }
  }
}

///|
test "stream/osc batch path matches byte-by-byte across terminators and splits" {
  let samples : Array[Bytes] = [
    b"\x1B]0;title\x07A", b"\x1B]0;title\x1B\\B", b"\x1B]0;ab\x00\x01cd\x07\x1B]4;1;rgb:0102/0304/0506\x07\x1B]11;#1e1e2e\x1B\\",
    b"\x1B]0;interrupted\x1B[1mX", b"\x1B]0;aborted\x18Y\x1B]0;sub\x1AZ", b"\x1B]0;\xE4\xB8\xAD\xE6\x96\x87\x07\x1B]2;ok\x1B]0;chained\x07",
  ]
  for sample in samples {
    let (ref_stream, ref_actions) = new_stream()
    for b in sample {
      ref_stream.next(b)
    }

    let (whole_stream, whole_actions) = new_stream()
    whole_stream.next_slice(sample)
    guard whole_actions == ref_actions else {
      fail("expected whole next_slice OSC parity for \{sample}")
    }

    for split in 0..<=sample.length() {
      let (split_stream, split_actions) = new_stream()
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
    let (ref_stream, ref_actions) = new_stream()
    for b in sample {
      ref_stream.next(b)
    }

    let (whole_stream, whole_actions) = new_stream()
    whole_stream.next_slice(sample)
    guard whole_actions == ref_actions else {
      fail("expected whole next_slice CSI parity for \{sample}")
    }

    for split in 0..<=sample.length() {
      let (split_stream, split_actions) = new_stream()
      split_stream.next_slice(sample[0:split].to_owned())
      split_stream.next_slice(sample[split:].to_owned())
      guard split_actions == ref_actions else {
        fail("expected split=\{split} next_slice CSI parity for \{sample}")
      }
    }
  }
}

///|
struct TypedSgrRecorder {
  actions : Array[@vt.StreamAction]
  vt_actions : Array[@vt.StreamAction]
}

///|
impl StreamHandler for TypedSgrRecorder with fn vt(self, action) {
  self.vt_actions.push(action)
  self.actions.push(action)
}

///|
impl StreamHandler for TypedSgrRecorder with fn print(self, codepoint) {
  self.actions.push(StreamPrint(codepoint))
}

///|
impl StreamHandler for TypedSgrRecorder with fn set_attribute(self, attribute) {
  self.actions.push(StreamSetAttribute(attribute))
}

///|
test "stream/typed SGR override preserves default event ordering" {
  let (default_stream, default_actions) = new_stream()
  let typed_actions : Array[@vt.StreamAction] = []
  let vt_actions : Array[@vt.StreamAction] = []
  let typed_stream = @vt.Stream::new(TypedSgrRecorder::{
    actions: typed_actions,
    vt_actions,
  })
  let bytes = b"\x1B[m\x1B[1;3;4:3;38;5;7;48:2::1:2:3mX\r"
  default_stream.next_slice(bytes)
  typed_stream.next_slice(bytes)
  let expected : Array[@vt.StreamAction] = [
    StreamSetAttribute(Unset),
    StreamSetAttribute(Bold),
    StreamSetAttribute(Italic),
    StreamSetAttribute(Underline(Curly)),
    StreamSetAttribute(Color256Fg(7)),
    StreamSetAttribute(DirectColorBg(@color.RGB::new(1, 2, 3))),
    StreamPrint(b'X'.to_uint()),
    StreamCarriageReturn,
  ]
  guard default_actions == expected && typed_actions == expected else {
    fail("expected ordered attributes and adjacent print/control events")
  }
  for suffix in [b"\x1B[38;2m", b"\x1B[0m"] {
    default_stream.next_slice(suffix)
    typed_stream.next_slice(suffix)
    guard default_actions == typed_actions else {
      fail("expected truncated and reset SGR to preserve default events")
    }
  }
  guard vt_actions == [StreamCarriageReturn] else {
    fail("typed SGR override must bypass vt attribute deliveries")
  }
}

///|
test "stream/default and typed SGR handlers retain owned unknown slices" {
  let (default_stream, default_actions) = new_stream()
  let typed_actions : Array[@vt.StreamAction] = []
  let typed_stream = @vt.Stream::new(TypedSgrRecorder::{
    actions: typed_actions,
    vt_actions: [],
  })
  default_stream.next_slice(b"\x1B[1;999;4m")
  typed_stream.next_slice(b"\x1B[1;999;4m")
  guard default_actions[1] is StreamSetAttribute(Unknown(default_unknown)) &&
    typed_actions[1] is StreamSetAttribute(Unknown(typed_unknown)) else {
    fail("expected both handlers to retain an unknown attribute")
  }
  default_stream.next_slice(b"\x1B[38;5;12;0m")
  typed_stream.next_slice(b"\x1B[38;5;12;0m")
  guard default_unknown.full == [1, 999, 4] &&
    default_unknown.partial == [999, 4] &&
    typed_unknown.full == [1, 999, 4] &&
    typed_unknown.partial == [999, 4] else {
    fail("later CSI must not overwrite retained full or partial params")
  }
  guard default_actions == typed_actions else {
    fail("expected equal retained and subsequent attribute sequences")
  }
}
