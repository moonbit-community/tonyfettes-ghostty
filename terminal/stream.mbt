///|
priv struct TerminalStreamHandler {
  terminal : Terminal
  apc_handler : @kitty.ApcHandler
}

///|
impl @vt.StreamHandler for TerminalStreamHandler with fn vt(self, action) {
  match action {
    StreamLinefeed => self.terminal.linefeed()
    StreamCarriageReturn => self.terminal.carriage_return()
    StreamApcStart => self.apc_handler.start()
    StreamApcPut(value) => self.apc_handler.feed(value)
    StreamApcEnd => self.terminal.handle_apc_command(self.apc_handler.end())
    _ => ignore(self.terminal.apply(action))
  }
}

///|
// Print fast lane: `apply(StreamPrint(cp))` just calls `terminal.print(cp)` and
// returns `true` (which `vt` ignores), so go straight to it and skip building
// then matching a `StreamPrint` box on the per-character hot path.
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
pub fn Terminal::vt_stream(self : Terminal) -> Stream {
  {
    stream: @vt.Stream::new({
      terminal: self,
      apc_handler: @kitty.ApcHandler::new(),
    }),
  }
}

///|
pub fn Stream::next(self : Stream, byte : Byte) -> Unit {
  self.stream.next(byte)
}

///|
pub fn Stream::next_slice(self : Stream, input : Bytes) -> Unit {
  self.stream.next_slice(input)
}
