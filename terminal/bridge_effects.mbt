///|
/// Decoded RGBA image returned by a host-supplied PNG decoder callback.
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
/// The host-callback boundary: the set of side effects the terminal engine
/// fires back into its embedder (write to the pty, ring the bell, query the
/// host color scheme, decode PNG images, …). Each effect is an independently
/// swappable closure so a host can install or clear handlers one at a time at
/// runtime.
///
/// The struct is opaque; the fields are reached only through the invoker
/// methods below (`write_pty`, `color_scheme`, …) and replaced through the
/// `set_*` / `clear_*` pairs.
priv struct StreamTerminalBridgeEffects {
  mut write_pty_fn : (Bytes) -> Unit
  mut bell_fn : () -> Unit
  mut color_scheme_fn : () -> @vt.ColorScheme?
  mut device_attributes_fn : () -> @vt.DeviceAttributes?
  mut enquiry_fn : () -> Bytes
  mut size_fn : () -> @vt.Size?
  mut title_changed_fn : () -> Unit
  mut xtversion_fn : () -> String
  mut decode_png_fn : ((Bytes) -> DecodedImage?)?
}

///|
fn StreamTerminalBridgeEffects::new(
  write_pty~ : (Bytes) -> Unit = fn(_data) { () },
  bell~ : () -> Unit = fn() { () },
  color_scheme~ : () -> @vt.ColorScheme? = fn() { None },
  device_attributes~ : () -> @vt.DeviceAttributes? = fn() { None },
  enquiry~ : () -> Bytes = fn() { b"" },
  size~ : () -> @vt.Size? = fn() { None },
  title_changed~ : () -> Unit = fn() { () },
  xtversion~ : () -> String = fn() { "" },
  decode_png? : (Bytes) -> DecodedImage?,
) -> StreamTerminalBridgeEffects {
  {
    write_pty_fn: write_pty,
    bell_fn: bell,
    color_scheme_fn: color_scheme,
    device_attributes_fn: device_attributes,
    enquiry_fn: enquiry,
    size_fn: size,
    title_changed_fn: title_changed,
    xtversion_fn: xtversion,
    decode_png_fn: decode_png,
  }
}

// -- invokers ---------------------------------------------------------------

///|
fn StreamTerminalBridgeEffects::write_pty(
  self : StreamTerminalBridgeEffects,
  data : Bytes,
) -> Unit {
  (self.write_pty_fn)(data)
}

///|
fn StreamTerminalBridgeEffects::bell(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  (self.bell_fn)()
}

///|
fn StreamTerminalBridgeEffects::color_scheme(
  self : StreamTerminalBridgeEffects,
) -> @vt.ColorScheme? {
  (self.color_scheme_fn)()
}

///|
fn StreamTerminalBridgeEffects::device_attributes(
  self : StreamTerminalBridgeEffects,
) -> @vt.DeviceAttributes? {
  (self.device_attributes_fn)()
}

///|
fn StreamTerminalBridgeEffects::enquiry(
  self : StreamTerminalBridgeEffects,
) -> Bytes {
  (self.enquiry_fn)()
}

///|
fn StreamTerminalBridgeEffects::size(
  self : StreamTerminalBridgeEffects,
) -> @vt.Size? {
  (self.size_fn)()
}

///|
fn StreamTerminalBridgeEffects::title_changed(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  (self.title_changed_fn)()
}

///|
fn StreamTerminalBridgeEffects::xtversion(
  self : StreamTerminalBridgeEffects,
) -> String {
  (self.xtversion_fn)()
}

///|
fn StreamTerminalBridgeEffects::decode_png(
  self : StreamTerminalBridgeEffects,
) -> ((Bytes) -> DecodedImage?)? {
  self.decode_png_fn
}

// -- per-effect install / clear --------------------------------------------

///|
fn StreamTerminalBridgeEffects::set_write_pty(
  self : StreamTerminalBridgeEffects,
  callback : (Bytes) -> Unit,
) -> Unit {
  self.write_pty_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_write_pty(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.write_pty_fn = fn(_data) { () }
}

///|
fn StreamTerminalBridgeEffects::set_bell(
  self : StreamTerminalBridgeEffects,
  callback : () -> Unit,
) -> Unit {
  self.bell_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_bell(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.bell_fn = fn() { () }
}

///|
fn StreamTerminalBridgeEffects::set_color_scheme(
  self : StreamTerminalBridgeEffects,
  callback : () -> @vt.ColorScheme?,
) -> Unit {
  self.color_scheme_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_color_scheme(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.color_scheme_fn = fn() { None }
}

///|
fn StreamTerminalBridgeEffects::set_device_attributes(
  self : StreamTerminalBridgeEffects,
  callback : () -> @vt.DeviceAttributes?,
) -> Unit {
  self.device_attributes_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_device_attributes(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.device_attributes_fn = fn() { None }
}

///|
fn StreamTerminalBridgeEffects::set_enquiry(
  self : StreamTerminalBridgeEffects,
  callback : () -> Bytes,
) -> Unit {
  self.enquiry_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_enquiry(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.enquiry_fn = fn() { b"" }
}

///|
fn StreamTerminalBridgeEffects::set_size(
  self : StreamTerminalBridgeEffects,
  callback : () -> @vt.Size?,
) -> Unit {
  self.size_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_size(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.size_fn = fn() { None }
}

///|
fn StreamTerminalBridgeEffects::set_title_changed(
  self : StreamTerminalBridgeEffects,
  callback : () -> Unit,
) -> Unit {
  self.title_changed_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_title_changed(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.title_changed_fn = fn() { () }
}

///|
fn StreamTerminalBridgeEffects::set_xtversion(
  self : StreamTerminalBridgeEffects,
  callback : () -> String,
) -> Unit {
  self.xtversion_fn = callback
}

///|
fn StreamTerminalBridgeEffects::clear_xtversion(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.xtversion_fn = fn() { "" }
}

///|
fn StreamTerminalBridgeEffects::set_decode_png(
  self : StreamTerminalBridgeEffects,
  callback : (Bytes) -> DecodedImage?,
) -> Unit {
  self.decode_png_fn = Some(callback)
}

///|
fn StreamTerminalBridgeEffects::clear_decode_png(
  self : StreamTerminalBridgeEffects,
) -> Unit {
  self.decode_png_fn = None
}
