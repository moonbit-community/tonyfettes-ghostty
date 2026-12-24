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
/// Static and runtime-configurable host identity settings owned by `Terminal`.
priv struct TerminalHostConfig {
  mut color_scheme : @vt.ColorScheme?
  mut device_attributes : @vt.DeviceAttributes?
  mut enquiry : Bytes
  mut xtversion_response : Bytes?
  mut kitty_mediums : @kitty.MediumSupport
}

///|
fn TerminalHostConfig::new(
  color_scheme? : @vt.ColorScheme,
  device_attributes? : @vt.DeviceAttributes,
  enquiry~ : Bytes = b"",
  xtversion~ : String = "",
  kitty_mediums~ : @kitty.MediumSupport = @kitty.MediumSupport::none(),
) -> TerminalHostConfig {
  {
    color_scheme,
    device_attributes,
    enquiry,
    xtversion_response: build_xtversion_response(xtversion),
    kitty_mediums,
  }
}
