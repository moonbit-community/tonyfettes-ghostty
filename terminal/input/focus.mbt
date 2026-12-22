///|
const FocusGainedBytes : Bytes = b"\x1B[I"

///|
const FocusLostBytes : Bytes = b"\x1B[O"

///|
#derive(Eq, Debug)
pub(all) enum FocusEvent {
  Gained
  Lost
}

///|
pub fn FocusEvent::encode(self : FocusEvent) -> Bytes {
  match self {
    Gained => FocusGainedBytes
    Lost => FocusLostBytes
  }
}
