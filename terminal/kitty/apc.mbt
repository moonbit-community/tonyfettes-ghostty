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
  bytes : Array[Byte]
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
        self.state = Kitty({ bytes: [], })
      } else {
        self.state = Ignore
      }
    Kitty(parser) => {
      parser.bytes.push(byte)
      self.state = Kitty(parser)
    }
  }
}

///|
pub fn ApcHandler::end(self : ApcHandler) -> ApcCommand? {
  let result : ApcCommand? = match self.state {
    Inactive => None
    Ignore => None
    Identify => None
    Kitty(parser) =>
      match parse_command_bytes(parser.bytes) {
        Some(command) => Some(Kitty(command))
        None => None
      }
  }
  self.state = Inactive
  result
}
