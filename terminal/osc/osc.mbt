///|
const OscMaxBuf : Int32 = 2048

///|
#derive(Eq, Debug)
pub(all) enum Terminator {
  St
  Bel
}

///|
pub fn terminator_init(ch : Byte?) -> Terminator {
  match ch {
    Some(0x07) => Bel
    _ => St
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ColorOperation {
  Osc4
  Osc5
  Osc10
  Osc11
  Osc12
  Osc13
  Osc14
  Osc15
  Osc16
  Osc17
  Osc18
  Osc19
  Osc104
  Osc110
  Osc111
  Osc112
  Osc113
  Osc114
  Osc115
  Osc116
  Osc117
  Osc118
  Osc119
}

///|
#derive(Eq, Debug)
pub(all) enum ColorTarget {
  Palette(Byte)
  Special(@color.Special)
  Dynamic(@color.Dynamic)
}

///|
#derive(Eq, Debug)
pub struct ColoredTarget {
  target : ColorTarget
  color : @color.RGB
}

///|
pub fn ColoredTarget::new(
  target : ColorTarget,
  color : @color.RGB,
) -> ColoredTarget {
  { target, color, }
}

///|
pub fn ColoredTarget::target(self : ColoredTarget) -> ColorTarget {
  self.target
}

///|
pub fn ColoredTarget::color(self : ColoredTarget) -> @color.RGB {
  self.color
}

///|
#derive(Eq, Debug)
pub(all) enum ColorRequest {
  Set(ColoredTarget)
  Query(ColorTarget)
  Reset(ColorTarget)
  ResetPalette
}

///|
#derive(Eq, Debug)
#valtype
pub struct ColorCommand {
  requests : Array[ColorRequest]
  op : ColorOperation
  terminator : Terminator
}

///|
pub fn ColorCommand::new(
  op : ColorOperation,
  requests : Array[ColorRequest],
  terminator : Terminator,
) -> ColorCommand {
  { op, requests, terminator, }
}

///|
pub fn ColorCommand::op(self : ColorCommand) -> ColorOperation {
  self.op
}

///|
pub fn ColorCommand::requests(self : ColorCommand) -> Array[ColorRequest] {
  self.requests
}

///|
pub fn ColorCommand::terminator(self : ColorCommand) -> Terminator {
  self.terminator
}

///|
#derive(Eq, Debug)
pub struct HyperlinkStart {
  uri : String
  id : String?
}

///|
pub fn HyperlinkStart::uri(self : HyperlinkStart) -> String {
  self.uri
}

///|
pub fn HyperlinkStart::id(self : HyperlinkStart) -> String? {
  self.id
}

///|
#derive(Eq, Debug)
pub struct ClipboardContents {
  kind : Byte
  data : String
}

///|
pub fn ClipboardContents::kind(self : ClipboardContents) -> Byte {
  self.kind
}

///|
pub fn ClipboardContents::data(self : ClipboardContents) -> String {
  self.data
}

///|
#derive(Eq, Debug)
pub(all) enum Command {
  Invalid
  ChangeWindowTitle(String)
  ChangeWindowIcon(String)
  ClipboardContents(ClipboardContents)
  KittyClipboardProtocol(KittyClipboardOsc)
  KittyColorProtocol(KittyColorOsc)
  KittyTextSizing(KittyTextSizingOsc)
  ShowDesktopNotification(DesktopNotification)
  HyperlinkStart(HyperlinkStart)
  HyperlinkEnd
  ConEmuSleep(ConEmuSleep)
  ConEmuShowMessageBox(String)
  ConEmuChangeTabTitle(ConEmuTabTitleChange)
  ConEmuProgressReport(ConEmuProgressReport)
  ConEmuWaitInput
  ConEmuGuiMacro(String)
  ConEmuRunProcess(String)
  ConEmuOutputEnvironmentVariable(String)
  ConEmuXtermEmulation(ConEmuXtermEmulation)
  ConEmuComment(String)
  ContextSignal(ContextSignalOsc)
  SemanticPrompt(SemanticPrompt)
  ReportPwd(String)
  MouseShape(String)
  ColorOperation(ColorCommand)
}

///|
priv enum OscParserState {
  Start
  Invalid
  Prefix0
  Prefix1
  Prefix2
  Prefix3
  Prefix30
  Prefix300
  Prefix3008
  Prefix21
  Prefix4
  Prefix5
  Prefix55
  Prefix52
  Prefix552
  Prefix5522
  Prefix6
  Prefix66
  Prefix7
  Prefix77
  Prefix777
  Prefix8
  Prefix9
  Prefix10
  Prefix11
  Prefix12
  Prefix13
  Prefix133
  Prefix1337
  Prefix14
  Prefix15
  Prefix16
  Prefix17
  Prefix18
  Prefix19
  Prefix22
  Prefix104
  Prefix110
  Prefix111
  Prefix112
  Prefix113
  Prefix114
  Prefix115
  Prefix116
  Prefix117
  Prefix118
  Prefix119
}

///|
/// Abstract (no `pub`): the parser package builds one via `OscParser::new` and
/// drives it through `next`/`end`/`reset`/`deinit`, so its capture state stays
/// sealed across the package boundary.
struct OscParser {
  mut state : OscParserState
  mut capturing : Bool
  // Accumulate into a `FixedArray[Byte]` + length rather than a growable
  // `Array[Byte]`: at `end()` the backing array reinterprets to `Bytes` for free
  // (`%identity`), so the capture freezes to a zero-copy `BytesView` with no
  // snapshot copy. The array is reused across commands (length 0 = empty).
  mut buffer : FixedArray[Byte]
  mut buffer_len : Int32
}
// No `derive(Debug)`: `buffer` is reused across commands and reset only rewinds
// `buffer_len`, so the backing array keeps stale bytes past the live capture.
// Deriving Debug would format the whole array and leak prior OSC payloads
// (e.g. OSC 52/5522/66 clipboard content). Nothing inspects the parser, so the
// derive is dropped outright rather than hidden behind a custom Show.

///|
const OscCaptureInitCap : Int32 = 64

///|
pub fn OscParser::new() -> OscParser {
  {
    state: Start,
    capturing: false,
    buffer: FixedArray::make(OscCaptureInitCap, 0),
    buffer_len: 0,
  }
}

///|
pub fn OscParser::deinit(self : OscParser) -> Unit {
  self.reset()
}

///|
pub fn OscParser::reset(self : OscParser) -> Unit {
  self.state = Start
  self.capturing = false
  // An allocating capture (OSC 52/5522/66) can grow the backing array without
  // bound; don't pin that peak for the parser's lifetime. Only the bounded
  // steady-state buffer (<= OscMaxBuf) is worth reusing across commands.
  if self.buffer.length() > OscMaxBuf {
    self.buffer = FixedArray::make(OscCaptureInitCap, 0)
  }
  self.buffer_len = 0
}

///|
fn OscParser::start_capture(self : OscParser) -> Unit {
  self.capturing = true
  self.buffer_len = 0
}

///|
fn OscParser::push_capture(self : OscParser, byte : Byte) -> Unit {
  if !self.allocating_capture() && self.buffer_len >= OscMaxBuf - 1 {
    self.state = Invalid
    self.capturing = false
    self.buffer_len = 0
  } else {
    if self.buffer_len == self.buffer.length() {
      let grown = FixedArray::make(self.buffer.length() * 2, (0 : Byte))
      self.buffer.blit_to(grown, len=self.buffer_len)
      self.buffer = grown
    }
    self.buffer[self.buffer_len] = byte
    self.buffer_len += 1
  }
}

///|
fn OscParser::allocating_capture(self : OscParser) -> Bool {
  match self.state {
    Prefix52 | Prefix5522 | Prefix66 => true
    _ => false
  }
}

///|
pub fn OscParser::next(self : OscParser, byte : Byte) -> Unit {
  if self.capturing {
    self.push_capture(byte)
    return
  }

  match self.state {
    Invalid => ()
    Start =>
      match byte {
        b'0' => self.state = Prefix0
        b'1' => self.state = Prefix1
        b'2' => self.state = Prefix2
        b'3' => self.state = Prefix3
        b'4' => self.state = Prefix4
        b'5' => self.state = Prefix5
        b'6' => self.state = Prefix6
        b'7' => self.state = Prefix7
        b'8' => self.state = Prefix8
        b'9' => self.state = Prefix9
        _ => self.state = Invalid
      }
    Prefix0 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix1 =>
      match byte {
        b';' => self.start_capture()
        b'0' => self.state = Prefix10
        b'1' => self.state = Prefix11
        b'2' => self.state = Prefix12
        b'3' => self.state = Prefix13
        b'4' => self.state = Prefix14
        b'5' => self.state = Prefix15
        b'6' => self.state = Prefix16
        b'7' => self.state = Prefix17
        b'8' => self.state = Prefix18
        b'9' => self.state = Prefix19
        _ => self.state = Invalid
      }
    Prefix2 =>
      match byte {
        b';' => self.start_capture()
        b'1' => self.state = Prefix21
        b'2' => self.state = Prefix22
        _ => self.state = Invalid
      }
    Prefix3 =>
      if byte == b'0' {
        self.state = Prefix30
      } else {
        self.state = Invalid
      }
    Prefix30 =>
      if byte == b'0' {
        self.state = Prefix300
      } else {
        self.state = Invalid
      }
    Prefix300 =>
      if byte == b'8' {
        self.state = Prefix3008
      } else {
        self.state = Invalid
      }
    Prefix3008 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix21 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix4 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix5 =>
      match byte {
        b';' => self.start_capture()
        b'5' => self.state = Prefix55
        b'2' => self.state = Prefix52
        _ => self.state = Invalid
      }
    Prefix55 =>
      if byte == b'2' {
        self.state = Prefix552
      } else {
        self.state = Invalid
      }
    Prefix52 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix552 =>
      if byte == b'2' {
        self.state = Prefix5522
      } else {
        self.state = Invalid
      }
    Prefix5522 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix6 =>
      if byte == b'6' {
        self.state = Prefix66
      } else {
        self.state = Invalid
      }
    Prefix66 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix7 =>
      match byte {
        b';' => self.start_capture()
        b'7' => self.state = Prefix77
        _ => self.state = Invalid
      }
    Prefix77 =>
      if byte == b'7' {
        self.state = Prefix777
      } else {
        self.state = Invalid
      }
    Prefix777 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix8 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix9 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix10 =>
      match byte {
        b';' => self.start_capture()
        b'4' => self.state = Prefix104
        _ => self.state = Invalid
      }
    Prefix11 =>
      match byte {
        b';' => self.start_capture()
        b'0' => self.state = Prefix110
        b'1' => self.state = Prefix111
        b'2' => self.state = Prefix112
        b'3' => self.state = Prefix113
        b'4' => self.state = Prefix114
        b'5' => self.state = Prefix115
        b'6' => self.state = Prefix116
        b'7' => self.state = Prefix117
        b'8' => self.state = Prefix118
        b'9' => self.state = Prefix119
        _ => self.state = Invalid
      }
    Prefix12 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix13 =>
      if byte == b';' {
        self.start_capture()
      } else if byte == b'3' {
        self.state = Prefix133
      } else {
        self.state = Invalid
      }
    Prefix133 =>
      match byte {
        b';' => self.start_capture()
        b'7' => self.state = Prefix1337
        _ => self.state = Invalid
      }
    Prefix1337 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix14 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix15 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix16 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix17 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix18 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix19 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix22 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix104 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix110 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix111 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix112 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix113 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix114 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix115 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix116 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix117 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix118 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
    Prefix119 =>
      if byte == b';' {
        self.start_capture()
      } else {
        self.state = Invalid
      }
  }
}

///|
pub fn OscParser::end(self : OscParser, terminator_ch : Byte?) -> Command? {
  // Freeze the capture buffer to a zero-copy `BytesView`: the `FixedArray[Byte]`
  // reinterprets to `Bytes` for free, then we slice `[0:len]`. Sound because no
  // view escapes this call — Command fields own their bytes (`.to_owned()` /
  // decoded `String`), so reusing `self.buffer` next command can't alias them.
  let buffer = self.buffer.unsafe_reinterpret_as_bytes()[0:self.buffer_len]
  let result : Command? = match self.state {
    Start => None
    Invalid => None
    Prefix0 =>
      captured_command(
        self.capturing,
        ChangeWindowTitle(captured_string(buffer)),
      )
    Prefix1 =>
      captured_command(
        self.capturing,
        ChangeWindowIcon(captured_string(buffer)),
      )
    Prefix2 =>
      captured_command(
        self.capturing,
        ChangeWindowTitle(captured_string(buffer)),
      )
    Prefix3 => None
    Prefix30 => None
    Prefix300 => None
    Prefix3008 =>
      if self.capturing {
        parse_context_signal_command(buffer)
      } else {
        None
      }
    Prefix21 =>
      if self.capturing {
        parse_kitty_color_command(buffer, terminator_ch)
      } else {
        None
      }
    Prefix4 => Some(parse_color_command(Prefix4, buffer, terminator_ch))
    Prefix5 => Some(parse_color_command(Prefix5, buffer, terminator_ch))
    Prefix52 =>
      if self.capturing {
        parse_clipboard_command(buffer)
      } else {
        None
      }
    Prefix55 => None
    Prefix552 => None
    Prefix5522 =>
      if self.capturing {
        Some(parse_kitty_clipboard_command(buffer, terminator_ch))
      } else {
        None
      }
    Prefix6 => None
    Prefix66 =>
      if self.capturing {
        parse_kitty_text_sizing_command(buffer, terminator_ch)
      } else {
        None
      }
    Prefix7 =>
      captured_command(self.capturing, ReportPwd(captured_string(buffer)))
    Prefix77 => None
    Prefix777 =>
      if self.capturing {
        parse_rxvt_extension_command(buffer)
      } else {
        None
      }
    Prefix8 =>
      if self.capturing {
        parse_hyperlink_command(buffer)
      } else {
        None
      }
    Prefix9 =>
      if self.capturing {
        Some(parse_osc9_command(buffer))
      } else {
        None
      }
    Prefix10 => Some(parse_color_command(Prefix10, buffer, terminator_ch))
    Prefix11 => Some(parse_color_command(Prefix11, buffer, terminator_ch))
    Prefix12 => Some(parse_color_command(Prefix12, buffer, terminator_ch))
    Prefix13 => Some(parse_color_command(Prefix13, buffer, terminator_ch))
    Prefix133 =>
      if self.capturing {
        parse_semantic_prompt_command(buffer)
      } else {
        None
      }
    Prefix1337 =>
      if self.capturing {
        parse_iterm2_command(buffer)
      } else {
        None
      }
    Prefix14 => Some(parse_color_command(Prefix14, buffer, terminator_ch))
    Prefix15 => Some(parse_color_command(Prefix15, buffer, terminator_ch))
    Prefix16 => Some(parse_color_command(Prefix16, buffer, terminator_ch))
    Prefix17 => Some(parse_color_command(Prefix17, buffer, terminator_ch))
    Prefix18 => Some(parse_color_command(Prefix18, buffer, terminator_ch))
    Prefix19 => Some(parse_color_command(Prefix19, buffer, terminator_ch))
    Prefix22 =>
      captured_command(self.capturing, MouseShape(captured_string(buffer)))
    Prefix104 => Some(parse_color_command(Prefix104, buffer, terminator_ch))
    Prefix110 => Some(parse_color_command(Prefix110, buffer, terminator_ch))
    Prefix111 => Some(parse_color_command(Prefix111, buffer, terminator_ch))
    Prefix112 => Some(parse_color_command(Prefix112, buffer, terminator_ch))
    Prefix113 => Some(parse_color_command(Prefix113, buffer, terminator_ch))
    Prefix114 => Some(parse_color_command(Prefix114, buffer, terminator_ch))
    Prefix115 => Some(parse_color_command(Prefix115, buffer, terminator_ch))
    Prefix116 => Some(parse_color_command(Prefix116, buffer, terminator_ch))
    Prefix117 => Some(parse_color_command(Prefix117, buffer, terminator_ch))
    Prefix118 => Some(parse_color_command(Prefix118, buffer, terminator_ch))
    Prefix119 => Some(parse_color_command(Prefix119, buffer, terminator_ch))
  }
  self.reset()
  result
}

///|
fn captured_command(capturing : Bool, command : Command) -> Command? {
  if capturing {
    Some(command)
  } else {
    None
  }
}

///|
fn parse_hyperlink_command(buffer : BytesView) -> Command? {
  let params_end = match @ascii.find_byte(buffer, 0, buffer.length(), b';') {
    Some(index) => index
    None => return None
  }

  let id = parse_hyperlink_id(buffer, params_end)
  let uri = captured_string(buffer[params_end + 1:buffer.length()])
  if uri == "" {
    match id {
      Some(_) => None
      None => Some(HyperlinkEnd)
    }
  } else {
    Some(HyperlinkStart({ uri, id, }))
  }
}

///|
fn parse_hyperlink_id(buffer : BytesView, end_ : Int32) -> String? {
  let mut result : String? = None
  let mut start = 0
  while start <= end_ {
    let segment_end = match @ascii.find_byte(buffer, start, end_, b':') {
      Some(index) => index
      None => end_
    }

    match @ascii.find_byte(buffer, start, segment_end, b'=') {
      Some(eq_index) =>
        if @ascii.slice_equals_ascii(buffer, start, eq_index, "id") &&
          eq_index + 1 < segment_end {
          result = Some(captured_string(buffer[eq_index + 1:segment_end]))
        }
      None => ()
    }

    if segment_end == end_ {
      return result
    }
    start = segment_end + 1
  }
  result
}

///|
fn parse_clipboard_command(buffer : BytesView) -> Command? {
  if buffer.length() == 0 {
    return None
  }

  if buffer[0] == b';' {
    return Some(
      ClipboardContents({
        kind: b'c',
        data: captured_string(buffer[1:buffer.length()]),
      }),
    )
  }

  if buffer.length() < 2 || buffer[1] != b';' {
    return None
  }

  Some(
    ClipboardContents({
      kind: buffer[0],
      data: captured_string(buffer[2:buffer.length()]),
    }),
  )
}

///|
/// Decode a captured byte slice as lossy UTF-8 via the core decoder (simdutf on
/// the native backend for valid UTF-8). The `BytesView` already views the frozen
/// capture buffer, so this decodes in place with no snapshot copy.
fn captured_string(buffer : BytesView) -> String {
  @utf8.decode_lossy(buffer)
}

///|
fn parse_color_command(
  state : OscParserState,
  buffer : BytesView,
  terminator_ch : Byte?,
) -> Command {
  guard color_operation_from_state(state) is Some(op) else { return Invalid }
  ColorOperation({
    op,
    requests: parse_color_requests(op, buffer),
    terminator: terminator_init(terminator_ch),
  })
}

///|
/// Together `token_start` + `token_end` are MoonBit's split of upstream's
/// `tokenizeScalar` `next()`: `token_start` skips empties to a token's start,
/// `token_end` finds that token's end. Callers thread a cursor and slice
/// `body[start:end]` as a view, so tokenizing allocates nothing (no segment
/// array, no per-token copy / Option boxing).
///
/// Start of the next non-empty `;`-token at or after `from`, skipping empty
/// tokens (leading or consecutive `;`). Returns `body.length()` when none
/// remain — so e.g. `4;;1;red` still yields the `1;red` pair.
fn token_start(body : BytesView, from : Int32) -> Int32 {
  let mut cursor = from
  while cursor < body.length() && body[cursor] == b';' {
    cursor += 1
  }
  cursor
}

///|
/// End index (exclusive) of the token beginning at `start`: the next `;` or the
/// end of `body`. `end == body.length()` marks the last token.
fn token_end(body : BytesView, start : Int32) -> Int32 {
  if @ascii.find_byte(body, start, body.length(), b';') is Some(index) {
    index
  } else {
    body.length()
  }
}

///|
fn color_operation_from_state(state : OscParserState) -> ColorOperation? {
  match state {
    Prefix4 => Some(Osc4)
    Prefix5 => Some(Osc5)
    Prefix10 => Some(Osc10)
    Prefix11 => Some(Osc11)
    Prefix12 => Some(Osc12)
    Prefix13 => Some(Osc13)
    Prefix14 => Some(Osc14)
    Prefix15 => Some(Osc15)
    Prefix16 => Some(Osc16)
    Prefix17 => Some(Osc17)
    Prefix18 => Some(Osc18)
    Prefix19 => Some(Osc19)
    Prefix104 => Some(Osc104)
    Prefix110 => Some(Osc110)
    Prefix111 => Some(Osc111)
    Prefix112 => Some(Osc112)
    Prefix113 => Some(Osc113)
    Prefix114 => Some(Osc114)
    Prefix115 => Some(Osc115)
    Prefix116 => Some(Osc116)
    Prefix117 => Some(Osc117)
    Prefix118 => Some(Osc118)
    Prefix119 => Some(Osc119)
    _ => None
  }
}

///|
fn parse_color_requests(
  op : ColorOperation,
  body : BytesView,
) -> Array[ColorRequest] {
  match op {
    Osc4 => parse_get_set_ansi_color(op, body)
    Osc5 => parse_get_set_ansi_color(op, body)
    Osc104 => parse_reset_ansi_color(op, body)
    Osc10 => parse_get_set_dynamic_color(Foreground, body)
    Osc11 => parse_get_set_dynamic_color(Background, body)
    Osc12 => parse_get_set_dynamic_color(Cursor, body)
    Osc13 => parse_get_set_dynamic_color(PointerForeground, body)
    Osc14 => parse_get_set_dynamic_color(PointerBackground, body)
    Osc15 => parse_get_set_dynamic_color(TektronixForeground, body)
    Osc16 => parse_get_set_dynamic_color(TektronixBackground, body)
    Osc17 => parse_get_set_dynamic_color(HighlightBackground, body)
    Osc18 => parse_get_set_dynamic_color(TektronixCursor, body)
    Osc19 => parse_get_set_dynamic_color(HighlightForeground, body)
    Osc110 => parse_reset_dynamic_color(Foreground, body)
    Osc111 => parse_reset_dynamic_color(Background, body)
    Osc112 => parse_reset_dynamic_color(Cursor, body)
    Osc113 => parse_reset_dynamic_color(PointerForeground, body)
    Osc114 => parse_reset_dynamic_color(PointerBackground, body)
    Osc115 => parse_reset_dynamic_color(TektronixForeground, body)
    Osc116 => parse_reset_dynamic_color(TektronixBackground, body)
    Osc117 => parse_reset_dynamic_color(HighlightBackground, body)
    Osc118 => parse_reset_dynamic_color(TektronixCursor, body)
    Osc119 => parse_reset_dynamic_color(HighlightForeground, body)
  }
}

///|
fn parse_get_set_ansi_color(
  op : ColorOperation,
  body : BytesView,
) -> Array[ColorRequest] {
  let result : Array[ColorRequest] = []
  // Read `c;spec` pairs over non-empty `;`-tokens (upstream `tokenizeScalar`
  // drops empty tokens). A missing spec token or any malformed token stops
  // parsing and returns what was accumulated (xterm behavior).
  for cursor = 0 {
    let color_start = token_start(body, cursor)
    if color_start >= body.length() {
      break
    }
    let color_end = token_end(body, color_start)
    guard parse_decimal(body, color_start, color_end) is Some(color) else {
      break
    }
    let spec_start = token_start(body, color_end)
    if spec_start >= body.length() {
      break
    }
    let spec_end = token_end(body, spec_start)
    guard ansi_target_from_index(op, color) is Some(target) else { break }
    if spec_end - spec_start == 1 && body[spec_start] == b'?' {
      result.push(Query(target))
    } else {
      let rgb = try @color.RGB::parse(body[spec_start:spec_end]) catch {
        _ => break
      } noraise {
        rgb => rgb
      }
      result.push(Set({ target, color: rgb, }))
    }
    continue spec_end
  }
  result
}

///|
fn parse_reset_ansi_color(
  op : ColorOperation,
  body : BytesView,
) -> Array[ColorRequest] {
  let result : Array[ColorRequest] = []
  // Thread the `saw_value` accumulator through the loop and break it out, rather
  // than carrying a `mut`.
  let saw_value = for start = 0, saw = false {
    let end_ = token_end(body, start)
    let saw = if start == end_ {
      saw
    } else {
      if parse_decimal(body, start, end_) is Some(color) &&
        ansi_target_from_index(op, color) is Some(target) {
        result.push(Reset(target))
      }
      true
    }
    if end_ == body.length() {
      break saw
    }
    continue end_ + 1, saw
  }
  if !saw_value {
    result.push(ResetPalette)
  }
  result
}

///|
fn parse_get_set_dynamic_color(
  start : @color.Dynamic,
  body : BytesView,
) -> Array[ColorRequest] {
  let result : Array[ColorRequest] = []
  // One spec per successive dynamic slot, over non-empty `;`-tokens (upstream
  // `tokenizeScalar` drops empties). Stop when the tokens or the slots run out,
  // or on a malformed spec. The cursor and next slot thread through the loop.
  for cursor = 0, current = Some(start) {
    guard current is Some(dynamic) else { break }
    let spec_start = token_start(body, cursor)
    if spec_start >= body.length() {
      break
    }
    let spec_end = token_end(body, spec_start)
    if spec_end - spec_start == 1 && body[spec_start] == b'?' {
      result.push(Query(Dynamic(dynamic)))
    } else {
      let rgb = try @color.RGB::parse(body[spec_start:spec_end]) catch {
        _ => break
      } noraise {
        rgb => rgb
      }
      result.push(Set({ target: Dynamic(dynamic), color: rgb, }))
    }
    continue spec_end, dynamic.next()
  }
  result
}

///|
fn parse_reset_dynamic_color(
  dynamic : @color.Dynamic,
  body : BytesView,
) -> Array[ColorRequest] {
  // The loop's own value is whether any non-empty segment was seen — no `mut`.
  let saw_non_empty = for start = 0 {
    let end_ = token_end(body, start)
    if start != end_ {
      break true
    }
    if end_ == body.length() {
      break false
    }
    continue end_ + 1
  }
  if saw_non_empty {
    []
  } else {
    [Reset(Dynamic(dynamic))]
  }
}

///|
fn ansi_target_from_index(op : ColorOperation, value : Int32) -> ColorTarget? {
  match op {
    Osc5 =>
      if special_from_int(value) is Some(special) {
        Some(Special(special))
      } else {
        None
      }
    _ =>
      if value >= 0 && value <= 255 {
        Some(Palette(value.to_byte()))
      } else if value >= 256 {
        if special_from_int(value - 256) is Some(special) {
          Some(Special(special))
        } else {
          None
        }
      } else {
        None
      }
  }
}

///|
fn special_from_int(value : Int32) -> @color.Special? {
  match value {
    0 => Some(Bold)
    1 => Some(Underline)
    2 => Some(Blink)
    3 => Some(Reverse)
    4 => Some(Italic)
    _ => None
  }
}

///|
fn parse_decimal(buffer : BytesView, start : Int32, end_ : Int32) -> Int32? {
  if start >= end_ {
    return None
  }
  let mut result = 0
  for index in start..<end_ {
    let byte = buffer[index]
    if byte < b'0' || byte > b'9' {
      return None
    }
    result = result * 10 + (byte.to_int() - b'0'.to_int())
  }
  Some(result)
}

///|
pub extend Terminator with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend Terminator with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend Terminator with @debug.Debug::{to_repr}

///|
pub extend ColorOperation with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorOperation with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorOperation with @debug.Debug::{to_repr}

///|
pub extend ColorTarget with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorTarget with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorTarget with @debug.Debug::{to_repr}

///|
pub extend ColoredTarget with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ColoredTarget with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ColoredTarget with @debug.Debug::{to_repr}

///|
pub extend ColorRequest with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorRequest with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorRequest with @debug.Debug::{to_repr}

///|
pub extend ColorCommand with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorCommand with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ColorCommand with @debug.Debug::{to_repr}

///|
pub extend HyperlinkStart with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend HyperlinkStart with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend HyperlinkStart with @debug.Debug::{to_repr}

///|
pub extend ClipboardContents with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend ClipboardContents with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend ClipboardContents with @debug.Debug::{to_repr}

///|
pub extend Command with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend Command with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend Command with @debug.Debug::{to_repr}
