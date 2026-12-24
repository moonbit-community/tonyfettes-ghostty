///|
/// Mirrors upstream `apc.State` while reusing the capture `Buffer` and dense
/// `KittyGraphicsKv` table across commands on the same `ApcHandler`.
#valtype
priv enum ApcState {
  Inactive
  Ignore
  Identify
  Kitty
}

///|
pub(all) enum ApcCommand {
  Kitty(Command)
}

///|
const ApcRetainedBufferLimit : Int32 = 65536

///|
struct ApcHandler {
  mut state : ApcState
  mut bytes : Buffer
  kv : KittyGraphicsKv
}

///|
pub fn ApcHandler::new() -> ApcHandler {
  { state: Inactive, bytes: Buffer(capacity=64), kv: KittyGraphicsKv::new(), }
}

///|
fn ApcHandler::reset_buffer(self : ApcHandler) -> Unit {
  if self.bytes.length() > ApcRetainedBufferLimit {
    self.bytes = Buffer(capacity=64)
  } else {
    self.bytes.reset()
  }
}

///|
pub fn ApcHandler::start(self : ApcHandler) -> Unit {
  self.state = Identify
  self.reset_buffer()
}

///|
pub fn ApcHandler::feed(self : ApcHandler, byte : Byte) -> Unit {
  match self.state {
    Inactive | Ignore => ()
    Identify =>
      if byte == b'G' {
        self.state = Kitty
      } else {
        self.state = Ignore
      }
    Kitty => self.bytes.write_byte(byte)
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
        self.state = Kitty
        if bytes.length() > 1 {
          self.bytes.write_bytesview(bytes[1:])
        }
      } else {
        self.state = Ignore
      }
    Kitty => self.bytes.write_bytesview(bytes)
  }
}

///|
pub fn ApcHandler::end(self : ApcHandler) -> ApcCommand? {
  let result : ApcCommand? = match self.state {
    Inactive | Ignore | Identify => None
    Kitty =>
      match parse_command_bytes(self.bytes.to_bytes(), kv=self.kv) {
        Some(command) => Some(Kitty(command))
        None => None
      }
  }
  self.reset_buffer()
  self.state = Inactive
  result
}
