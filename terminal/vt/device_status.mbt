///|
#derive(Eq, Debug)
pub(all) enum ColorScheme {
  Light
  Dark
}

///|
#derive(Eq, Debug)
pub(all) enum DeviceStatusRequest {
  OperatingStatus
  CursorPosition
  ColorScheme
}

///|
#derive(Eq, Debug)
struct DeviceStatusTag {
  raw : UInt16
}

///|
const DeviceStatusValueMask : UInt16 = 0x7FFF

///|
const DeviceStatusQuestionMask : UInt16 = 0x8000

///|
pub fn DeviceStatusTag::raw(self : DeviceStatusTag) -> UInt16 {
  self.raw
}

///|
pub fn DeviceStatusTag::value(self : DeviceStatusTag) -> UInt16 {
  self.raw & DeviceStatusValueMask
}

///|
pub fn DeviceStatusTag::question(self : DeviceStatusTag) -> Bool {
  (self.raw & DeviceStatusQuestionMask) != 0
}

///|
pub fn DeviceStatusTag::new(
  value : UInt16,
  question~ : Bool = false,
) -> DeviceStatusTag {
  {
    raw: (value & DeviceStatusValueMask) |
    (if question { DeviceStatusQuestionMask } else { 0 }),
  }
}

///|
pub fn DeviceStatusTag::from_raw(raw : UInt16) -> DeviceStatusTag {
  { raw, }
}

///|
pub fn DeviceStatusRequest::tag(self : DeviceStatusRequest) -> DeviceStatusTag {
  match self {
    OperatingStatus => DeviceStatusTag::new(5)
    CursorPosition => DeviceStatusTag::new(6)
    ColorScheme => DeviceStatusTag::new(996, question=true)
  }
}

///|
pub fn DeviceStatusRequest::from_int(
  value : UInt16,
  question~ : Bool = false,
) -> DeviceStatusRequest? {
  match (value, question) {
    (5, false) => Some(OperatingStatus)
    (6, false) => Some(CursorPosition)
    (996, true) => Some(ColorScheme)
    _ => None
  }
}
