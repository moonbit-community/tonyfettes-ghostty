///|
#derive(Eq, Debug)
struct InvokeCharsetAction {
  bank : ActiveSlot
  charset : Slots
  locking : Bool
}

///|
pub fn InvokeCharsetAction::new(
  bank~ : ActiveSlot,
  charset~ : Slots,
  locking~ : Bool,
) -> InvokeCharsetAction {
  { bank, charset, locking, }
}

///|
pub fn InvokeCharsetAction::bank(self : InvokeCharsetAction) -> ActiveSlot {
  self.bank
}

///|
pub fn InvokeCharsetAction::charset(self : InvokeCharsetAction) -> Slots {
  self.charset
}

///|
pub fn InvokeCharsetAction::locking(self : InvokeCharsetAction) -> Bool {
  self.locking
}

///|
#derive(Eq, Debug)
struct ConfigureCharsetAction {
  slot : Slots
  charset : Charset
}

///|
pub fn ConfigureCharsetAction::new(
  slot~ : Slots,
  charset~ : Charset,
) -> ConfigureCharsetAction {
  { slot, charset, }
}

///|
pub fn ConfigureCharsetAction::slot(self : ConfigureCharsetAction) -> Slots {
  self.slot
}

///|
pub fn ConfigureCharsetAction::charset(
  self : ConfigureCharsetAction,
) -> Charset {
  self.charset
}

///|
#derive(Eq, Debug)
struct CursorMovement(UInt16)

///|
pub fn CursorMovement::new(amount : UInt16) -> CursorMovement {
  CursorMovement(amount)
}

///|
pub fn CursorMovement::value(self : CursorMovement) -> UInt16 {
  self.0
}

///|
#derive(Eq, Debug)
#valtype
struct CursorPosition {
  row : UInt16
  col : UInt16
}

///|
pub fn CursorPosition::new(row~ : UInt16, col~ : UInt16) -> CursorPosition {
  { row, col, }
}

///|
pub fn CursorPosition::row(self : CursorPosition) -> UInt16 {
  self.row
}

///|
pub fn CursorPosition::col(self : CursorPosition) -> UInt16 {
  self.col
}

///|
#derive(Eq, Debug)
#valtype
struct Margin {
  top_left : UInt16
  bottom_right : UInt16
}

///|
pub fn Margin::new(top_left~ : UInt16, bottom_right~ : UInt16) -> Margin {
  { top_left, bottom_right, }
}

///|
pub fn Margin::top_left(self : Margin) -> UInt16 {
  self.top_left
}

///|
pub fn Margin::bottom_right(self : Margin) -> UInt16 {
  self.bottom_right
}

///|
const KittyKeyboardFlagsMask : Byte = 0x1F

///|
#derive(Eq, Debug)
struct KittyKeyboardFlags(Byte)

///|
pub fn KittyKeyboardFlags::none() -> KittyKeyboardFlags {
  KittyKeyboardFlags(0)
}

///|
pub fn KittyKeyboardFlags::from_byte(bits : Byte) -> KittyKeyboardFlags {
  KittyKeyboardFlags(bits & KittyKeyboardFlagsMask)
}

///|
pub fn KittyKeyboardFlags::bits(self : KittyKeyboardFlags) -> Byte {
  self.0
}

///|
/// Owned DCS-hook payload. The `Dcs` it is built from borrows the
/// parser's reused buffers, but the hook crosses the public `StreamHandler`
/// boundary and a handler typically keeps DCS state across the following
/// `dcs_put` / `dcs_unhook` bytes (which rewind those buffers), so the views are
/// copied into owned storage here — mirroring upstream `dcs.zig` copying the
/// slices into its stored Command. DCS hooks are rare, so this is off the hot
/// path.
#derive(Eq, Debug)
struct DcsHookPayload {
  intermediates : Bytes
  params : ReadOnlyArray[UInt16]
  final_byte : Byte
}

///|
fn DcsHookPayload::from_dcs(dcs : Dcs) -> DcsHookPayload {
  {
    intermediates: Bytes::from_array(dcs.intermediates.to_owned()),
    params: ReadOnlyArray::from_array(dcs.params.to_owned()),
    final_byte: dcs.final_byte,
  }
}

///|
pub fn DcsHookPayload::intermediates(self : DcsHookPayload) -> Bytes {
  self.intermediates
}

///|
pub fn DcsHookPayload::params(self : DcsHookPayload) -> ReadOnlyArray[UInt16] {
  self.params
}

///|
pub fn DcsHookPayload::final_byte(self : DcsHookPayload) -> Byte {
  self.final_byte
}

///|
#derive(Eq, Debug)
pub(all) enum StreamAction {
  Print(UInt32)
  PrintRepeat(UInt16)
  Bell
  Backspace
  HorizontalTab(UInt16)
  HorizontalTabBack(UInt16)
  Linefeed
  CarriageReturn
  Index
  NextLine
  ReverseIndex
  Enquiry
  InvokeCharset(InvokeCharsetAction)
  ConfigureCharset(ConfigureCharsetAction)
  SaveCursor
  RestoreCursor
  Decaln
  FullReset
  SetMode(Mode)
  ResetMode(Mode)
  RequestMode(Mode)
  RequestModeUnknown(ModeTag)
  CursorUp(CursorMovement)
  CursorDown(CursorMovement)
  CursorLeft(CursorMovement)
  CursorRight(CursorMovement)
  CursorCol(CursorMovement)
  CursorRow(CursorMovement)
  CursorColRelative(CursorMovement)
  CursorRowRelative(CursorMovement)
  CursorPos(CursorPosition)
  EraseDisplayBelow(Bool)
  EraseDisplayAbove(Bool)
  EraseDisplayComplete(Bool)
  EraseDisplayScrollback(Bool)
  EraseDisplayScrollComplete(Bool)
  EraseLineRight(Bool)
  EraseLineLeft(Bool)
  EraseLineComplete(Bool)
  EraseLineRightUnlessPendingWrap(Bool)
  DeleteChars(UInt16)
  EraseChars(UInt16)
  InsertLines(UInt16)
  SetAttribute(SgrAttribute)
  CursorStyle(CursorStyle)
  TabSet
  TabClearCurrent
  TabClearAll
  TabReset
  InsertBlanks(UInt16)
  DeleteLines(UInt16)
  ScrollUp(UInt16)
  ScrollDown(UInt16)
  SaveMode(Mode)
  RestoreMode(Mode)
  TopAndBottomMargin(Margin)
  LeftAndRightMargin(Margin)
  LeftAndRightMarginAmbiguous
  ModifyKeyFormat(ModifyKeyFormat)
  MouseShiftCapture(Bool)
  ProtectedModeOff
  ProtectedModeIso
  ProtectedModeDec
  SizeReport(SizeReportStyle)
  TitlePush(UInt16)
  TitlePop(UInt16)
  Xtversion
  WindowTitle(String)
  ClipboardContents(ClipboardContents)
  ReportPwd(String)
  ShowDesktopNotification(DesktopNotification)
  ProgressReport(ConEmuProgressReport)
  StartHyperlink(HyperlinkStart)
  EndHyperlink
  MouseShape(MouseShape)
  KittyColorReport(KittyColorOsc)
  ColorOperation(ColorCommand)
  SemanticPrompt(SemanticPrompt)
  DeviceAttributes(DeviceAttributeRequest)
  DeviceStatus(DeviceStatusRequest)
  ActiveStatusDisplay(StatusDisplay)
  KittyKeyboardQuery
  KittyKeyboardPush(KittyKeyboardFlags)
  KittyKeyboardPop(UInt16)
  KittyKeyboardSet(KittyKeyboardFlags)
  KittyKeyboardSetOr(KittyKeyboardFlags)
  KittyKeyboardSetNot(KittyKeyboardFlags)
  DcsHook(DcsHookPayload)
  DcsPut(Byte)
  DcsUnhook
  ApcStart
  ApcPut(Byte)
  ApcEnd
}

///|
pub(open) trait StreamHandler {
  fn vt(Self, StreamAction) -> Unit
  // Print hot-path fast lane: the single most frequent action (one call per
  // printable codepoint) bypasses the boxed `StreamAction` union. Routing it
  // through a dedicated typed method avoids allocating + dropping a
  // `Print` box per character (the generic `vt` path boxes; this does
  // not). Mirrors upstream's comptime-specialized `vt(.print, …)`.
  fn print(Self, UInt32) -> Unit
  /// Consume a contiguous run of printable codepoints in stream order. The
  /// default forwards each codepoint to print; overrides replace that delivery.
  fn print_slice(Self, ArrayView[UInt32]) -> Unit = _
  /// Consume an SGR attribute in stream order. The default forwards exactly
  /// one SetAttribute event to vt; overrides replace that delivery.
  /// Unknown attributes own their parameter snapshots and may be retained.
  fn set_attribute(Self, SgrAttribute) -> Unit = _
  /// Consume one APC payload byte in stream order. The default forwards one
  /// ApcPut event to vt; overrides replace that delivery.
  fn apc_put(Self, Byte) -> Unit = _
  /// Consume a contiguous run of APC payload bytes in stream order. The
  /// default forwards each byte to apc_put; overrides replace that delivery.
  fn apc_put_slice(Self, BytesView) -> Unit = _
  /// Whether `Stream::next_slice_step` should pause at an `ApcEnd` boundary
  /// (and on entry before consuming further bytes). Defaults to `false`.
  fn should_pause(Self) -> Bool = _
}

///|
impl StreamHandler with fn print_slice(self, codepoints) {
  for codepoint in codepoints {
    Self::print(self, codepoint)
  }
}

///|
impl StreamHandler with fn set_attribute(self, attribute) {
  Self::vt(self, SetAttribute(attribute))
}

///|
impl StreamHandler with fn apc_put(self, byte) {
  Self::vt(self, ApcPut(byte))
}

///|
impl StreamHandler with fn apc_put_slice(self, data) {
  for byte in data {
    Self::apc_put(self, byte)
  }
}

///|
impl StreamHandler with fn should_pause(_) {
  false
}

///|
// Maximum codepoints decoded per `next_slice_capped` call. Mirrors upstream's
// `cp_buf: [4096]u32` in `nextSlice` (src/terminal/stream.zig) — somewhat
// arbitrary; `next_slice` chunks the input so each capped call's plain-text run
// fits, letting the ground decode reuse one buffer with no per-call allocation.
const CP_BUF_LEN = 4096

///|
struct Stream[H] {
  handler : H
  parser : Parser
  utf8decoder : Utf8Decoder
  // Reused UTF-32 scratch for the ground-state bulk decode
  // (`decode_utf8_until_control_seq`). Allocated once; never escapes the stream.
  cp_buf : FixedArray[UInt32]
  // Reused SGR iterator. `emit_sgr` re-points it at each CSI `m` parameter view
  // via `set_view` instead of allocating a fresh parser per sequence (SGR is a
  // very hot CSI). The stored param view aliases the parser buffer only for the
  // synchronous dispatch window, like the parser's own reused accumulators.
  sgr_parser : SgrParser
  // Deferred transition/entry actions from a single byte whose `ApcEnd` exit
  // action paused `next_slice_step`. Drained before reading further input so
  // parser state and action ordering stay exact across suspension.
  mut pending_transition : Action?
  mut pending_entry : Action?
  // Stepping state active only during `next_slice_step` so synchronous
  // `next_slice` never checks `should_pause` or drops bytes.
  mut stepping : Bool
  mut paused_in_step : Bool
}

///|
pub fn[H] Stream::new(handler : H) -> Stream[H] {
  {
    handler,
    parser: Parser::new(),
    utf8decoder: Utf8Decoder::new(),
    cp_buf: FixedArray::make(CP_BUF_LEN, 0U),
    sgr_parser: SgrParser::new(),
    pending_transition: None,
    pending_entry: None,
    stepping: false,
    paused_in_step: false,
  }
}

///|
/// The handler this stream dispatches to. `Stream` is abstract across the
/// package boundary, so consumers that own the handler (e.g. the terminal
/// `Terminal` stream handler) read it back through here.
pub fn[H] Stream::handler(self : Stream[H]) -> H {
  self.handler
}

///|
pub fn[H : StreamHandler] Stream::next_slice(
  self : Stream[H],
  input : BytesView,
) -> Unit {
  if self.pending_transition is Some(_) || self.pending_entry is Some(_) {
    self.drain_pending_actions()
  }
  // Split the input into chunks that fit `cp_buf`, exactly like upstream's
  // `nextSlice`. Each chunk's ground run decodes into the reused `cp_buf`
  // (one codepoint per input byte at most), so it must not exceed `CP_BUF_LEN`.
  // Partial UTF-8 / escape state straddling a chunk boundary is carried in the
  // decoder/parser and resolved by the next chunk's prologue.
  let total = input.length()
  let mut i = 0
  while i < total {
    let len = if total - i < CP_BUF_LEN { total - i } else { CP_BUF_LEN }
    ignore(self.next_slice_capped(input[i:i + len]))
    i += len
  }
}

///|
/// Advance the stream through `input`, returning the number of bytes consumed.
///
/// Unlike `next_slice`, this runs in stepping mode and checks
/// `H::should_pause(self.handler)` on entry and at `ApcEnd` boundaries while
/// keeping all ground-state, CSI, OSC, and APC-payload bulk fast paths active.
/// Any transition/entry actions on the same byte after a pausing `ApcEnd` (such
/// as a C1 control interrupting an APC) are deferred and dispatched via
/// `drain_pending_actions` or on the next call.
pub fn[H : StreamHandler] Stream::next_slice_step(
  self : Stream[H],
  input : BytesView,
) -> Int32 {
  if H::should_pause(self.handler) {
    return 0
  }
  self.drain_pending_actions()
  let total = input.length()
  let mut i = 0
  self.stepping = true
  self.paused_in_step = false
  while i < total {
    let len = if total - i < CP_BUF_LEN { total - i } else { CP_BUF_LEN }
    let consumed = self.next_slice_capped(input[i:i + len])
    i += consumed
    if self.paused_in_step {
      if self.pending_transition is None &&
        self.pending_entry is None &&
        self.parser.state is Escape &&
        i < total &&
        input[i] == b'\\' {
        self.parser.state = Ground
        i += 1
      }
      break
    }
  }
  self.stepping = false
  self.paused_in_step = false
  i
}

///|
/// Discard any transition/entry actions deferred by a prior `next_slice_step`
/// pause (for example when the owning terminal resets or clears the screen).
pub fn[H] Stream::clear_pending_actions(self : Stream[H]) -> Unit {
  self.pending_transition = None
  self.pending_entry = None
}

///|
/// Dispatch any transition/entry actions deferred when a prior `next_slice_step`
/// paused mid-byte (for example, an `Execute` transition following an `ApcEnd`
/// exit).
pub fn[H : StreamHandler] Stream::drain_pending_actions(
  self : Stream[H],
) -> Unit {
  if self.pending_transition is Some(action) {
    self.pending_transition = None
    self.dispatch_action(action)
  }
  if self.pending_entry is Some(action) {
    self.pending_entry = None
    self.dispatch_action(action)
  }
}

///|
fn[H : StreamHandler] Stream::next_non_utf8_step(
  self : Stream[H],
  byte : Byte,
) -> Unit {
  let actions = self.parser.next_stream(byte)
  let exit_action = actions.exit()
  let transition_action = actions.transition()
  let entry_action = actions.entry()
  if exit_action is Some(action) {
    self.dispatch_action(action)
    if action is ApcEnd && H::should_pause(self.handler) {
      self.pending_transition = transition_action
      self.pending_entry = entry_action
      self.paused_in_step = true
      return
    }
  }
  if transition_action is Some(action) {
    self.dispatch_action(action)
  }
  if entry_action is Some(action) {
    self.dispatch_action(action)
  }
}

///|
fn[H : StreamHandler] Stream::next_slice_capped(
  self : Stream[H],
  input : BytesView,
) -> Int32 {
  let len = input.length()
  let mut offset = 0

  while !self.utf8decoder.is_accept_state() {
    if offset >= len {
      return offset
    }
    self.next_utf8(input[offset])
    offset += 1
  }
  if offset >= len {
    return offset
  }

  offset += self.consume_until_ground(input, offset)
  if offset >= len || self.paused_in_step {
    return offset
  }

  offset += self.consume_all_escapes(input, offset)
  if offset >= len || self.paused_in_step {
    return offset
  }

  // Ground-state fast path, mirroring upstream's `nextSliceCapped` loop: the
  // fused `decode_utf8_until_control_seq` scans to the next ESC and bulk-decodes
  // the plain-text run before it into `cp_buf` in a single pass, then we drain
  // the escapes. The parser is always in the ground state at the top here —
  // `consume_all_escapes` only stops on a non-ESC byte or on exhaustion, and the
  // print/execute path never leaves it non-ground.
  while offset < len {
    let res = decode_utf8_until_control_seq(input[offset:], self.cp_buf)
    let decoded = res.decoded
    let mut i = 0
    while i < decoded {
      let cp = self.cp_buf[i]
      // C0 controls <= 0x0F execute; everything else (incl. 0x10-0x1F and
      // ill-formed U+FFFD) prints. Matches upstream's `cp <= 0xF` dispatch.
      if cp <= 0x0FU {
        match cp {
          0x0AU | 0x0BU | 0x0CU => self.emit(Linefeed)
          0x0DU => self.emit(CarriageReturn)
          _ => self.execute(cp.to_byte())
        }
        i += 1
      } else {
        let run_start = i
        i += 1
        while i < decoded && self.cp_buf[i] > 0x0FU {
          i += 1
        }
        if i - run_start == 1 {
          self.print(cp)
        } else {
          H::print_slice(self.handler, self.cp_buf[run_start:i])
        }
      }
    }
    offset += res.consumed
    if offset >= len {
      break
    }

    // The decoder stopped before ESC: a partial UTF-8 sequence at the chunk's
    // tail. Hand the remainder to the scalar decoder, which buffers it so the
    // next chunk's prologue completes it. (Matches upstream.)
    if input[offset] != 0x1B {
      for b in input[offset:] {
        self.next_utf8(b)
      }
      return len
    }
    offset += self.consume_all_escapes(input, offset)
    if self.paused_in_step {
      return offset
    }
  }
  offset
}

///|
fn[H : StreamHandler] Stream::consume_all_escapes(
  self : Stream[H],
  input : BytesView,
  start : Int32,
) -> Int32 {
  let len = input.length()
  let mut offset = start
  while offset < len && input[offset] == 0x1B {
    if offset + 1 < len {
      let second = input[offset + 1]
      if second == b'[' {
        offset += 2
        offset += self.consume_csi_until_ground(input, offset)
        if self.paused_in_step {
          break
        }
        continue
      }
      if second == b']' {
        // Fast-path `ESC ]` directly into `OscString` without clearing unused
        // CSI/ESC accumulators or routing `']'` through `next_non_utf8`. If the
        // OSC later terminates with `ESC`, `consume_osc_until_ground` clears
        // the parser before entering `Escape`.
        self.parser.state = OscString
        self.parser.osc_parser.reset()
        offset += 2
        offset += self.consume_osc_until_ground(input, offset)
        if self.paused_in_step {
          break
        }
        continue
      }
    }
    self.parser.enter_escape()
    offset += 1
    offset += self.consume_until_ground(input, offset)
    if self.paused_in_step {
      break
    }
  }
  offset - start
}

///|
/// Fast-scan a CSI sequence starting right after `ESC [` without per-byte
/// `transition_for` lookups or `ActionList` / `Action::CsiDispatch` boxing.
/// Common 0/1/2-param sequences dispatch directly from scalar registers without
/// touching `parser.params` / `parser.intermediates`; all other well-formed CSI
/// sequences accumulate into `parser` and call `csi_dispatch` directly; any
/// control byte, ignore state, or chunk boundary falls back to
/// `consume_until_ground` with identical parser state.
fn[H : StreamHandler] Stream::consume_csi_until_ground(
  self : Stream[H],
  input : BytesView,
  start : Int32,
) -> Int32 {
  let len = input.length()
  if start >= len {
    self.parser.clear()
    self.parser.state = CsiEntry
    return 0
  }

  let first = input[start]
  // Fast lane 1: zero-param, zero-intermediate CSI (`ESC [ <final>`).
  if first >= 0x40 && first <= 0x7E {
    self.parser.state = Ground
    match first {
      b'm' => H::set_attribute(self.handler, Unset)
      b'H' | b'f' => self.emit(CursorPos({ row: 1, col: 1, }))
      b'c' => self.emit(DeviceAttributes(Primary))
      b'J' => self.emit(EraseDisplayBelow(false))
      b'K' => self.emit(EraseLineRight(false))
      _ =>
        self.csi_dispatch({
          intermediates: [],
          params: [],
          params_sep: SepList::empty(),
          final_byte: first,
        })
    }
    return 1
  }

  // Fast lane 2: 1- or 2-param numeric CSI without intermediates or colons
  // (covers SGR like `1m`/`0m`/`1;32m`, CUP `12;1H`, ED `2J`, XTWINOPS `18t`).
  if first >= b'0' && first <= b'9' {
    let mut i = start + 1
    let mut p0 = first.to_int() - b'0'.to_int()
    while i < len {
      let b = input[i]
      if b < b'0' || b > b'9' {
        break
      }
      p0 = p0 * 10 + (b.to_int() - b'0'.to_int())
      if p0 > 65535 {
        p0 = 65535
      }
      i += 1
    }
    if i < len {
      let sep = input[i]
      if sep >= 0x40 && sep <= 0x7E {
        let v0 = p0.to_uint16()
        match sep {
          b'm' =>
            if simple_sgr_attribute(v0) is Some(attr) {
              self.parser.state = Ground
              H::set_attribute(self.handler, attr)
              return i + 1 - start
            }
          b'J' => {
            self.parser.state = Ground
            match v0 {
              0 => self.emit(EraseDisplayBelow(false))
              1 => self.emit(EraseDisplayAbove(false))
              2 => self.emit(EraseDisplayComplete(false))
              3 => self.emit(EraseDisplayScrollback(false))
              22 => self.emit(EraseDisplayScrollComplete(false))
              _ => ()
            }
            return i + 1 - start
          }
          b'K' => {
            self.parser.state = Ground
            match v0 {
              0 => self.emit(EraseLineRight(false))
              1 => self.emit(EraseLineLeft(false))
              2 => self.emit(EraseLineComplete(false))
              4 => self.emit(EraseLineRightUnlessPendingWrap(false))
              _ => ()
            }
            return i + 1 - start
          }
          b't' => {
            self.parser.state = Ground
            match v0 {
              14 => self.emit(SizeReport(Csi14t))
              16 => self.emit(SizeReport(Csi16t))
              18 => self.emit(SizeReport(Csi18t))
              21 => self.emit(SizeReport(Csi21t))
              _ => ()
            }
            return i + 1 - start
          }
          b'A' | b'k' => {
            self.parser.state = Ground
            self.emit(CursorUp(CursorMovement(v0)))
            return i + 1 - start
          }
          b'B' => {
            self.parser.state = Ground
            self.emit(CursorDown(CursorMovement(v0)))
            return i + 1 - start
          }
          b'C' => {
            self.parser.state = Ground
            self.emit(CursorRight(CursorMovement(v0)))
            return i + 1 - start
          }
          b'D' | b'j' => {
            self.parser.state = Ground
            self.emit(CursorLeft(CursorMovement(v0)))
            return i + 1 - start
          }
          b'G' | b'`' => {
            self.parser.state = Ground
            self.emit(CursorCol(CursorMovement(v0)))
            return i + 1 - start
          }
          b'd' => {
            self.parser.state = Ground
            self.emit(CursorRow(CursorMovement(v0)))
            return i + 1 - start
          }
          _ => ()
        }
      } else if sep == b';' && i + 1 < len {
        let d1 = input[i + 1]
        if d1 >= b'0' && d1 <= b'9' {
          let mut j = i + 2
          let mut p1 = d1.to_int() - b'0'.to_int()
          while j < len {
            let b = input[j]
            if b < b'0' || b > b'9' {
              break
            }
            p1 = p1 * 10 + (b.to_int() - b'0'.to_int())
            if p1 > 65535 {
              p1 = 65535
            }
            j += 1
          }
          if j < len {
            let fin = input[j]
            if fin == b'H' || fin == b'f' {
              self.parser.state = Ground
              self.emit(
                CursorPos({ row: p0.to_uint16(), col: p1.to_uint16(), }),
              )
              return j + 1 - start
            }
            if fin == b'm' {
              if simple_sgr_attribute(p0.to_uint16()) is Some(a0) &&
                simple_sgr_attribute(p1.to_uint16()) is Some(a1) {
                self.parser.state = Ground
                H::set_attribute(self.handler, a0)
                H::set_attribute(self.handler, a1)
                return j + 1 - start
              }
            }
          }
        }
      }
    }
  } else if first == b'>' {
    // Fast lane 3a: `ESC [ > q` (XTVERSION).
    if start + 1 < len && input[start + 1] == b'q' {
      self.parser.state = Ground
      self.emit(Xtversion)
      return 2
    }
  } else if first == b'?' {
    // Fast lane 3b: `ESC [ ? <n> $ p` (DECRQM) and `ESC [ ? <n> h/l` (DECSET/DECRST).
    if start + 1 < len {
      let d0 = input[start + 1]
      if d0 >= b'0' && d0 <= b'9' {
        let mut i = start + 2
        let mut p0 = d0.to_int() - b'0'.to_int()
        while i < len {
          let b = input[i]
          if b < b'0' || b > b'9' {
            break
          }
          p0 = p0 * 10 + (b.to_int() - b'0'.to_int())
          if p0 > 65535 {
            p0 = 65535
          }
          i += 1
        }
        if i < len {
          let next_b = input[i]
          if next_b == b'$' && i + 1 < len && input[i + 1] == b'p' {
            self.parser.state = Ground
            let tag = ModeTag::new(p0.to_uint16())
            match Mode::from_int(tag.value()) {
              Some(mode) => self.emit(RequestMode(mode))
              None => self.emit(RequestModeUnknown(tag))
            }
            return i + 2 - start
          }
          if next_b == b'h' || next_b == b'l' {
            self.parser.state = Ground
            if Mode::from_int(p0.to_uint16()) is Some(mode) {
              if next_b == b'h' {
                self.emit(SetMode(mode))
              } else {
                self.emit(ResetMode(mode))
              }
            }
            return i + 1 - start
          }
        }
      }
    }
  }

  // General CSI scanner: populate `self.parser` directly for all other CSI
  // sequences without per-byte `transition_for` or `ActionList` boxing.
  self.parser.clear()
  let mut state : @parse_table.ParserState = CsiEntry
  let mut offset = start
  while offset < len {
    let c = input[offset]
    match state {
      CsiEntry =>
        if c >= b'0' && c <= b'9' {
          self.parser.param_acc = (c.to_int() - b'0'.to_int()).to_uint16()
          self.parser.param_acc_idx = 1
          state = CsiParam
          offset += 1
        } else if c == b';' {
          self.parser.params.push(0)
          state = CsiParam
          offset += 1
        } else if c >= 0x3C && c <= 0x3F {
          self.parser.collect(c)
          state = CsiParam
          offset += 1
        } else if c >= 0x20 && c <= 0x2F {
          self.parser.collect(c)
          state = CsiIntermediate
          offset += 1
        } else if c >= 0x40 && c <= 0x7E {
          self.parser.state = Ground
          self.csi_dispatch({
            intermediates: self.parser.intermediates,
            params: self.parser.params,
            params_sep: self.parser.params_sep,
            final_byte: c,
          })
          return offset + 1 - start
        } else {
          break
        }
      CsiParam =>
        if c >= b'0' && c <= b'9' {
          if self.parser.params.length() < MaxParams {
            self.parser.param_acc = saturating_param_append(
              self.parser.param_acc,
              c,
            )
            self.parser.param_acc_idx = self.parser.param_acc_idx | 1
          }
          offset += 1
        } else if c == b';' || c == b':' {
          if self.parser.params.length() < MaxParams {
            if c == b':' {
              self.parser.params_sep = self.parser.params_sep.set(
                self.parser.params.length(),
              )
            }
            self.parser.params.push(self.parser.param_acc)
            self.parser.param_acc = 0
            self.parser.param_acc_idx = 0
          }
          offset += 1
        } else if c >= 0x20 && c <= 0x2F {
          self.parser.collect(c)
          state = CsiIntermediate
          offset += 1
        } else if c >= 0x40 && c <= 0x7E {
          self.parser.state = Ground
          if self.parser.params.length() < MaxParams {
            if self.parser.param_acc_idx > 0 {
              self.parser.params.push(self.parser.param_acc)
            }
            if c == b'm' || self.parser.params_sep.count() == 0 {
              self.csi_dispatch({
                intermediates: self.parser.intermediates,
                params: self.parser.params,
                params_sep: self.parser.params_sep,
                final_byte: c,
              })
            }
          }
          return offset + 1 - start
        } else {
          break
        }
      CsiIntermediate =>
        if c >= 0x20 && c <= 0x2F {
          self.parser.collect(c)
          offset += 1
        } else if c >= 0x40 && c <= 0x7E {
          self.parser.state = Ground
          if self.parser.params.length() < MaxParams {
            if self.parser.param_acc_idx > 0 {
              self.parser.params.push(self.parser.param_acc)
            }
            if c == b'm' || self.parser.params_sep.count() == 0 {
              self.csi_dispatch({
                intermediates: self.parser.intermediates,
                params: self.parser.params,
                params_sep: self.parser.params_sep,
                final_byte: c,
              })
            }
          }
          return offset + 1 - start
        } else {
          break
        }
      _ => break
    }
  }
  self.parser.state = state
  if offset < len {
    offset - start + self.consume_until_ground(input, offset)
  } else {
    offset - start
  }
}

///|
fn[H : StreamHandler] Stream::consume_until_ground(
  self : Stream[H],
  input : BytesView,
  start : Int32,
) -> Int32 {
  // Iterate the tail view rather than indexing `input[offset]`: the view
  // iterator carries its own bound, so the byte load is emitted without a
  // per-byte bounds check. Break out on `OscString` or `SosPmApcString` and
  // hand off after the loop so `input` is never captured inside the hot
  // non-string escape loop.
  let mut consumed = 0
  for b in input[start:] {
    match self.parser.state {
      Ground | OscString | SosPmApcString => break
      _ => ()
    }
    self.next_non_utf8(b)
    consumed += 1
  }
  match self.parser.state {
    OscString =>
      consumed + self.consume_osc_until_ground(input, start + consumed)
    SosPmApcString =>
      consumed + self.consume_apc_until_ground(input, start + consumed)
    _ => consumed
  }
}

///|
/// Bulk-consume OSC string bytes until returning to `Ground` (mirroring
/// upstream `consumeOscString` and its BEL/ESC terminator fast paths). Every
/// byte >= 0x20 is an `OscPut` byte in `OscString`; only C0 controls (< 0x20)
/// terminate, abort, or are ignored.
fn[H : StreamHandler] Stream::consume_osc_until_ground(
  self : Stream[H],
  input : BytesView,
  start : Int32,
) -> Int32 {
  let mut offset = start
  let len = input.length()
  while offset < len {
    if self.parser.state is OscString {
      let run_start = offset
      for b in input[offset:] {
        if b < 0x20 {
          break
        }
        offset += 1
      }
      if offset > run_start {
        self.parser.osc_parser.next_slice(input[run_start:offset])
      }
      if offset >= len {
        break
      }
      let term = input[offset]
      if term == 0x07 {
        if self.parser.osc_parser.end(Some(0x07)) is Some(command) {
          self.osc_dispatch(command)
        }
        self.parser.state = Ground
        return offset + 1 - start
      }
      if term == 0x1B {
        if self.parser.osc_parser.end(Some(0x1B)) is Some(command) {
          self.osc_dispatch(command)
        }
        self.parser.clear()
        self.parser.state = Escape
        offset += 1
        // Fast-path ST (`ESC \`): `esc_dispatch` for `\` with empty
        // intermediates is a no-op and returns straight to `Ground`.
        if offset < len && input[offset] == b'\\' {
          self.parser.state = Ground
          return offset + 1 - start
        }
        continue
      }
      // CAN (0x18) / SUB (0x1A) abort OscString and execute; all other C0
      // bytes (< 0x20) are ignored in OscString.
      if term == 0x18 || term == 0x1A {
        self.next_non_utf8(term)
        offset += 1
        if self.parser.state is Ground {
          return offset - start
        }
      } else {
        offset += 1
      }
      continue
    }
    if self.parser.state is Ground {
      return offset - start
    }
    if self.parser.state is SosPmApcString {
      return offset - start + self.consume_apc_until_ground(input, offset)
    }
    self.next_non_utf8(input[offset])
    offset += 1
  }
  offset - start
}

///|
#inline(never)
fn[H : StreamHandler] Stream::consume_apc_until_ground(
  self : Stream[H],
  input : BytesView,
  start : Int32,
) -> Int32 {
  let mut offset = start
  let len = input.length()
  while offset < len {
    if self.parser.state is SosPmApcString {
      let run_start = offset
      for b in input[offset:] {
        if b < 0x20 || b > 0x7F {
          break
        }
        offset += 1
      }
      if offset > run_start {
        H::apc_put_slice(self.handler, input[run_start:offset])
        continue
      }
    }
    let mut reentered_apc = false
    for b in input[offset:] {
      if self.parser.state is Ground {
        return offset - start
      }
      if self.stepping {
        self.next_non_utf8_step(b)
      } else {
        self.next_non_utf8(b)
      }
      offset += 1
      if self.paused_in_step {
        if self.pending_transition is None &&
          self.pending_entry is None &&
          self.parser.state is Escape &&
          offset < len &&
          input[offset] == b'\\' {
          self.parser.state = Ground
          offset += 1
        }
        return offset - start
      }
      if self.parser.state is SosPmApcString {
        reentered_apc = true
        break
      }
    }
    if !reentered_apc {
      break
    }
  }
  offset - start
}

///|
pub fn[H : StreamHandler] Stream::next(self : Stream[H], byte : Byte) -> Unit {
  if self.pending_transition is Some(_) || self.pending_entry is Some(_) {
    self.drain_pending_actions()
  }
  if self.parser.is_ground() {
    self.next_utf8(byte)
  } else {
    self.next_non_utf8(byte)
  }
}

///|
fn[H : StreamHandler] Stream::next_utf8(self : Stream[H], byte : Byte) -> Unit {
  // No special case for 8-bit C1 controls (0x80-0x9F): in a UTF-8 stream those
  // bytes are continuation bytes, so a standalone one is ill-formed UTF-8. We
  // match upstream's `nextUtf8` (src/terminal/stream.zig) and feed every
  // ground-state byte to the decoder, which yields U+FFFD for the lone C1 and
  // `handle_codepoint` prints it. C1 controls only execute via the parser
  // (non-ground) path; the 7-bit `ESC <final>` form is how a UTF-8 stream
  // invokes them.
  let decoded = self.utf8decoder.next(byte)
  if decoded.value is Some(codepoint) {
    self.handle_codepoint(codepoint)
  }
  if !decoded.consumed {
    let retry = self.utf8decoder.next(byte)
    if retry.consumed && retry.value is Some(codepoint) {
      self.handle_codepoint(codepoint)
    }
  }
}

///|
fn[H : StreamHandler] Stream::handle_codepoint(
  self : Stream[H],
  codepoint : UInt32,
) -> Unit {
  if codepoint <= 0x0FU {
    self.execute(codepoint.to_byte())
    return
  }

  if codepoint == 0x1BU {
    self.parser.enter_escape()
    return
  }

  self.print(codepoint)
}

///|
fn[H : StreamHandler] Stream::next_non_utf8(
  self : Stream[H],
  byte : Byte,
) -> Unit {
  let actions = self.parser.next_stream(byte)
  // Skip the dispatch call entirely for the (common) None slots: a single
  // `next` step usually emits one action or none, so guarding here avoids 2-3
  // empty `dispatch_action` calls per byte on the hot string-accumulation path
  // (OSC/DCS body bytes produce an all-None `ActionList`).
  // End the ActionList lifetime before dispatch so its slots transfer without
  // extra retains/releases while later slots are still being read.
  let exit_action = actions.exit()
  let transition_action = actions.transition()
  let entry_action = actions.entry()
  if exit_action is Some(action) {
    self.dispatch_action(action)
  }
  if transition_action is Some(action) {
    self.dispatch_action(action)
  }
  if entry_action is Some(action) {
    self.dispatch_action(action)
  }
}

///|
fn[H : StreamHandler] Stream::dispatch_action(
  self : Stream[H],
  action : Action,
) -> Unit {
  match action {
    Print(codepoint) => self.print(codepoint)
    Execute(value) => self.execute(value)
    CsiDispatch(csi) => self.csi_dispatch(csi)
    EscDispatch(esc) => self.esc_dispatch(esc)
    OscDispatch(command) => self.osc_dispatch(command)
    DcsHook(dcs) => self.dcs_hook(dcs)
    DcsPut(value) => self.dcs_put(value)
    DcsUnhook => self.dcs_unhook()
    ApcStart => self.apc_start()
    ApcPut(value) => self.apc_put(value)
    ApcEnd => self.apc_end()
  }
}

///|
fn[H : StreamHandler] Stream::emit(
  self : Stream[H],
  action : StreamAction,
) -> Unit {
  H::vt(self.handler, action)
}

///|
fn[H : StreamHandler] Stream::print(
  self : Stream[H],
  codepoint : UInt32,
) -> Unit {
  // Fast lane: call the handler's typed `print` directly instead of
  // `emit(Print(codepoint))`, which would box the action. Both the
  // ground-state codepoint path (`handle_codepoint`) and the parser-dispatched
  // `Print` action (`dispatch_action`) funnel through here, so both stop
  // allocating a per-character `Print`.
  H::print(self.handler, codepoint)
}

///|
fn[H : StreamHandler] Stream::emit_sgr(
  self : Stream[H],
  params : ArrayView[UInt16],
  params_sep : SepList,
) -> Unit {
  self.sgr_parser.set_view(params, params_sep)
  while self.sgr_parser.next() is Some(attribute) {
    H::set_attribute(self.handler, attribute)
  }
}

///|
fn[H : StreamHandler] Stream::execute(self : Stream[H], byte : Byte) -> Unit {
  if byte > 0x7F {
    self.esc_dispatch({ intermediates: [], final_byte: byte - 0x40, })
    return
  }

  match byte {
    0x0A | 0x0B | 0x0C => self.emit(Linefeed)
    0x0D => self.emit(CarriageReturn)
    0x08 => self.emit(Backspace)
    0x09 => self.emit(HorizontalTab(1))
    0x07 => self.emit(Bell)
    0x05 => self.emit(Enquiry)
    0x0E => self.emit(InvokeCharset({ bank: Gl, charset: G1, locking: false, }))
    0x0F => self.emit(InvokeCharset({ bank: Gl, charset: G0, locking: false, }))
    _ => ()
  }
}

///|
fn[H : StreamHandler] Stream::csi_dispatch(self : Stream[H], csi : Csi) -> Unit {
  match csi.final_byte {
    b'A' | b'k' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorUp(CursorMovement(value)))
        }
      }
    b'B' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorDown(CursorMovement(value)))
        }
      }
    b'C' =>
      if csi.intermediates is [] {
        let value = default_single_param(csi.params)
        if value is Some(value) {
          self.emit(CursorRight(CursorMovement(value)))
        }
      }
    b'D' | b'j' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorLeft(CursorMovement(value)))
        }
      }
    b'E' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorDown(CursorMovement(value)))
          self.emit(CarriageReturn)
        }
      }
    b'F' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorUp(CursorMovement(value)))
          self.emit(CarriageReturn)
        }
      }
    b'G' | b'`' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorCol(CursorMovement(value)))
        }
      }
    b'H' | b'f' =>
      if csi.intermediates is [] {
        if cursor_position(csi.params) is Some(position) {
          self.emit(CursorPos(position))
        }
      }
    b'I' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(HorizontalTab(value))
        }
      }
    b'J' =>
      if erase_protected(csi.intermediates) is Some(is_protected) {
        match erase_display_mode(csi.params) {
          Some(0) => self.emit(EraseDisplayBelow(is_protected))
          Some(1) => self.emit(EraseDisplayAbove(is_protected))
          Some(2) => self.emit(EraseDisplayComplete(is_protected))
          Some(3) => self.emit(EraseDisplayScrollback(is_protected))
          Some(22) => self.emit(EraseDisplayScrollComplete(is_protected))
          None => ()
          _ => ()
        }
      }
    b'K' =>
      if erase_protected(csi.intermediates) is Some(is_protected) {
        match erase_line_mode(csi.params) {
          Some(0) => self.emit(EraseLineRight(is_protected))
          Some(1) => self.emit(EraseLineLeft(is_protected))
          Some(2) => self.emit(EraseLineComplete(is_protected))
          Some(4) => self.emit(EraseLineRightUnlessPendingWrap(is_protected))
          None => ()
          _ => ()
        }
      }
    b'L' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(InsertLines(value))
        }
      }
    b'M' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(DeleteLines(value))
        }
      }
    b'P' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(DeleteChars(value))
        }
      }
    b'S' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(ScrollUp(value))
        }
      }
    b'T' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(ScrollDown(value))
        }
      }
    b'h' =>
      if mode_ansi(csi.intermediates) is Some(ansi_mode) {
        for value in csi.params {
          if Mode::from_int(value, ansi=ansi_mode) is Some(mode) {
            self.emit(SetMode(mode))
          }
        }
      }
    b'l' =>
      if mode_ansi(csi.intermediates) is Some(ansi_mode) {
        for value in csi.params {
          if Mode::from_int(value, ansi=ansi_mode) is Some(mode) {
            self.emit(ResetMode(mode))
          }
        }
      }
    b'n' =>
      if device_status_request(csi.intermediates, csi.params) is Some(request) {
        self.emit(DeviceStatus(request))
      } else if csi.intermediates is [b'>'] {
        self.emit(ModifyKeyFormat(OtherKeysNumericExcept))
      }
    b'm' =>
      match csi.intermediates {
        [] => self.emit_sgr(csi.params, csi.params_sep)
        [b'>'] =>
          if modify_key_format_action(csi.params) is Some(format) {
            self.emit(ModifyKeyFormat(format))
          }
        _ => ()
      }
    b'p' =>
      if request_mode_tag(csi.intermediates, csi.params) is Some(tag) {
        match Mode::from_int(tag.value(), ansi=tag.ansi()) {
          Some(mode) => self.emit(RequestMode(mode))
          None => self.emit(RequestModeUnknown(tag))
        }
      }
    b'q' =>
      match csi.intermediates {
        [b' '] =>
          match csi.params {
            [] => self.emit(CursorStyle(Default))
            [value] =>
              if CursorStyle::from_int(value.to_int()) is Some(style) {
                self.emit(CursorStyle(style))
              }
            _ => ()
          }
        [b'"'] =>
          if protected_mode_action(csi.params) is Some(action) {
            self.emit(action)
          }
        [b'>'] => self.emit(Xtversion)
        _ => ()
      }
    b'r' =>
      match csi.intermediates {
        [] =>
          if top_and_bottom_margin(csi.params) is Some(margin) {
            self.emit(TopAndBottomMargin(margin))
          }
        [b'?'] =>
          for value in csi.params {
            if Mode::from_int(value, ansi=false) is Some(mode) {
              self.emit(RestoreMode(mode))
            }
          }
        _ => ()
      }
    b'W' =>
      match (csi.intermediates, csi.params) {
        ([], []) | ([], [0]) => self.emit(TabSet)
        ([], [2]) => self.emit(TabClearCurrent)
        ([], [5]) => self.emit(TabClearAll)
        ([b'?'], [5]) => self.emit(TabReset)
        _ => ()
      }
    b'X' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(EraseChars(value))
        }
      }
    b'Z' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(HorizontalTabBack(value))
        }
      }
    b'a' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorColRelative(CursorMovement(value)))
        }
      }
    b'b' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(PrintRepeat(value))
        }
      }
    b'c' =>
      if device_attributes_request(csi.intermediates) is Some(request) {
        self.emit(DeviceAttributes(request))
      }
    b'd' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorRow(CursorMovement(value)))
        }
      }
    b'e' =>
      if csi.intermediates is [] {
        if default_single_param(csi.params) is Some(value) {
          self.emit(CursorRowRelative(CursorMovement(value)))
        }
      }
    b'g' =>
      if csi.intermediates is [] {
        match tab_clear_mode(csi.params) {
          Some(0) => self.emit(TabClearCurrent)
          Some(3) => self.emit(TabClearAll)
          None => ()
          _ => ()
        }
      }
    b's' =>
      match (csi.intermediates, csi.params) {
        ([], []) => self.emit(LeftAndRightMarginAmbiguous)
        ([], [left]) =>
          self.emit(LeftAndRightMargin({ top_left: left, bottom_right: 0, }))
        ([], [left, right]) =>
          self.emit(
            LeftAndRightMargin({ top_left: left, bottom_right: right, }),
          )
        ([b'?'], _) =>
          for value in csi.params {
            if Mode::from_int(value, ansi=false) is Some(mode) {
              self.emit(SaveMode(mode))
            }
          }
        ([b'>'], []) | ([b'>'], [0]) => self.emit(MouseShiftCapture(false))
        ([b'>'], [1]) => self.emit(MouseShiftCapture(true))
        _ => ()
      }
    b't' =>
      if csi.intermediates is [] {
        match xtwinops_action(csi.params) {
          Some(SizeReport(style)) => self.emit(SizeReport(style))
          Some(TitlePush(index)) => self.emit(TitlePush(index))
          Some(TitlePop(index)) => self.emit(TitlePop(index))
          _ => ()
        }
      }
    b'u' =>
      match csi.intermediates {
        [] => self.emit(RestoreCursor)
        [b'?'] => self.emit(KittyKeyboardQuery)
        [b'>'] =>
          if kitty_keyboard_push_flags(csi.params) is Some(flags) {
            self.emit(KittyKeyboardPush(flags))
          }
        [b'<'] =>
          self.emit(KittyKeyboardPop(kitty_keyboard_pop_count(csi.params)))
        [b'='] =>
          if kitty_keyboard_set_action(csi.params) is Some(action) {
            self.emit(action)
          }
        _ => ()
      }
    b'@' =>
      if csi.intermediates is [] {
        match insert_blanks_count(csi.params) {
          Some(value) => self.emit(InsertBlanks(value))
          None => ()
        }
      }
    b'}' =>
      if csi.intermediates is [b'$'] {
        if active_status_display(csi.params) is Some(display) {
          self.emit(ActiveStatusDisplay(display))
        }
      }
    _ => ()
  }
}

///|
fn[H : StreamHandler] Stream::esc_dispatch(self : Stream[H], esc : Esc) -> Unit {
  match esc.final_byte {
    b'B' => self.configure_charset(esc.intermediates, Ascii)
    b'A' => self.configure_charset(esc.intermediates, British)
    b'0' => self.configure_charset(esc.intermediates, DecSpecial)
    b'7' => if esc.intermediates is [] { self.emit(SaveCursor) }
    b'8' =>
      match esc.intermediates {
        [] => self.emit(RestoreCursor)
        [b'#'] => self.emit(Decaln)
        _ => ()
      }
    b'D' => if esc.intermediates is [] { self.emit(Index) }
    b'E' => if esc.intermediates is [] { self.emit(NextLine) }
    b'H' => if esc.intermediates is [] { self.emit(TabSet) }
    b'M' => if esc.intermediates is [] { self.emit(ReverseIndex) }
    b'N' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gl, G2, true)
      }
    b'O' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gl, G3, true)
      }
    b'n' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gl, G2, false)
      }
    b'o' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gl, G3, false)
      }
    b'~' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gr, G1, false)
      }
    b'}' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gr, G2, false)
      }
    b'|' =>
      if esc.intermediates is [] {
        self.emit_invoke_charset(Gr, G3, false)
      }
    b'=' => if esc.intermediates is [] { self.emit(SetMode(KeypadKeys)) }
    b'>' => if esc.intermediates is [] { self.emit(ResetMode(KeypadKeys)) }
    b'V' => if esc.intermediates is [] { self.emit(ProtectedModeIso) }
    b'W' => if esc.intermediates is [] { self.emit(ProtectedModeOff) }
    b'Z' => if esc.intermediates is [] { self.emit(DeviceAttributes(Primary)) }
    b'c' => if esc.intermediates is [] { self.emit(FullReset) }
    b'\\' => ()
    _ => ()
  }
}

///|
fn[H : StreamHandler] Stream::osc_dispatch(
  self : Stream[H],
  command : Command,
) -> Unit {
  match command {
    ChangeWindowTitle(title) => self.emit(WindowTitle(title))
    ClipboardContents(contents) => self.emit(ClipboardContents(contents))
    KittyClipboardProtocol(_) => ()
    KittyColorProtocol(command) => self.emit(KittyColorReport(command))
    KittyTextSizing(_) => ()
    ShowDesktopNotification(notification) =>
      self.emit(ShowDesktopNotification(notification))
    HyperlinkStart(link) => self.emit(StartHyperlink(link))
    HyperlinkEnd => self.emit(EndHyperlink)
    ConEmuSleep(_) => ()
    ConEmuShowMessageBox(_) => ()
    ConEmuChangeTabTitle(_) => ()
    ConEmuProgressReport(report) => self.emit(ProgressReport(report))
    ConEmuWaitInput => ()
    ConEmuGuiMacro(_) => ()
    ConEmuRunProcess(_) => ()
    ConEmuOutputEnvironmentVariable(_) => ()
    ConEmuXtermEmulation(_) => ()
    ConEmuComment(_) => ()
    ContextSignal(_) => ()
    SemanticPrompt(prompt) => self.emit(SemanticPrompt(prompt))
    ChangeWindowIcon(_) | Invalid => ()
    ReportPwd(url) => self.emit(ReportPwd(url))
    MouseShape(value) =>
      match MouseShape::from_string(value) {
        Some(shape) => self.emit(MouseShape(shape))
        None => ()
      }
    ColorOperation(color_command) => self.emit(ColorOperation(color_command))
  }
}

///|
fn[H : StreamHandler] Stream::dcs_hook(self : Stream[H], dcs : Dcs) -> Unit {
  self.emit(DcsHook(DcsHookPayload::from_dcs(dcs)))
}

///|
fn[H : StreamHandler] Stream::dcs_put(self : Stream[H], value : Byte) -> Unit {
  self.emit(DcsPut(value))
}

///|
fn[H : StreamHandler] Stream::dcs_unhook(self : Stream[H]) -> Unit {
  self.emit(DcsUnhook)
}

///|
fn[H : StreamHandler] Stream::apc_start(self : Stream[H]) -> Unit {
  self.emit(ApcStart)
}

///|
fn[H : StreamHandler] Stream::apc_put(self : Stream[H], value : Byte) -> Unit {
  H::apc_put(self.handler, value)
}

///|
fn[H : StreamHandler] Stream::apc_end(self : Stream[H]) -> Unit {
  self.emit(ApcEnd)
}

///|
fn[H : StreamHandler] Stream::emit_invoke_charset(
  self : Stream[H],
  bank : ActiveSlot,
  charset : Slots,
  locking : Bool,
) -> Unit {
  self.emit(InvokeCharset({ bank, charset, locking, }))
}

///|
fn[H : StreamHandler] Stream::configure_charset(
  self : Stream[H],
  intermediates : ArrayView[Byte],
  charset : Charset,
) -> Unit {
  match intermediates {
    [b'('] => self.emit(ConfigureCharset({ slot: G0, charset, }))
    [b')'] => self.emit(ConfigureCharset({ slot: G1, charset, }))
    [b'*'] => self.emit(ConfigureCharset({ slot: G2, charset, }))
    [b'+'] => self.emit(ConfigureCharset({ slot: G3, charset, }))
    _ => ()
  }
}

///|
fn default_single_param(params : ArrayView[UInt16]) -> UInt16? {
  match params {
    [] => Some(1)
    [value] => Some(value)
    _ => None
  }
}

///|
fn cursor_position(params : ArrayView[UInt16]) -> CursorPosition? {
  match params {
    [] => Some({ row: 1, col: 1, })
    [row] => Some({ row, col: 1, })
    [row, col] => Some({ row, col, })
    _ => None
  }
}

///|
fn top_and_bottom_margin(params : ArrayView[UInt16]) -> Margin? {
  match params {
    [] => Some({ top_left: 0, bottom_right: 0, })
    [top] => Some({ top_left: top, bottom_right: 0, })
    [top, bottom] => Some({ top_left: top, bottom_right: bottom, })
    _ => None
  }
}

///|
fn erase_protected(intermediates : ArrayView[Byte]) -> Bool? {
  match intermediates {
    [] => Some(false)
    [b'?'] => Some(true)
    _ => None
  }
}

///|
fn erase_display_mode(params : ArrayView[UInt16]) -> UInt16? {
  match params {
    [] => Some(0)
    [value] => Some(value)
    _ => None
  }
}

///|
fn device_attributes_request(
  intermediates : ArrayView[Byte],
) -> DeviceAttributeRequest? {
  match intermediates {
    [] => Some(Primary)
    [b'>'] => Some(Secondary)
    [b'='] => Some(Tertiary)
    _ => None
  }
}

///|
fn device_status_request(
  intermediates : ArrayView[Byte],
  params : ArrayView[UInt16],
) -> DeviceStatusRequest? {
  match (intermediates, params) {
    ([], [value]) => DeviceStatusRequest::from_int(value, question=false)
    ([b'?'], [value]) => DeviceStatusRequest::from_int(value, question=true)
    _ => None
  }
}

///|
fn request_mode_tag(
  intermediates : ArrayView[Byte],
  params : ArrayView[UInt16],
) -> ModeTag? {
  match (intermediates, params) {
    ([b'$'], [value]) => Some(ModeTag::new(value, ansi=true))
    ([b'?', b'$'], [value]) => Some(ModeTag::new(value, ansi=false))
    _ => None
  }
}

///|
fn modify_key_format_action(params : ArrayView[UInt16]) -> ModifyKeyFormat? {
  match params {
    [] | [0] => Some(Legacy)
    [1] => Some(CursorKeys)
    [2] => Some(FunctionKeys)
    [4] => Some(OtherKeysNone)
    [4, 2] => Some(OtherKeysNumeric)
    [0, _] => Some(Legacy)
    [1, _] => Some(CursorKeys)
    [2, _] => Some(FunctionKeys)
    _ => None
  }
}

///|
fn kitty_keyboard_flags(value : UInt16) -> KittyKeyboardFlags? {
  if value <= 31 {
    Some(KittyKeyboardFlags(value.to_byte()))
  } else {
    None
  }
}

///|
fn kitty_keyboard_push_flags(params : ArrayView[UInt16]) -> KittyKeyboardFlags? {
  match params {
    [value] => kitty_keyboard_flags(value)
    [] => Some(KittyKeyboardFlags(0))
    _ => Some(KittyKeyboardFlags(0))
  }
}

///|
fn kitty_keyboard_pop_count(params : ArrayView[UInt16]) -> UInt16 {
  match params {
    [value] => value
    _ => 1
  }
}

///|
fn kitty_keyboard_set_action(params : ArrayView[UInt16]) -> StreamAction? {
  let flags = if params.length() >= 1 {
    kitty_keyboard_flags(params[0])
  } else {
    Some(KittyKeyboardFlags(0))
  }
  let number : UInt16 = if params.length() >= 2 { params[1] } else { 1 }
  match (flags, number) {
    (Some(flags), 1) => Some(KittyKeyboardSet(flags))
    (Some(flags), 2) => Some(KittyKeyboardSetOr(flags))
    (Some(flags), 3) => Some(KittyKeyboardSetNot(flags))
    _ => None
  }
}

///|
fn protected_mode_action(params : ArrayView[UInt16]) -> StreamAction? {
  match params {
    [] => Some(ProtectedModeOff)
    [0] | [2] => Some(ProtectedModeOff)
    [1] => Some(ProtectedModeDec)
    _ => None
  }
}

///|
fn erase_line_mode(params : ArrayView[UInt16]) -> UInt16? {
  match params {
    [] => Some(0)
    [value] => Some(value)
    _ => None
  }
}

///|
fn tab_clear_mode(params : ArrayView[UInt16]) -> UInt16? {
  match params {
    [value] => Some(value)
    _ => None
  }
}

///|
fn insert_blanks_count(params : ArrayView[UInt16]) -> UInt16? {
  match params {
    [] => Some(1)
    [value] => if value == 0 { Some(1) } else { Some(value) }
    _ => None
  }
}

///|
fn active_status_display(params : ArrayView[UInt16]) -> StatusDisplay? {
  match params {
    [value] => StatusDisplay::from_int(value.to_int())
    _ => None
  }
}

///|
fn xtwinops_action(params : ArrayView[UInt16]) -> StreamAction? {
  match params {
    [14] => Some(SizeReport(Csi14t))
    [16] => Some(SizeReport(Csi16t))
    [18] => Some(SizeReport(Csi18t))
    [21] => Some(SizeReport(Csi21t))
    [22, scope] => title_push_action(scope, 0)
    [22, scope, index] => title_push_action(scope, index)
    [23, scope] => title_pop_action(scope, 0)
    [23, scope, index] => title_pop_action(scope, index)
    _ => None
  }
}

///|
fn title_push_action(scope : UInt16, index : UInt16) -> StreamAction? {
  if scope == 0 || scope == 2 {
    Some(TitlePush(index))
  } else {
    None
  }
}

///|
fn title_pop_action(scope : UInt16, index : UInt16) -> StreamAction? {
  if scope == 0 || scope == 2 {
    Some(TitlePop(index))
  } else {
    None
  }
}

///|
fn mode_ansi(intermediates : ArrayView[Byte]) -> Bool? {
  match intermediates {
    [] => Some(true)
    [b'?'] => Some(false)
    _ => None
  }
}
