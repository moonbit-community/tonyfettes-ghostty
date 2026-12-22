///|
/// Side effects produced by processing VT input or resizing the terminal.
#derive(Eq, Debug)
pub(all) enum Effect {
  WritePty(Bytes)
  RingBell
  SetTitle(String)
}

///|
/// Errors raised when resizing a terminal with invalid dimensions.
#derive(Eq, Debug)
pub suberror ResizeError {
  InvalidDimensions(
    columns~ : @screen.CellCountInt,
    rows~ : @screen.CellCountInt,
  )
}

///|
pub impl Show for ResizeError with fn output(self, logger) {
  match self {
    InvalidDimensions(columns~, rows~) =>
      logger.write_string(
        "invalid terminal dimensions: \{columns}x\{rows} (columns and rows must be > 0)",
      )
  }
}

///|
/// Decoded RGBA image returned by a host-supplied PNG decoder.
#derive(Eq, Debug)
struct DecodedImage {
  width : UInt32
  height : UInt32
  data : Bytes
}

///|
pub fn DecodedImage::new(
  width : UInt32,
  height : UInt32,
  data : Bytes,
) -> DecodedImage {
  { width, height, data, }
}

///|
pub fn DecodedImage::width(self : DecodedImage) -> UInt32 {
  self.width
}

///|
pub fn DecodedImage::height(self : DecodedImage) -> UInt32 {
  self.height
}

///|
pub fn DecodedImage::data(self : DecodedImage) -> Bytes {
  self.data
}

///|
/// Static and runtime-configurable host identity/decoder settings owned by
/// `StreamTerminalBridgeState`.
priv struct TerminalHostConfig {
  mut color_scheme : @vt.ColorScheme?
  mut device_attributes : @vt.DeviceAttributes?
  mut enquiry : Bytes
  mut xtversion : String
  decode_png : ((Bytes) -> DecodedImage?)?
}

///|
fn TerminalHostConfig::new(
  color_scheme? : @vt.ColorScheme,
  device_attributes? : @vt.DeviceAttributes,
  enquiry~ : Bytes = b"",
  xtversion~ : String = "",
  decode_png? : (Bytes) -> DecodedImage?,
) -> TerminalHostConfig {
  { color_scheme, device_attributes, enquiry, xtversion, decode_png, }
}
