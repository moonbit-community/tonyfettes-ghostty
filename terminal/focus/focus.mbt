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

///|
pub extend FocusEvent with Eq::{equal}

///|
#deprecated("Use `!=` instead", skip_current_package=true)
#doc(hidden)
pub extend FocusEvent with Eq::{not_equal}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend FocusEvent with @debug.Debug::{to_repr}
