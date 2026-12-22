///|
fn Terminal::print(self : Terminal, codepoint : UInt32) -> Unit {
  // Pattern-match the tag instead of `!= Main`: the latter compiles to a
  // polymorphic Eq::not_equal call (StatusDisplay derives Eq), which on this
  // per-codepoint hot path is pure overhead versus a direct tag comparison.
  guard self.display_state.status_display() is Main else { return }
  let width = if codepoint < 0x300U {
    if codepoint == 0U {
      0
    } else {
      1
    }
  } else {
    @wcwidth.codepoint_width(codepoint)
  }
  if width <= 0 ||
    (codepoint >= 0x1F3FBU && @wcwidth.is_emoji_modifier(codepoint)) {
    // Combine this codepoint onto the previous cell as part of its grapheme
    // cluster instead of giving it a cell of its own. This covers two cases:
    //   - zero-width codepoints (combining marks, ZWJ, variant selectors); and
    //   - emoji skin-tone modifiers U+1F3FB–U+1F3FF, which wcwidth reports as
    //     *wide* but which extend the preceding emoji (e.g. 👍 + 🏽 → 👍🏽).
    // Holds whether or not mode 2027 (GraphemeCluster) is enabled: upstream
    // Ghostty appends to the prior cell in both the legacy (wcwidth) and 2027
    // grapheme-segmentation paths. (General width>0 clustering via Unicode
    // grapheme breaks — e.g. ZWJ-joined emoji — is still a follow-up.)
    self.screen.grid.append_grapheme(self.screen.cursor, codepoint)
    return
  }

  // Evaluate getter arguments into locals before touching `self.screen.grid`
  // and `self.screen.cursor` so those heap receivers are not held live across
  // intervening calls (avoiding per-character incref/decref traffic).
  let protected_flag = self.protected_state.cursor_protected()
  let semantic_content = self.screen.semantic.cursor_content()
  let row_prompt = self.screen.semantic.row_prompt()
  let hyperlink = self.active_hyperlink()
  let wraparound = self.modes.get(Wraparound)
  let insert_mode = self.modes.get(Insert)
  self.screen.grid.print(
    self.screen.cursor,
    codepoint,
    width,
    self.current_style,
    protected_flag,
    semantic_content,
    row_prompt,
    hyperlink,
    wraparound,
    insert_mode,
  )
  self.previous_char = Some(codepoint)
}

///|
fn Terminal::print_slice(
  self : Terminal,
  codepoints : ArrayView[UInt32],
) -> Unit {
  guard self.display_state.status_display() is Main else { return }
  let protected_flag = self.protected_state.cursor_protected()
  let semantic_content = self.screen.semantic.cursor_content()
  let row_prompt = self.screen.semantic.row_prompt()
  let hyperlink = self.active_hyperlink()
  let wraparound = self.modes.get(Wraparound)
  let insert_mode = self.modes.get(Insert)
  let last = self.screen.grid.print_slice(
    self.screen.cursor,
    codepoints,
    self.current_style,
    protected_flag,
    semantic_content,
    row_prompt,
    hyperlink,
    wraparound,
    insert_mode,
  )
  if last != 0U {
    self.previous_char = Some(last)
  }
}

///|
fn Terminal::print_repeat(self : Terminal, count : UInt16) -> Unit {
  // See `print`: tag match avoids a polymorphic Eq::not_equal call.
  guard self.display_state.status_display() is Main else { return }
  match self.previous_char {
    Some(codepoint) => {
      let width = @wcwidth.codepoint_width(codepoint)
      if width <= 0 {
        return
      }

      self.screen.grid.print_repeat(
        self.screen.cursor,
        codepoint,
        width,
        self.current_style,
        self.protected_state.cursor_protected(),
        self.screen.semantic.cursor_content(),
        self.screen.semantic.row_prompt(),
        self.active_hyperlink(),
        self.modes.get(Wraparound),
        self.modes.get(Insert),
        count,
      )
      self.previous_char = Some(codepoint)
    }
    None => ()
  }
}

///|
fn Terminal::carriage_return(self : Terminal) -> Unit {
  self.screen.cursor.set_pending_wrap(false)
  let target = if self.modes.get(Origin) {
    self.screen.cursor.left_margin().to_int()
  } else if self.screen.cursor.x().to_int() >=
    self.screen.cursor.left_margin().to_int() {
    self.screen.cursor.left_margin().to_int()
  } else {
    0
  }
  self.screen.cursor.set_x(target.to_uint16())
}

///|
fn Terminal::linefeed(self : Terminal) -> Unit {
  self.index()
  if self.modes.get(Linefeed) {
    self.carriage_return()
  }
}

///|
fn Terminal::index(self : Terminal) -> Unit {
  // `TerminalCursorState` is already shared mutable state, so write the field
  // directly. Calling the one-store setter here retains and releases the cursor
  // receiver once for every linefeed on the native backend.
  self.screen.cursor.set_pending_wrap(false)
  // Keep the region coordinates as scalars across the decision tree. Besides
  // matching upstream `Terminal.index`, this avoids reloading them through two
  // index-only predicate methods before the scroll call.
  let y = self.screen.cursor.y().to_int()
  let x = self.screen.cursor.x().to_int()
  let top = self.screen.cursor.top_margin().to_int()
  let bottom = self.screen.cursor.bottom_margin().to_int()
  let left = self.screen.cursor.left_margin().to_int()
  let right = self.screen.cursor.right_margin().to_int()
  if y < top || y > bottom || x < left || x > right {
    if y < self.screen.grid.rows().to_int() - 1 {
      self.screen.cursor.set_y((y + 1).to_uint16())
    }
  } else {
    if self.active_screen is Primary &&
      y == bottom &&
      top == 0 &&
      left == 0 &&
      right == self.screen.grid.cols().to_int() - 1 {
      self.screen.scrollback.capture_top_scroll_region_up(
        self.screen.grid,
        bottom,
        1,
      )
    }
    self.screen.grid.index(self.screen.cursor, self.current_style)
  }
  self.apply_semantic_after_newline()
}

///|
/// Whether an explicit scroll-up operation can transfer its top rows into the
/// primary screen's scrollback. `index` keeps the same conditions in its scalar
/// decision tree; CSI scroll-up also uses this domain predicate.
fn Terminal::primary_top_scroll_region_captures_scrollback(
  self : Terminal,
) -> Bool {
  self.active_screen is Primary &&
  self.screen.cursor.top_margin() == 0 &&
  self.screen.cursor.left_margin() == 0 &&
  self.screen.cursor.right_margin() == self.screen.grid.cols() - 1
}

///|
fn Terminal::reverse_index(self : Terminal) -> Unit {
  if self.screen.cursor.y() != self.screen.cursor.top_margin() ||
    self.screen.cursor.x().to_int() < self.screen.cursor.left_margin().to_int() ||
    self.screen.cursor.x().to_int() > self.screen.cursor.right_margin().to_int() {
    self.cursor_up(@vt.CursorMovement::new(1))
    return
  }

  if self.active_screen == Primary &&
    self.screen.cursor.top_margin() == 0 &&
    self.screen.cursor.bottom_margin() == self.screen.grid.rows() - 1 &&
    self.screen.cursor.left_margin() == 0 &&
    self.screen.cursor.right_margin() == self.screen.grid.cols() - 1 {
    self.screen.scrollback.capture_full_screen_scroll_down(self.screen.grid, 1)
  }
  self.screen.grid.scroll_down(self.screen.cursor, self.current_style, 1)
}

///|
fn Terminal::decaln(self : Terminal) -> Unit {
  self.current_style = @screen.CellStyle::new()
    .with_fg_color(self.current_style.fg_color())
    .with_bg_color(self.current_style.bg_color())
  self.modes = self.modes.set(Origin, false)
  self.screen.cursor.full_reset()
  self.screen.grid.decaln(self.current_style)
  self.screen.cursor.set_cursor_pos(1, 1, false)
}

///|
fn Terminal::horizontal_tab(self : Terminal, count : UInt16) -> Unit {
  let mut remaining = count.to_int()
  while remaining > 0 {
    let x = self.screen.cursor.x()
    self.horizontal_tab_once()
    if x == self.screen.cursor.x() {
      return
    }
    remaining -= 1
  }
}

///|
fn Terminal::horizontal_tab_once(self : Terminal) -> Unit {
  let right_limit = self.screen.cursor.right_margin().to_int()
  while self.screen.cursor.x().to_int() < right_limit {
    self.cursor_right(@vt.CursorMovement::new(1))
    if self.tabstops.get(self.screen.cursor.x()) {
      return
    }
  }
}

///|
fn Terminal::horizontal_tab_back(self : Terminal, count : UInt16) -> Unit {
  let mut remaining = count.to_int()
  while remaining > 0 {
    let x = self.screen.cursor.x()
    self.horizontal_tab_back_once()
    if x == self.screen.cursor.x() {
      return
    }
    remaining -= 1
  }
}

///|
fn Terminal::horizontal_tab_back_once(self : Terminal) -> Unit {
  let left_limit = if self.modes.get(Origin) {
    self.screen.cursor.left_margin().to_int()
  } else {
    0
  }

  while true {
    if self.screen.cursor.x().to_int() <= left_limit {
      return
    }
    self.cursor_left(@vt.CursorMovement::new(1))
    if self.tabstops.get(self.screen.cursor.x()) {
      return
    }
  }
}

///|
fn Terminal::cursor_up(self : Terminal, movement : @vt.CursorMovement) -> Unit {
  self.screen.cursor.set_pending_wrap(false)
  let y = self.screen.cursor.y().to_int()
  let top = self.screen.cursor.top_margin().to_int()
  let max = if y >= top { y - top } else { y }
  let count = bounded_count(movement_count_int(movement), max)
  self.screen.cursor.set_cursor_pos(
    (y - count + 1).to_uint16(),
    self.screen.cursor.x() + 1,
    false,
  )
}

///|
fn Terminal::cursor_down(
  self : Terminal,
  movement : @vt.CursorMovement,
) -> Unit {
  self.screen.cursor.set_pending_wrap(false)
  let y = self.screen.cursor.y().to_int()
  let bottom = self.screen.cursor.bottom_margin().to_int()
  let max = if y <= bottom { bottom - y } else { self.rows().to_int() - y - 1 }
  let count = bounded_count(movement_count_int(movement), max)
  self.screen.cursor.set_cursor_pos(
    (y + count + 1).to_uint16(),
    self.screen.cursor.x() + 1,
    false,
  )
}

///|
fn Terminal::cursor_right(
  self : Terminal,
  movement : @vt.CursorMovement,
) -> Unit {
  self.screen.cursor.set_pending_wrap(false)
  let x = self.screen.cursor.x().to_int()
  let right = self.screen.cursor.right_margin().to_int()
  let max = if x <= right { right - x } else { self.columns().to_int() - x - 1 }
  let count = bounded_count(movement_count_int(movement), max)
  self.screen.cursor.set_cursor_pos(
    self.screen.cursor.y() + 1,
    (x + count + 1).to_uint16(),
    false,
  )
}

///|
fn Terminal::cursor_left(
  self : Terminal,
  movement : @vt.CursorMovement,
) -> Unit {
  let wrap_mode = if !self.modes.get(Wraparound) {
    0
  } else if self.modes.get(ReverseWrapExtended) {
    2
  } else if self.modes.get(ReverseWrap) {
    1
  } else {
    0
  }

  let mut count = movement_count_int(movement)
  if wrap_mode == 0 {
    let x = self.screen.cursor.x().to_int()
    let left_limit = if self.modes.get(Origin) {
      self.screen.cursor.left_margin().to_int()
    } else {
      0
    }
    let max = if x >= left_limit { x - left_limit } else { x }
    self.screen.cursor.set_pending_wrap(false)
    self.screen.cursor.set_cursor_pos(
      self.screen.cursor.y() + 1,
      (x - bounded_count(count, max) + 1).to_uint16(),
      false,
    )
    return
  }

  if self.screen.cursor.pending_wrap() {
    count -= 1
    self.screen.cursor.set_pending_wrap(false)
  }
  if count <= 0 {
    return
  }

  let top = self.screen.cursor.top_margin().to_int()
  let bottom = self.screen.cursor.bottom_margin().to_int()
  let right_margin = self.screen.cursor.right_margin().to_int()
  let left_margin = if self.screen.cursor.x().to_int() <
    self.screen.cursor.left_margin().to_int() {
    0
  } else {
    self.screen.cursor.left_margin().to_int()
  }

  if self.screen.cursor.x().to_int() == left_margin &&
    wrap_mode == 1 &&
    self.screen.cursor.y().to_int() <= top {
    self.screen.cursor.set_x(left_margin.to_uint16())
    self.screen.cursor.set_y(top.to_uint16())
    return
  }

  while true {
    let max = self.screen.cursor.x().to_int() - left_margin
    let amount = min_int(max, count)
    count -= amount
    self.screen.cursor.set_cursor_pos(
      self.screen.cursor.y() + 1,
      (self.screen.cursor.x().to_int() - amount + 1).to_uint16(),
      false,
    )
    if count == 0 {
      return
    }

    if self.screen.cursor.y().to_int() == top {
      if wrap_mode != 2 {
        return
      }
      self.screen.cursor.set_x(right_margin.to_uint16())
      self.screen.cursor.set_y(bottom.to_uint16())
      count -= 1
      continue
    }

    if self.screen.cursor.y().to_int() == 0 {
      return
    }

    if wrap_mode != 2 {
      match self.screen.grid.row(self.screen.cursor.y() - 1) {
        Some(prev_row) => if !prev_row.wrap() { return }
        None => return
      }
    }

    self.screen.cursor.set_x(right_margin.to_uint16())
    self.screen.cursor.set_y(self.screen.cursor.y() - 1)
    count -= 1
  }
}

///|
fn movement_count(movement : @vt.CursorMovement) -> @screen.CellCountInt {
  if movement.value() == 0 {
    1
  } else {
    movement.value()
  }
}

///|
fn movement_count_int(movement : @vt.CursorMovement) -> Int32 {
  movement_count(movement).to_int()
}

///|
fn bounded_count(request : Int32, max : Int32) -> Int32 {
  if request > max {
    max
  } else {
    request
  }
}

///|
fn saturated_request(value : Int32) -> @screen.CellCountInt {
  if value > 0xFFFF {
    0xFFFF
  } else {
    value.to_uint16()
  }
}

///|
fn saturated_dimension(count : @screen.CellCountInt, unit : UInt32) -> UInt32 {
  let product = count.to_uint64() * unit.to_uint64()
  if product > 0xFFFFFFFFUL {
    0xFFFFFFFF
  } else {
    product.to_uint()
  }
}

///|
/// Smaller of two ints. Hub-local copy of the trivial helper that used to live
/// in the grid file (the grid keeps its own private copy in @grid).
fn min_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}
