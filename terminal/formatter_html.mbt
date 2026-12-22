///|
const HtmlWrapperOpen : Bytes = b"<div style=\"font-family: monospace; white-space: pre;\">"

///|
const HtmlWrapperClose : Bytes = b"</div>"

///|
const HtmlRunOpenPrefix : Bytes = b"<div style=\"display: inline;"

///|
const HtmlHrefOpen : Bytes = b"<a href=\""

///|
const HtmlHrefClose : Bytes = b"\">"

///|
const HtmlAnchorClose : Bytes = b"</a>"

///|
const HtmlStyleClose : Bytes = b"</div>"

///|
const NewlineHtml : Bytes = b"\n"

///|
fn formatter_write_palette(
  emit : Format,
  palette : Array[@color.RGB],
  buffer : @buffer.Buffer,
) -> Unit {
  match emit {
    Plain => ()
    Vt => {
      let mut i = 0
      while i < palette.length() {
        let rgb = palette[i]
        buffer.write_bytesview(b"\x1B]4;")
        @ascii.write_uint_ascii(buffer, i.to_uint64())
        buffer.write_bytesview(b";rgb:")
        write_hex_byte(buffer, rgb.r())
        buffer.write_byte(b'/')
        write_hex_byte(buffer, rgb.g())
        buffer.write_byte(b'/')
        write_hex_byte(buffer, rgb.b())
        buffer.write_bytesview(b"\x1B\\")
        i += 1
      }
    }
    Html => {
      buffer.write_bytesview(b"<style>:root{")
      let mut i = 0
      while i < palette.length() {
        let rgb = palette[i]
        buffer.write_bytesview(b"--vt-palette-")
        @ascii.write_uint_ascii(buffer, i.to_uint64())
        buffer.write_bytesview(b": #")
        write_hex_byte(buffer, rgb.r())
        write_hex_byte(buffer, rgb.g())
        write_hex_byte(buffer, rgb.b())
        buffer.write_byte(b';')
        i += 1
      }
      buffer.write_bytesview(b"}</style>")
    }
  }
}

///|
fn FormatterOutputState::sync_html_run(
  self : FormatterOutputState,
  next_style : @screen.CellStyle,
  next_hyperlink : String?,
  buffer : @buffer.Buffer,
) -> Unit {
  if self.html_open &&
    self.html_style == next_style &&
    self.html_hyperlink == next_hyperlink {
    return
  }

  if self.html_open {
    formatter_close_html_run(buffer, self.html_style, self.html_hyperlink)
    self.html_open = false
    self.html_style = @screen.CellStyle::new()
    self.html_hyperlink = None
  }

  if next_style.is_default() && next_hyperlink == None {
    return
  }

  formatter_open_html_run(buffer, next_style, next_hyperlink)
  self.html_open = true
  self.html_style = next_style
  self.html_hyperlink = next_hyperlink
}

///|
fn formatter_open_html_run(
  buffer : @buffer.Buffer,
  style : @screen.CellStyle,
  hyperlink : String?,
) -> Unit {
  match hyperlink {
    Some(uri) => {
      buffer.write_bytesview(HtmlHrefOpen)
      formatter_write_html_attribute(buffer, uri)
      buffer.write_bytesview(HtmlHrefClose)
    }
    None => ()
  }

  if !style.is_default() {
    buffer.write_bytesview(HtmlRunOpenPrefix)
    formatter_write_html_style(buffer, style)
    buffer.write_bytesview(HtmlHrefClose)
  }
}

///|
fn formatter_close_html_run(
  buffer : @buffer.Buffer,
  style : @screen.CellStyle,
  hyperlink : String?,
) -> Unit {
  if !style.is_default() {
    buffer.write_bytesview(HtmlStyleClose)
  }
  match hyperlink {
    Some(_) => buffer.write_bytesview(HtmlAnchorClose)
    None => ()
  }
}

///|
fn formatter_write_html_style(
  buffer : @buffer.Buffer,
  style : @screen.CellStyle,
) -> Unit {
  formatter_write_html_color(buffer, "color", style.fg_color())
  formatter_write_html_color(buffer, "background-color", style.bg_color())
  formatter_write_html_color(
    buffer,
    "text-decoration-color",
    style.underline_color(),
  )

  let has_line = style.underline() != None ||
    style.strikethrough() ||
    style.overline() ||
    style.blink()
  if has_line {
    buffer.write_bytesview(b"text-decoration-line:")
    if style.underline() != None {
      buffer.write_bytesview(b" underline")
    }
    if style.strikethrough() {
      buffer.write_bytesview(b" line-through")
    }
    if style.overline() {
      buffer.write_bytesview(b" overline")
    }
    if style.blink() {
      buffer.write_bytesview(b" blink")
    }
    buffer.write_byte(b';')
  }

  match style.underline() {
    None => ()
    Single => buffer.write_bytesview(b"text-decoration-style: solid;")
    Double => buffer.write_bytesview(b"text-decoration-style: double;")
    Curly => buffer.write_bytesview(b"text-decoration-style: wavy;")
    Dotted => buffer.write_bytesview(b"text-decoration-style: dotted;")
    Dashed => buffer.write_bytesview(b"text-decoration-style: dashed;")
  }

  if style.bold() {
    buffer.write_bytesview(b"font-weight: bold;")
  }
  if style.italic() {
    buffer.write_bytesview(b"font-style: italic;")
  }
  if style.faint() {
    buffer.write_bytesview(b"opacity: 0.5;")
  }
  if style.invisible() {
    buffer.write_bytesview(b"visibility: hidden;")
  }
  if style.inverse() {
    buffer.write_bytesview(b"filter: invert(100%);")
  }
}

///|
fn formatter_write_html_color(
  buffer : @buffer.Buffer,
  property : String,
  color : @screen.StyleColor,
) -> Unit {
  if color.palette_index() is Some(index) {
    buffer.write_string_utf8(property)
    buffer.write_bytesview(b": var(--vt-palette-")
    @ascii.write_uint_ascii(buffer, index.to_uint64())
    buffer.write_bytesview(b");")
  } else if color.rgb_value() is Some(rgb) {
    buffer.write_string_utf8(property)
    buffer.write_bytesview(b": rgb(")
    @ascii.write_uint_ascii(buffer, rgb.r().to_uint64())
    buffer.write_bytesview(b", ")
    @ascii.write_uint_ascii(buffer, rgb.g().to_uint64())
    buffer.write_bytesview(b", ")
    @ascii.write_uint_ascii(buffer, rgb.b().to_uint64())
    buffer.write_bytesview(b");")
  }
}

///|
fn formatter_write_html_attribute(
  buffer : @buffer.Buffer,
  value : String,
) -> Unit {
  for char in value {
    let codepoint = char.to_int().reinterpret_as_uint()
    formatter_write_codepoint(Html, buffer, codepoint)
  }
}

///|
fn write_hex_byte(buffer : @buffer.Buffer, value : Byte) -> Unit {
  let high = (value >> 4).to_int()
  let low = (value & 0xF).to_int()
  buffer.write_byte(@ascii.hex_digit_upper(high))
  buffer.write_byte(@ascii.hex_digit_upper(low))
}
