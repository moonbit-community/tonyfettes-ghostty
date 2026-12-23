///|
/// Outcome of stepping a `Stream` through an input slice in Sans-IO mode.
#derive(Eq, Debug)
pub(all) enum StreamStep {
  Done
  NeedKittyMedium(request~ : @kitty.MediumRequest, consumed~ : Int32)
}

///|
priv struct PendingTerminalKitty {
  pending : @kitty.PendingMedium
  epoch : UInt64
}

///|
priv struct TerminalStreamHandler {
  terminal : Terminal
  apc_handler : @kitty.ApcHandler
  mut allow_suspend : Bool
  mut pending : PendingTerminalKitty?
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn vt(self, action) {
  match action {
    Linefeed => self.terminal.linefeed()
    CarriageReturn => self.terminal.carriage_return()
    ApcStart => self.apc_handler.start()
    ApcPut(value) => self.apc_handler.feed(value)
    ApcEnd =>
      if self.terminal.handle_apc_command(
          self.apc_handler.end(),
          allow_suspend=self.allow_suspend,
        )
        is Some(pending) {
        self.pending = Some({ pending, epoch: self.terminal.graphics_epoch, })
      }
    _ => ignore(self.terminal.apply(action))
  }
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn should_pause(self) {
  self.allow_suspend && self.pending is Some(_)
}

///|
// Print fast lane: `apply(Print(cp))` just calls `terminal.print(cp)` and
// returns `true` (which `vt` ignores), so go straight to it and skip building
// then matching a `Print` box on the per-character hot path.
impl @vt.StreamHandler for TerminalStreamHandler with fn print(self, codepoint) {
  self.terminal.print(codepoint)
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn print_slice(
  self,
  codepoints,
) {
  self.terminal.print_slice(codepoints)
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn set_attribute(
  self,
  attribute,
) {
  self.terminal.set_attribute(attribute)
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn apc_put(self, byte) {
  self.apc_handler.feed(byte)
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn apc_put_slice(
  self,
  data,
) {
  self.apc_handler.feed_slice(data)
}

///|
/// A stateful VT byte stream that decodes incoming bytes and applies parsed
/// actions to a `Terminal`.
///
/// Store and reuse the returned `Stream` across writes so partial escape,
/// UTF-8, and APC sequences spanning chunk boundaries are preserved.
struct Stream {
  stream : @vt.Stream[TerminalStreamHandler]
}

///|
/// Create a VT byte stream bound to this terminal with fresh parser state.
///
/// Contract: a `Terminal` must only be driven by one active `Stream` at a time.
/// Do not interleave writes or pending Sans-IO medium requests across multiple
/// `Stream` instances bound to the same `Terminal`.
pub fn Terminal::vt_stream(self : Terminal) -> Stream {
  {
    stream: @vt.Stream::new({
      terminal: self,
      apc_handler: @kitty.ApcHandler::new(),
      allow_suspend: false,
      pending: None,
    }),
  }
}

///|
fn Stream::sync_pending(self : Stream) -> Unit {
  let handler = self.stream.handler()
  if handler.pending is Some(p) {
    if handler.terminal.graphics_epoch != p.epoch {
      handler.pending = None
      self.stream.clear_pending_actions()
    }
  }
}

///|
/// Feed one byte synchronously.
///
/// If an external Kitty medium request from an earlier `next_slice_step` is
/// still pending on this stream, it is rejected with `MediumError::Unsupported`
/// (and its deferred post-APC actions are drained in order) before processing
/// `byte`.
pub fn Stream::next(self : Stream, byte : Byte) -> Unit {
  self.sync_pending()
  if self.stream.handler().pending is Some(_) {
    self.fail_kitty_medium(Unsupported)
  }
  self.stream.next(byte)
}

///|
/// Feed a byte slice synchronously.
///
/// If an external Kitty medium request from an earlier `next_slice_step` is
/// still pending on this stream, it is rejected with `MediumError::Unsupported`
/// (and its deferred post-APC actions are drained in order) before processing
/// `input`.
pub fn Stream::next_slice(self : Stream, input : BytesView) -> Unit {
  self.sync_pending()
  if self.stream.handler().pending is Some(_) {
    self.fail_kitty_medium(Unsupported)
  }
  self.stream.next_slice(input)
}

///|
/// Advance the stream through `input` in Sans-IO mode.
///
/// When a Kitty graphics APC requests an external transmission medium enabled
/// via `Terminal::new(kitty_mediums=...)` or `Terminal::set_kitty_mediums(...)`,
/// parsing pauses immediately after the APC and returns
/// `NeedKittyMedium(request~, consumed~)`. The caller should fulfill `request`
/// (sync or async), call `complete_kitty_medium` or `fail_kitty_medium`, and
/// resume with `input[consumed:]`.
///
/// Contract:
/// - A `Terminal` must only be driven by one active `Stream` at a time. Do not
///   interleave multiple `Stream` instances on the same `Terminal`.
/// - At most one external Kitty medium request is in flight on the stream.
///   Calling `next_slice_step` again before completion or invalidation returns
///   `NeedKittyMedium(request~, consumed=0)`.
/// - Calling `Terminal::reset()`, clearing a screen, or switching screens
///   (e.g. `mode_set(AltScreen*, ...)`) invalidates the pending request and
///   discards any deferred post-APC VT actions. If an asynchronous read for
///   that invalidated request is still running, the caller must cancel it or
///   ignore its late completion (e.g. via a caller-managed epoch) so it cannot
///   be applied to a later request.
pub fn Stream::next_slice_step(self : Stream, input : BytesView) -> StreamStep {
  self.sync_pending()
  let handler = self.stream.handler()
  if handler.pending is Some(p) {
    return NeedKittyMedium(request=p.pending.request(), consumed=0)
  }
  handler.allow_suspend = true
  let consumed = self.stream.next_slice_step(input)
  handler.allow_suspend = false
  match handler.pending {
    Some(p) => NeedKittyMedium(request=p.pending.request(), consumed~)
    None => Done
  }
}

///|
/// Return the currently pending external Kitty medium request owned by this
/// stream, if paused.
pub fn Stream::pending_kitty_medium(self : Stream) -> @kitty.MediumRequest? {
  self.sync_pending()
  match self.stream.handler().pending {
    Some(p) => Some(p.pending.request())
    None => None
  }
}

///|
fn Stream::take_pending_kitty_medium(self : Stream) -> @kitty.PendingMedium? {
  self.sync_pending()
  let handler = self.stream.handler()
  match handler.pending {
    Some(p) => {
      handler.pending = None
      Some(p.pending)
    }
    None => None
  }
}

///|
/// Supply the bytes loaded for the currently pending external Kitty medium
/// request owned by this stream and finish applying the suspended command
/// (including any deferred post-APC VT actions).
///
/// Safe no-op when no request is pending on this stream. See
/// `Stream::next_slice_step` for the single-in-flight-request and
/// reset/cancellation contract.
pub fn Stream::complete_kitty_medium(self : Stream, data : Bytes) -> Unit {
  guard self.take_pending_kitty_medium() is Some(pending) else { return }
  self.stream.handler().terminal.complete_kitty_medium(pending, data)
  self.stream.drain_pending_actions()
}

///|
/// Report a host read failure for the currently pending external Kitty medium
/// request owned by this stream and emit the corresponding Kitty protocol error
/// response (and drain any deferred post-APC VT actions).
///
/// Safe no-op when no request is pending on this stream. See
/// `Stream::next_slice_step` for the single-in-flight-request and
/// reset/cancellation contract.
pub fn Stream::fail_kitty_medium(
  self : Stream,
  error : @kitty.MediumError,
) -> Unit {
  guard self.take_pending_kitty_medium() is Some(pending) else { return }
  self.stream.handler().terminal.fail_kitty_medium(pending, error)
  self.stream.drain_pending_actions()
}
