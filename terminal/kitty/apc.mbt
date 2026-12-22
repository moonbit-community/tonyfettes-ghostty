///|
/// Mirrors upstream `apc.State`, which is stored inline in `Handler` and
/// switched in place for every APC byte. `KittyGraphicsParser` remains a
/// managed reference payload; `#valtype` removes only the outer state box and
/// leaves the start/feed/end lifecycle and parser ownership unchanged.
#valtype
priv enum ApcState {
  Inactive
  Ignore
  Identify
  Kitty(KittyGraphicsParser)
}

///|
pub(all) enum ApcCommand {
  Kitty(Command)
}

///|
priv struct KittyGraphicsParser {
  bytes : Buffer
}

///|
struct ApcHandler {
  mut state : ApcState
}

///|
pub fn ApcHandler::new() -> ApcHandler {
  { state: Inactive, }
}

///|
pub fn ApcHandler::start(self : ApcHandler) -> Unit {
  self.state = Identify
}

///|
pub fn ApcHandler::feed(self : ApcHandler, byte : Byte) -> Unit {
  match self.state {
    Inactive => ()
    Ignore => ()
    Identify =>
      if byte == b'G' {
        self.state = Kitty({ bytes: Buffer(capacity=64), })
      } else {
        self.state = Ignore
      }
    Kitty(parser) => parser.bytes.write_byte(byte)
  }
}

///|
pub fn ApcHandler::feed_slice(self : ApcHandler, bytes : BytesView) -> Unit {
  if bytes.length() == 0 {
    return
  }
  match self.state {
    Inactive | Ignore => ()
    Identify =>
      if bytes[0] == b'G' {
        let capacity = if bytes.length() > 64 { bytes.length() } else { 64 }
        let buf = Buffer(capacity~)
        if bytes.length() > 1 {
          buf.write_bytesview(bytes[1:])
        }
        self.state = Kitty({ bytes: buf, })
      } else {
        self.state = Ignore
      }
    Kitty(parser) => parser.bytes.write_bytesview(bytes)
  }
}

///|
pub fn ApcHandler::end(self : ApcHandler) -> ApcCommand? {
  let result : ApcCommand? = match self.state {
    Inactive => None
    Ignore => None
    Identify => None
    Kitty(parser) =>
      match parse_command_bytes(parser.bytes.to_bytes()) {
        Some(command) => Some(Kitty(command))
        None => None
      }
  }
  self.state = Inactive
  result
}
