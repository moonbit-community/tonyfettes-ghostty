///|
const DefaultCellWidthPx : UInt32 = 10U

///|
const DefaultCellHeightPx : UInt32 = 20U

///|
const MinColumns : Int32 = 1

///|
const MaxColumns : Int32 = 240

///|
const MinRows : Int32 = 1

///|
const MaxRows : Int32 = 120

///|
const DefaultBackground : String = "#101418"

///|
const DefaultForeground : String = "#dce4ea"

///|
priv struct TerminalLog {
  mut bell_count : Int32
  mut title_change_count : Int32
  pty : @buffer.Buffer
}

///|
fn TerminalLog::new() -> TerminalLog {
  { bell_count: 0, title_change_count: 0, pty: Buffer(), }
}

///|
fn TerminalLog::clear(self : TerminalLog) -> Unit {
  self.bell_count = 0
  self.title_change_count = 0
  self.pty.reset()
}

///|
fn TerminalLog::write_pty(self : TerminalLog, data : Bytes) -> Unit {
  self.pty.write_bytesview(data)
}

///|
fn TerminalLog::ring(self : TerminalLog) -> Unit {
  self.bell_count += 1
}

///|
fn TerminalLog::title_changed(self : TerminalLog) -> Unit {
  self.title_change_count += 1
}

///|
fn TerminalLog::pty_text(self : TerminalLog) -> String {
  @utf8.decode_lossy(self.pty.contents())
}

///|
priv struct GhosttyTerminal {
  terminal : @terminal.StreamTerminal
  render : @terminal.RenderState
  log : TerminalLog
  mut background : String
  mut foreground : String
}

///|
fn GhosttyTerminal::new(
  cols~ : Int32 = 80,
  rows~ : Int32 = 24,
  background~ : String = DefaultBackground,
  foreground~ : String = DefaultForeground,
) -> GhosttyTerminal {
  let log = TerminalLog::new()
  let terminal = @terminal.StreamTerminal::new(
    write_pty=fn(data) { log.write_pty(data) },
    bell=fn() { log.ring() },
    title_changed=fn() { log.title_changed() },
    xtversion=fn() { "ghostty-rabbita-asciinema" },
  )
  terminal.set_size(fn() {
    Some(
      @size_report.Size::new(
        terminal.rows(),
        terminal.columns(),
        DefaultCellWidthPx,
        DefaultCellHeightPx,
      ),
    )
  })
  terminal.set_enquiry(fn() { @utf8.encode("ghostty-rabbita") })
  ignore(
    terminal.resize(
      clamp_columns(cols),
      clamp_rows(rows),
      DefaultCellWidthPx,
      DefaultCellHeightPx,
    ),
  )
  let render = @terminal.RenderState::new()
  render.update(terminal)
  { terminal, render, log, background, foreground, }
}

///|
#warnings("-unused_value")
fn GhosttyTerminal::deinit(self : GhosttyTerminal) -> Unit {
  self.terminal.deinit()
}

///|
fn GhosttyTerminal::refresh(self : GhosttyTerminal) -> Unit {
  self.render.update(self.terminal)
}

///|
fn GhosttyTerminal::reset(
  self : GhosttyTerminal,
  cols~ : Int32,
  rows~ : Int32,
) -> Unit {
  self.terminal.reset()
  self.log.clear()
  ignore(
    self.terminal.resize(
      clamp_columns(cols),
      clamp_rows(rows),
      DefaultCellWidthPx,
      DefaultCellHeightPx,
    ),
  )
  self.refresh()
}

///|
fn GhosttyTerminal::resize(
  self : GhosttyTerminal,
  cols~ : Int32,
  rows~ : Int32,
) -> Unit {
  ignore(
    self.terminal.resize(
      clamp_columns(cols),
      clamp_rows(rows),
      DefaultCellWidthPx,
      DefaultCellHeightPx,
    ),
  )
  self.refresh()
}

///|
fn GhosttyTerminal::write_text(self : GhosttyTerminal, text : String) -> Unit {
  self.terminal.next_slice(@utf8.encode(text))
  self.refresh()
}

///|
fn GhosttyTerminal::set_theme(
  self : GhosttyTerminal,
  background~ : String,
  foreground~ : String,
) -> Unit {
  self.background = background
  self.foreground = foreground
}

///|
fn GhosttyTerminal::title(self : GhosttyTerminal) -> String? {
  self.terminal.title()
}

///|
fn GhosttyTerminal::bell_count(self : GhosttyTerminal) -> Int32 {
  self.log.bell_count
}

///|
fn GhosttyTerminal::title_change_count(self : GhosttyTerminal) -> Int32 {
  self.log.title_change_count
}

///|
fn GhosttyTerminal::pty_text(self : GhosttyTerminal) -> String {
  self.log.pty_text()
}

///|
fn GhosttyTerminal::rows(self : GhosttyTerminal) -> Int32 {
  self.terminal.rows().to_int()
}

///|
fn GhosttyTerminal::cols(self : GhosttyTerminal) -> Int32 {
  self.terminal.columns().to_int()
}

///|
fn GhosttyTerminal::cursor_x(self : GhosttyTerminal) -> Int32 {
  self.terminal.cursor_x().to_int()
}

///|
fn GhosttyTerminal::cursor_y(self : GhosttyTerminal) -> Int32 {
  self.terminal.cursor_y().to_int()
}

///|
#warnings("-unused_value")
fn GhosttyTerminal::plain_viewport(self : GhosttyTerminal) -> String {
  let out = Buffer()
  let rows = self.rows()
  let cols = self.cols()
  for row in 0..<rows {
    if row > 0 {
      out.write_byte(b'\n')
    }
    for col in 0..<cols {
      let cell = self.terminal.screen_cell_snapshot(
        row.to_uint16(),
        col.to_uint16(),
      )
      match cell {
        Some(cell) => out.write_string_utf8(self.cell_text(row, col, cell))
        None => out.write_byte(b' ')
      }
    }
  }
  @utf8.decode_lossy(out.contents())
}

///|
fn GhosttyTerminal::view(
  self : GhosttyTerminal,
  class~ : String = "terminal-host",
) -> @html.Html {
  self.refresh()
  let row_nodes : Array[@html.Html] = []
  let rows = self.rows()
  let cols = self.cols()
  // Snapshot the palette once per frame; every cell shares it rather than
  // re-snapshotting (a 256-entry copy) per cell.
  let palette = self.terminal.palette()
  for row in 0..<rows {
    let cells : Array[@html.Html] = []
    for col in 0..<cols {
      cells.push(self.cell_view(row, col, palette))
    }
    row_nodes.push(
      @html.div(
        class="terminal-row",
        style=["grid-template-columns: repeat(\{cols}, 1ch)"],
        cells,
      ),
    )
  }
  @html.div(
    class~,
    style=[
      "background: \{self.background}",
      "color: \{self.foreground}",
      "--terminal-cols: \{cols}",
      "--terminal-rows: \{rows}",
    ],
    row_nodes,
  )
}

///|
fn GhosttyTerminal::cell_view(
  self : GhosttyTerminal,
  row : Int32,
  col : Int32,
  palette : Array[@color.RGB],
) -> @html.Html {
  let cell = self.terminal.screen_cell_snapshot(
    row.to_uint16(),
    col.to_uint16(),
  )
  let (text, style, hyperlink) = match cell {
    Some(cell) =>
      (
        self.cell_text(row, col, cell),
        self.cell_style(row, col, palette),
        self.terminal
        .screen_cell_hyperlink_snapshot(row.to_uint16(), col.to_uint16())
        .map(link => link.uri()),
      )
    None => {
      let empty_style : Array[String] = []
      (" ", empty_style, None)
    }
  }
  let class = if self.is_cursor_cell(row, col) {
    "terminal-cell terminal-cursor"
  } else {
    "terminal-cell"
  }
  let span = @html.span(class~, style~, text)
  match hyperlink {
    Some(uri) => @html.a(class="terminal-link", href=uri, span)
    None => span
  }
}

///|
fn GhosttyTerminal::cell_text(
  self : GhosttyTerminal,
  row : Int32,
  col : Int32,
  cell : @page.PageCellState,
) -> String {
  match cell.wide() {
    SpacerHead | SpacerTail => return " "
    Narrow | Wide => ()
  }
  if !cell.has_text() {
    return " "
  }
  // Base codepoint followed by any stored grapheme extras (combining marks,
  // emoji skin-tone modifiers, …) so the rendered text keeps the full cluster.
  // The cell holds only a grapheme id; resolve the marks through the terminal.
  let codepoints = [cell.codepoint()]
  for
    cp in self.terminal.screen_cell_grapheme_codepoints_snapshot(
      row.to_uint16(),
      col.to_uint16(),
    ) {
    codepoints.push(cp)
  }
  codepoints_to_string(codepoints)
}

///|
fn GhosttyTerminal::cell_style(
  self : GhosttyTerminal,
  row : Int32,
  col : Int32,
  palette : Array[@color.RGB],
) -> Array[String] {
  let styles : Array[String] = []
  // The cell holds only a `StyleId`; resolve the full `CellStyle` through the
  // terminal's shared style table by position.
  let style = self.terminal
    .screen_cell_style_snapshot(row.to_uint16(), col.to_uint16())
    .unwrap_or(@style.CellStyle::new())
  let fg = style_color_css(style.fg_color(), palette)
  // The background color lives entirely in the style now (no separate
  // background-cell kind), so resolve it from `style.bg_color()`.
  let bg = style_color_css(style.bg_color(), palette)
  let (resolved_fg, resolved_bg) = if style.inverse() {
    (Some(bg.unwrap_or(self.background)), Some(fg.unwrap_or(self.foreground)))
  } else {
    (fg, bg)
  }
  match resolved_fg {
    Some(color) => styles.push("color: \{color}")
    None => ()
  }
  match resolved_bg {
    Some(color) => styles.push("background-color: \{color}")
    None => ()
  }
  if style.bold() {
    styles.push("font-weight: 700")
  }
  if style.italic() {
    styles.push("font-style: italic")
  }
  if style.faint() {
    styles.push("opacity: 0.55")
  }
  if style.invisible() {
    styles.push("visibility: hidden")
  }
  let decoration = text_decoration(style)
  match decoration {
    Some(value) => styles.push(value)
    None => ()
  }
  styles
}

///|
fn GhosttyTerminal::is_cursor_cell(
  self : GhosttyTerminal,
  row : Int32,
  col : Int32,
) -> Bool {
  self.terminal.cursor_visible() &&
  row == self.terminal.cursor_y().to_int() &&
  col == self.terminal.cursor_x().to_int()
}

///|
fn codepoints_to_string(codepoints : Array[UInt32]) -> String {
  let out = Buffer()
  for codepoint in codepoints {
    if codepoint == 0U {
      out.write_byte(b' ')
    } else {
      out.write_char_utf8(codepoint.reinterpret_as_int().unsafe_to_char())
    }
  }
  @utf8.decode_lossy(out.contents())
}

///|
fn style_color_css(
  color : @style.StyleColor,
  palette : Array[@color.RGB],
) -> String? {
  match color.rgb_value() {
    Some(rgb) => Some(rgb_css(rgb))
    None =>
      match color.palette_index() {
        Some(index) => Some(rgb_css(palette[index.to_int()]))
        None => None
      }
  }
}

///|
fn rgb_css(rgb : @color.RGB) -> String {
  "rgb(\{rgb.r().to_int()}, \{rgb.g().to_int()}, \{rgb.b().to_int()})"
}

///|
fn text_decoration(style : @style.CellStyle) -> String? {
  let lines : Array[String] = []
  if style.underline() != None {
    lines.push("underline")
  }
  if style.strikethrough() {
    lines.push("line-through")
  }
  if style.overline() {
    lines.push("overline")
  }
  if lines.is_empty() {
    None
  } else {
    let decoration_style = match style.underline() {
      None | Single => "solid"
      Double => "double"
      Curly => "wavy"
      Dotted => "dotted"
      Dashed => "dashed"
    }
    let line_value = lines.join(" ")
    Some(
      "text-decoration-line: \{line_value}; text-decoration-style: \{decoration_style}",
    )
  }
}

///|
fn clamp_columns(cols : Int32) -> UInt16 {
  cols.clamp(min=MinColumns, max=MaxColumns).to_uint16()
}

///|
fn clamp_rows(rows : Int32) -> UInt16 {
  rows.clamp(min=MinRows, max=MaxRows).to_uint16()
}
