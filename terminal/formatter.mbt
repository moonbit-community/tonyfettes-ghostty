///|
#derive(Eq, Debug)
pub(all) enum Format {
  Plain
  Vt
  Html
}

///|
#derive(Eq, Debug)
struct FormatterScreenExtra {
  cursor : Bool
  style : Bool
  hyperlink : Bool
  protection : Bool
  kitty_keyboard : Bool
  charsets : Bool
}

///|
pub fn FormatterScreenExtra::new(
  cursor~ : Bool = false,
  style~ : Bool = false,
  hyperlink~ : Bool = false,
  protection~ : Bool = false,
  kitty_keyboard~ : Bool = false,
  charsets~ : Bool = false,
) -> FormatterScreenExtra {
  { cursor, style, hyperlink, protection, kitty_keyboard, charsets, }
}

///|
pub fn FormatterScreenExtra::none() -> FormatterScreenExtra {
  FormatterScreenExtra::new()
}

///|
pub fn FormatterScreenExtra::styles() -> FormatterScreenExtra {
  FormatterScreenExtra::new(style=true, hyperlink=true)
}

///|
pub fn FormatterScreenExtra::all() -> FormatterScreenExtra {
  FormatterScreenExtra::new(
    cursor=true,
    style=true,
    hyperlink=true,
    protection=true,
    kitty_keyboard=true,
    charsets=true,
  )
}

///|
#derive(Eq, Debug)
struct FormatterTerminalExtra {
  palette : Bool
  modes : Bool
  scrolling_region : Bool
  tabstops : Bool
  pwd : Bool
  keyboard : Bool
  screen : FormatterScreenExtra
}

///|
pub fn FormatterTerminalExtra::new(
  palette~ : Bool = false,
  modes~ : Bool = false,
  scrolling_region~ : Bool = false,
  tabstops~ : Bool = false,
  pwd~ : Bool = false,
  keyboard~ : Bool = false,
  screen~ : FormatterScreenExtra = FormatterScreenExtra::none(),
) -> FormatterTerminalExtra {
  { palette, modes, scrolling_region, tabstops, pwd, keyboard, screen, }
}

///|
pub fn FormatterTerminalExtra::none() -> FormatterTerminalExtra {
  FormatterTerminalExtra::new()
}

///|
pub fn FormatterTerminalExtra::styles() -> FormatterTerminalExtra {
  FormatterTerminalExtra::new(
    palette=true,
    screen=FormatterScreenExtra::styles(),
  )
}

///|
pub fn FormatterTerminalExtra::all() -> FormatterTerminalExtra {
  FormatterTerminalExtra::new(
    palette=true,
    modes=true,
    scrolling_region=true,
    tabstops=true,
    pwd=true,
    keyboard=true,
    screen=FormatterScreenExtra::all(),
  )
}

///|
struct FormatterOptions {
  emit : Format
  unwrap : Bool
  trim : Bool
  selection : Selection?
  extra : FormatterTerminalExtra
}

///|
pub fn FormatterOptions::new(
  emit : Format,
  unwrap~ : Bool = false,
  trim~ : Bool = true,
  selection~ : Selection? = None,
  extra~ : FormatterTerminalExtra = FormatterTerminalExtra::styles(),
) -> FormatterOptions {
  { emit, unwrap, trim, selection, extra, }
}

///|
struct Formatter {
  terminal : StreamTerminal
  opts : FormatterOptions
}

///|
pub fn Formatter::new_terminal(
  terminal : StreamTerminal,
  opts : FormatterOptions,
) -> Formatter {
  { terminal, opts, }
}

///|
pub fn Formatter::format(self : Formatter) -> Bytes {
  let state = self.terminal.bridge()
  let total_rows = state.screen.scrollback.total_rows(state.screen.grid.rows)
  if total_rows == 0U {
    return b""
  }

  match formatter_selection_bounds(self, state, total_rows) {
    Some(bounds) => {
      let buffer = Buffer()
      formatter_write_prefix(self, state, buffer)
      formatter_write_content(self, state, bounds, buffer)
      formatter_write_suffix(self, state, buffer)
      buffer.contents()
    }
    None => b""
  }
}

///|
priv struct FormatterSelectionBounds {
  start : @screen.Coordinate
  end_ : @screen.Coordinate
  rectangle : Bool
}

///|
priv struct FormatterRowBounds {
  start_x : Int32
  end_x : Int32
}

///|
priv struct FormatterOutputState {
  mut vt_style : @screen.CellStyle
  mut html_open : Bool
  mut html_style : @screen.CellStyle
  mut html_hyperlink : String?
}

///|
fn FormatterOutputState::new() -> FormatterOutputState {
  {
    vt_style: @screen.CellStyle::new(),
    html_open: false,
    html_style: @screen.CellStyle::new(),
    html_hyperlink: None,
  }
}

///|
const NewlinePlain : Bytes = b"\n"

///|
fn formatter_selection_bounds(
  formatter : Formatter,
  state : StreamTerminalBridgeState,
  total_rows : UInt32,
) -> FormatterSelectionBounds? {
  let cols = state.screen.grid.cols
  if cols == 0 {
    return None
  }

  match formatter.opts.selection {
    None =>
      Some({
        start: @screen.Coordinate::new(0, 0U),
        end_: @screen.Coordinate::new(cols - 1, total_rows - 1U),
        rectangle: false,
      })
    Some(selection) => {
      let start = match state.point_from_pin(selection.start(), Screen) {
        Some(value) => value
        None => return None
      }
      let end_ = match state.point_from_pin(selection.end(), Screen) {
        Some(value) => value
        None => return None
      }
      if selection.rectangle() {
        Some({
          start: @screen.Coordinate::new(
            min_cell_count(start.x(), end_.x()),
            min_uint(start.y(), end_.y()),
          ),
          end_: @screen.Coordinate::new(
            max_cell_count(start.x(), end_.x()),
            formatter_max_uint(start.y(), end_.y()),
          ),
          rectangle: true,
        })
      } else if formatter_coord_before(end_, start) {
        Some({ start: end_, end_: start, rectangle: false, })
      } else {
        Some({ start, end_, rectangle: false, })
      }
    }
  }
}

///|
fn formatter_write_prefix(
  formatter : Formatter,
  state : StreamTerminalBridgeState,
  buffer : @buffer.Buffer,
) -> Unit {
  if formatter.opts.extra.palette {
    formatter_write_palette(formatter.opts.emit, state.palette(), buffer)
  }

  if formatter.opts.emit == Html {
    buffer.write_bytesview(HtmlWrapperOpen)
  }
}

///|
fn formatter_write_suffix(
  formatter : Formatter,
  state : StreamTerminalBridgeState,
  buffer : @buffer.Buffer,
) -> Unit {
  if formatter.opts.emit == Vt {
    formatter_write_terminal_extras(formatter, state, buffer)
  }

  if formatter.opts.emit == Html {
    buffer.write_bytesview(HtmlWrapperClose)
  }
}

///|
fn formatter_write_content(
  formatter : Formatter,
  state : StreamTerminalBridgeState,
  bounds : FormatterSelectionBounds,
  buffer : @buffer.Buffer,
) -> Unit {
  let output = FormatterOutputState::new()
  let mut blank_rows = 0
  let mut blank_cells = 0
  let mut y = bounds.start.y().reinterpret_as_int()
  let end_y = bounds.end_.y().reinterpret_as_int()
  while y <= end_y {
    match state.screen.scrollback.screen_row(state.screen.grid, y.to_uint16()) {
      None => y += 1
      Some(row) =>
        match formatter_row_bounds(state, bounds, y) {
          None => y += 1
          Some(row_bounds) => {
            if formatter_row_is_blank(state, y, row_bounds) {
              blank_rows += 1
              y += 1
              continue
            }

            if blank_rows > 0 {
              output.close(formatter.opts.emit, buffer)
              formatter_write_newlines(formatter.opts.emit, buffer, blank_rows)
              blank_rows = 0
            }

            if !row.wrap() || !formatter.opts.unwrap {
              blank_rows += 1
            }
            if !row.wrap_continuation() || !formatter.opts.unwrap {
              blank_cells = 0
            }

            let mut x = row_bounds.start_x
            while x <= row_bounds.end_x {
              match
                state.screen.scrollback.screen_cell(
                  state.screen.grid,
                  y.to_uint16(),
                  x.to_uint16(),
                ) {
                None => x += 1
                Some(cell) => {
                  match cell.wide() {
                    SpacerHead | SpacerTail => {
                      x += 1
                      continue
                    }
                    Narrow | Wide => ()
                  }

                  if formatter_cell_is_blank(formatter, cell) {
                    blank_cells += 1
                    x += 1
                    continue
                  }

                  if blank_cells > 0 {
                    formatter_write_spaces(buffer, blank_cells)
                    blank_cells = 0
                  }

                  let style = state.screen.grid.style_table.get(cell.style_id())
                  let hyperlink = if formatter.opts.emit == Html {
                    // The id lives in the row's `link_ids` side array, resolved by
                    // position (the cell carries only a presence bit).
                    match
                      state.screen.scrollback.screen_cell_hyperlink(
                        state.screen.grid,
                        y.to_uint16(),
                        x.to_uint16(),
                      ) {
                      Some(link) => Some(link.uri())
                      None => None
                    }
                  } else {
                    None
                  }

                  match formatter.opts.emit {
                    Plain => ()
                    Vt => output.sync_vt_style(style, buffer)
                    Html => output.sync_html_run(style, hyperlink, buffer)
                  }

                  formatter_write_cell_text(
                    formatter.opts.emit,
                    cell,
                    state.screen.grid.grapheme_table.get(cell.grapheme_id()),
                    buffer,
                  )
                  x += 1
                }
              }
            }

            y += 1
          }
        }
    }
  }

  output.close(formatter.opts.emit, buffer)
}

///|
fn formatter_row_bounds(
  state : StreamTerminalBridgeState,
  bounds : FormatterSelectionBounds,
  row : Int32,
) -> FormatterRowBounds? {
  let cols = state.screen.grid.cols.to_int()
  if cols <= 0 {
    return None
  }

  let mut start_x = if bounds.rectangle ||
    row == bounds.start.y().reinterpret_as_int() {
    bounds.start.x().to_int()
  } else {
    0
  }
  let mut end_x = if bounds.rectangle ||
    row == bounds.end_.y().reinterpret_as_int() {
    bounds.end_.x().to_int()
  } else {
    cols - 1
  }

  if start_x < 0 {
    start_x = 0
  }
  if end_x >= cols {
    end_x = cols - 1
  }
  if start_x > end_x {
    return None
  }

  if start_x > 0 {
    match
      state.screen.scrollback.screen_cell(
        state.screen.grid,
        row.to_uint16(),
        start_x.to_uint16(),
      ) {
      Some(cell) =>
        match cell.wide() {
          SpacerTail => start_x -= 1
          SpacerHead => return None
          Narrow | Wide => ()
        }
      None => ()
    }
  }

  Some({ start_x, end_x, })
}

///|
fn formatter_row_is_blank(
  state : StreamTerminalBridgeState,
  row : Int32,
  bounds : FormatterRowBounds,
) -> Bool {
  let mut x = bounds.start_x
  while x <= bounds.end_x {
    match
      state.screen.scrollback.screen_cell(
        state.screen.grid,
        row.to_uint16(),
        x.to_uint16(),
      ) {
      Some(cell) => if cell.has_text() { return false }
      None => ()
    }
    x += 1
  }
  true
}

///|
fn formatter_cell_is_blank(
  formatter : Formatter,
  cell : @screen.PageCellState,
) -> Bool {
  if formatter.opts.emit != Plain && (!cell.is_empty() || cell.has_styling()) {
    return false
  }
  if !cell.has_text() {
    return true
  }
  // A space carrying combining marks is a real grapheme, not blank padding.
  formatter.opts.trim &&
  cell.codepoint() == b' '.to_uint() &&
  !cell.has_grapheme()
}

///|
fn formatter_history_cell_is_blank(cell : @screen.PageCellState) -> Bool {
  if !cell.is_empty() || cell.has_styling() {
    return false
  }
  if !cell.has_text() {
    return true
  }
  // A space carrying combining marks is a real grapheme, not blank padding.
  cell.codepoint() == b' '.to_uint() && !cell.has_grapheme()
}

///|
fn formatter_write_cell_text(
  emit : Format,
  cell : @screen.PageCellState,
  grapheme_codepoints : ReadOnlyArray[UInt32],
  buffer : @buffer.Buffer,
) -> Unit {
  if !cell.has_text() {
    buffer.write_byte(b' ')
    return
  }

  formatter_write_codepoint(emit, buffer, cell.codepoint())
  // Emit combining marks so graphemes (é, 👍🏽, ZWJ sequences) survive
  // copy/format and VT-framebuffer serialization. The marks are resolved from the
  // grapheme table by the caller, since the cell holds only an id.
  for cp in grapheme_codepoints {
    formatter_write_codepoint(emit, buffer, cp)
  }
}

///|
fn formatter_write_codepoint(
  emit : Format,
  buffer : @buffer.Buffer,
  codepoint : UInt32,
) -> Unit {
  match emit {
    Plain | Vt =>
      buffer.write_char_utf8(codepoint.reinterpret_as_int().unsafe_to_char())
    Html =>
      if codepoint == b'<'.to_uint() {
        buffer.write_bytesview(b"&lt;")
      } else if codepoint == b'>'.to_uint() {
        buffer.write_bytesview(b"&gt;")
      } else if codepoint == b'&'.to_uint() {
        buffer.write_bytesview(b"&amp;")
      } else if codepoint == b'"'.to_uint() {
        buffer.write_bytesview(b"&quot;")
      } else if codepoint == b'\''.to_uint() {
        buffer.write_bytesview(b"&#39;")
      } else if codepoint < 0x80U {
        buffer.write_byte(codepoint.to_byte())
      } else {
        buffer.write_bytesview(b"&#")
        @ascii.write_uint_ascii(buffer, codepoint.to_uint64())
        buffer.write_byte(b';')
      }
  }
}

///|
fn formatter_write_spaces(buffer : @buffer.Buffer, count : Int32) -> Unit {
  let mut remaining = count
  while remaining > 0 {
    buffer.write_byte(b' ')
    remaining -= 1
  }
}

///|
fn formatter_write_newlines(
  emit : Format,
  buffer : @buffer.Buffer,
  count : Int32,
) -> Unit {
  let sequence = match emit {
    Plain => NewlinePlain
    Vt => NewlineVt
    Html => NewlineHtml
  }

  let mut remaining = count
  while remaining > 0 {
    buffer.write_bytesview(sequence)
    remaining -= 1
  }
}

///|
fn FormatterOutputState::close(
  self : FormatterOutputState,
  emit : Format,
  buffer : @buffer.Buffer,
) -> Unit {
  match emit {
    Plain => ()
    Vt =>
      if !self.vt_style.is_default() {
        buffer.write_bytesview(VtStyleReset)
        self.vt_style = @screen.CellStyle::new()
      }
    Html =>
      if self.html_open {
        formatter_close_html_run(buffer, self.html_style, self.html_hyperlink)
        self.html_open = false
        self.html_style = @screen.CellStyle::new()
        self.html_hyperlink = None
      }
  }
}

///|
fn formatter_coord_before(
  lhs : @screen.Coordinate,
  rhs : @screen.Coordinate,
) -> Bool {
  lhs.y() < rhs.y() || (lhs.y() == rhs.y() && lhs.x() < rhs.x())
}

///|
fn min_cell_count(
  lhs : @screen.CellCountInt,
  rhs : @screen.CellCountInt,
) -> @screen.CellCountInt {
  if lhs < rhs {
    lhs
  } else {
    rhs
  }
}

///|
fn max_cell_count(
  lhs : @screen.CellCountInt,
  rhs : @screen.CellCountInt,
) -> @screen.CellCountInt {
  if lhs > rhs {
    lhs
  } else {
    rhs
  }
}

///|
fn min_uint(lhs : UInt32, rhs : UInt32) -> UInt32 {
  if lhs < rhs {
    lhs
  } else {
    rhs
  }
}

///|
fn formatter_max_uint(lhs : UInt32, rhs : UInt32) -> UInt32 {
  if lhs > rhs {
    lhs
  } else {
    rhs
  }
}
