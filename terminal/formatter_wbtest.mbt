///|
fn plain_formatter(terminal : Terminal) -> Formatter {
  Formatter::new(
    terminal,
    FormatterOptions::new(Plain, extra=FormatterTerminalExtra::none()),
  )
}

///|
test "formatter helpers/cover guard branches and ordering helpers" {
  let terminal = Terminal::new()
  let formatter = plain_formatter(terminal)
  let state = terminal
  let single_cell_bounds : FormatterSelectionBounds = {
    start: @screen.Coordinate::new(0, 0U),
    end_: @screen.Coordinate::new(0, 0U),
    rectangle: false,
  }

  state.screen.grid = @screen.ScreenGridState::from_shared_storage(
    24,
    0,
    [],
    [],
    [],
    @screen.StyleTable::new(),
    @screen.HyperlinkTable::new(),
    @screen.GraphemeTable::new(),
  )
  guard formatter_selection_bounds(formatter, state, 1U) is None else {
    fail("expected zero-column guard to reject formatting")
  }
  guard formatter_row_bounds(state, single_cell_bounds, 0) is None else {
    fail("expected zero-column row bounds to reject formatting")
  }

  state.screen.grid = @screen.ScreenGridState::new(24, 80)

  guard min_cell_count(1, 2) == 1 &&
    min_cell_count(2, 1) == 1 &&
    max_cell_count(2, 1) == 2 &&
    max_cell_count(1, 2) == 2 &&
    min_uint(1U, 2U) == 1U &&
    formatter_max_uint(1U, 2U) == 2U else {
    fail("expected helper min/max ordering")
  }
  guard formatter_charset_final(Utf8) == b'B' &&
    formatter_charset_designator(G0) == b'(' else {
    fail("expected charset helper defaults")
  }

  let plain_palette = Buffer()
  formatter_write_palette(Plain, @color.default_palette(), plain_palette)
  guard plain_palette.contents() == b"" else {
    fail("expected plain palette helper to stay silent")
  }

  let vt_newline = Buffer()
  formatter_write_newlines(Vt, vt_newline, 1)
  guard vt_newline.contents() == b"\r\n" else {
    fail("expected VT newline helper")
  }
  let html_newline = Buffer()
  formatter_write_newlines(Html, html_newline, 2)
  guard html_newline.contents() == b"\n\n" else {
    fail("expected HTML newline helper")
  }

  state.charset.configure(G0, Ascii)
  state.charset.invoke(Gl, G3, false)
  state.charset.invoke(Gr, G0, false)
  let gr_zero_buffer = Buffer()
  formatter_write_screen_extras(
    FormatterScreenExtra::new(charsets=true),
    state,
    gr_zero_buffer,
  )
  guard gr_zero_buffer.contents() == b"\x1B(B\x1Bo" else {
    fail("expected GR G0 charset branch to stay silent")
  }
}

///|
test "formatter helpers/cover row bounds and sparse content paths" {
  let terminal = Terminal::new()
  let formatter = plain_formatter(terminal)
  let state = terminal

  let descending_bounds : FormatterSelectionBounds = {
    start: @screen.Coordinate::new(2, 0U),
    end_: @screen.Coordinate::new(1, 0U),
    rectangle: false,
  }
  guard formatter_row_bounds(state, descending_bounds, 0) is None else {
    fail("expected descending row bounds to stay empty")
  }
  let descending_buffer = Buffer()
  formatter_write_content(
    formatter, state, descending_bounds, descending_buffer,
  )
  guard descending_buffer.contents() == b"" else {
    fail("expected descending bounds content write to stay empty")
  }

  let clamped_bounds : FormatterSelectionBounds = {
    start: @screen.Coordinate::new(0, 0U),
    end_: @screen.Coordinate::new(99, 0U),
    rectangle: false,
  }
  match formatter_row_bounds(state, clamped_bounds, 0) {
    Some(bounds) =>
      if bounds.start_x != 0 || bounds.end_x != 79 {
        fail("expected oversized selection to clamp to visible width")
      }
    None => fail("expected oversized selection to clamp to visible width")
  }
  state.screen = TerminalScreenStorage::new(2, 2, 0)
  state.screen.grid = @screen.ScreenGridState::new(2, 2)
  state.screen.grid.row_cells(1)[1] = state.screen.grid.row_cells(1)[1].with_wide(
    SpacerHead,
  )
  let spacer_head_bounds : FormatterSelectionBounds = {
    start: @screen.Coordinate::new(1, 1U),
    end_: @screen.Coordinate::new(1, 1U),
    rectangle: false,
  }
  guard formatter_row_bounds(state, spacer_head_bounds, 1) is None else {
    fail("expected spacer-head row bounds to be skipped")
  }

  let sparse = Terminal::new()
  sparse.resize(1, 1, 0U, 0U)
  let sparse_state = sparse
  let missing_row_bounds : FormatterSelectionBounds = {
    start: @screen.Coordinate::new(0, 9U),
    end_: @screen.Coordinate::new(0, 9U),
    rectangle: false,
  }
  let missing_buffer = Buffer()
  formatter_write_content(
    formatter, sparse_state, missing_row_bounds, missing_buffer,
  )
  guard formatter_row_is_blank(sparse_state, 9, { start_x: 0, end_x: 0, }) else {
    fail("expected blank-row helper to treat missing rows as blank")
  }
  sparse_state.screen = TerminalScreenStorage::new(1, 2, 0)
  sparse_state.screen.grid = @screen.ScreenGridState::new(1, 2)
  let missing_row_cell_probe : FormatterSelectionBounds = {
    start: @screen.Coordinate::new(1, 9U),
    end_: @screen.Coordinate::new(1, 9U),
    rectangle: false,
  }
  match formatter_row_bounds(sparse_state, missing_row_cell_probe, 9) {
    Some(bounds) =>
      if bounds.start_x != 1 || bounds.end_x != 1 {
        fail("expected missing-row probe to preserve clamped bounds")
      }
    None => fail("expected missing-row probe to hit missing-cell guard")
  }
}

///|
test "formatter helpers/cover explicit empty format guard" {
  let terminal = Terminal::new()
  let state = terminal
  state.screen = TerminalScreenStorage::new(0, 0, 0)
  state.screen.grid = @screen.ScreenGridState::from_shared_storage(
    0,
    0,
    [],
    [],
    [],
    @screen.StyleTable::new(),
    @screen.HyperlinkTable::new(),
    @screen.GraphemeTable::new(),
  )
  let formatter = plain_formatter(terminal)
  guard formatter.format() == b"" else {
    fail("expected zero-row formatter guard")
  }
}
