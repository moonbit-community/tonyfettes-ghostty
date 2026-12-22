///|
fn PageList::track_pin(
  self : PageList,
  node : PageListNode,
  y : @size.CellCountInt,
  x : Int32,
) -> PageListPin {
  let pin = { node, y, x, garbage: false, }
  self.tracked_pins.push(pin)
  pin
}

///|
pub fn PageList::pin(
  self : PageList,
  grid : @grid.ScreenGridState,
  point : @point.Point,
) -> PageListPin? {
  self.track_pin_at_point(grid, point)
}

///|
pub fn PageList::track_pin_at_point(
  self : PageList,
  grid : @grid.ScreenGridState,
  point : @point.Point,
) -> PageListPin? {
  let x = point.coord().x().to_int()
  if x < 0 || x >= grid.cols.to_int() {
    return None
  }
  match self.row_source_for_point(grid, point) {
    Some(History(index)) =>
      Some(self.track_pin(self.history[index].node, self.history[index].y, x))
    Some(Screen(index)) =>
      Some(self.track_pin(self.active_node, index.to_uint16(), x))
    None => None
  }
}

///|
pub fn PageList::untrack_pin(self : PageList, pin : PageListPin) -> Unit {
  let next : Array[PageListPin] = []
  for tracked in self.tracked_pins {
    if !physical_equal(tracked, pin) {
      next.push(tracked)
    }
  }
  self.tracked_pins = next
}

///|
fn PageList::tracked_pin_index(self : PageList, pin : PageListPin) -> Int32? {
  for index in 0..<self.tracked_pins.length() {
    if physical_equal(self.tracked_pins[index], pin) {
      return Some(index)
    }
  }
  None
}

///|
pub fn PageList::point_from_pin(
  self : PageList,
  grid : @grid.ScreenGridState,
  pin : PageListPin,
  tag : @point.Tag,
) -> @point.Coordinate? {
  match self.tracked_pin_index(pin) {
    Some(index) => {
      let pin = self.tracked_pins[index]
      if pin.garbage {
        return None
      }
      self.point_from_pin_node(grid, pin, tag)
    }
    None => None
  }
}

///|
pub fn PageList::pin_from_tracked_pin(
  self : PageList,
  pin : PageListPin,
) -> PageListPin? {
  match self.tracked_pin_index(pin) {
    Some(index) => {
      let pin = self.tracked_pins[index]
      if pin.garbage {
        None
      } else {
        Some(self.track_pin(pin.node, pin.y, pin.x))
      }
    }
    None => None
  }
}

///|
pub fn PageList::point_from_pin_ref(
  self : PageList,
  grid : @grid.ScreenGridState,
  pin : Pin,
  tag : @point.Tag,
) -> @point.Coordinate? {
  self.point_from_pin(grid, pin.pin, tag)
}

///|
pub fn PageList::untrack_pin_ref(self : PageList, pin : Pin) -> Unit {
  self.untrack_pin(pin.pin)
}

///|
pub fn PageList::pin_x(
  self : PageList,
  pin : PageListPin,
) -> @size.CellCountInt? {
  match self.tracked_pin_index(pin) {
    Some(index) =>
      if self.tracked_pins[index].garbage {
        None
      } else {
        Some(self.tracked_pins[index].x.to_uint16())
      }
    None => None
  }
}

///|
fn PageList::point_from_pin_node(
  self : PageList,
  grid : @grid.ScreenGridState,
  pin : PageListPin,
  tag : @point.Tag,
) -> @point.Coordinate? {
  let x = pin.x.to_uint16()
  match self.row_source_for_pin(pin) {
    Some(source) => self.point_from_source(grid, source, x, tag)
    None => None
  }
}

///|
fn PageList::point_from_source(
  self : PageList,
  grid : @grid.ScreenGridState,
  source : PageListRowSource,
  x : @size.CellCountInt,
  tag : @point.Tag,
) -> @point.Coordinate? {
  match source {
    History(index) =>
      match tag {
        Active => None
        Viewport =>
          self
          .viewport_index_for_source(grid, source)
          .map(fn(row) { @point.Coordinate::new(x, row.reinterpret_as_uint()) })
        Screen => Some(@point.Coordinate::new(x, index.reinterpret_as_uint()))
        History => Some(@point.Coordinate::new(x, index.reinterpret_as_uint()))
      }
    Screen(index) =>
      match tag {
        Active => Some(@point.Coordinate::new(x, index.reinterpret_as_uint()))
        Viewport =>
          self
          .viewport_index_for_source(grid, source)
          .map(fn(row) { @point.Coordinate::new(x, row.reinterpret_as_uint()) })
        Screen =>
          Some(
            @point.Coordinate::new(
              x,
              (self.history.length() + index).reinterpret_as_uint(),
            ),
          )
        History => None
      }
  }
}

///|
fn PageList::row_source_for_pin(
  self : PageList,
  pin : PageListPin,
) -> PageListRowSource? {
  if physical_equal(pin.node, self.active_node) {
    let index = pin.y.to_int()
    if index >= 0 && index < self.rows.to_int() {
      return Some(Screen(index))
    }
    return None
  }

  for index in 0..<self.history.length() {
    if physical_equal(pin.node, self.history[index].node) &&
      pin.y == self.history[index].y {
      return Some(History(index))
    }
  }
  None
}

///|
fn PageList::viewport_index_for_source(
  self : PageList,
  grid : @grid.ScreenGridState,
  source : PageListRowSource,
) -> Int32? {
  let row = match source {
    History(index) => index
    Screen(index) => self.history.length() + index
  }
  let top = self.viewport_row_offset()
  let bottom = top + grid.rows.to_int()
  if row < top || row >= bottom {
    None
  } else {
    Some(row - top)
  }
}

///|
fn PageList::move_pins_for_cell(
  self : PageList,
  source_node : PageListNode,
  source_y : @size.CellCountInt,
  source_x : Int32,
  target_node : PageListNode,
  target_y : @size.CellCountInt,
  target_x : Int32,
) -> Unit {
  for index in 0..<self.tracked_pins.length() {
    if physical_equal(self.tracked_pins[index].node, source_node) &&
      self.tracked_pins[index].y == source_y &&
      self.tracked_pins[index].x == source_x &&
      !self.tracked_pins[index].garbage {
      self.tracked_pins[index].node = target_node
      self.tracked_pins[index].y = target_y
      self.tracked_pins[index].x = target_x
    }
  }
}

///|
fn PageList::move_pins_for_row(
  self : PageList,
  source_node : PageListNode,
  source_y : @size.CellCountInt,
  target_node : PageListNode,
  target_y : @size.CellCountInt,
) -> Unit {
  for index in 0..<self.tracked_pins.length() {
    if physical_equal(self.tracked_pins[index].node, source_node) &&
      self.tracked_pins[index].y == source_y &&
      !self.tracked_pins[index].garbage {
      self.tracked_pins[index].node = target_node
      self.tracked_pins[index].y = target_y
    }
  }
}

///|
fn PageList::clamp_pins_to_cols(
  self : PageList,
  cols : @size.CellCountInt,
) -> Unit {
  let max_x = cols.to_int() - 1
  for index in 0..<self.tracked_pins.length() {
    if self.tracked_pins[index].x > max_x {
      self.tracked_pins[index].x = max_x
    }
  }
}

///|
fn PageList::mark_pins_for_rows_garbage(
  self : PageList,
  rows : Array[PageListRow],
) -> Unit {
  for row in rows {
    self.mark_pins_for_row_garbage(row)
  }
}

///|
fn PageList::mark_pins_for_row_garbage(
  self : PageList,
  row : PageListRow,
) -> Unit {
  for index in 0..<self.tracked_pins.length() {
    if physical_equal(self.tracked_pins[index].node, row.node) &&
      self.tracked_pins[index].y == row.y {
      self.mark_pin_garbage(index)
    }
  }
}

///|
fn PageList::mark_pin_garbage(self : PageList, index : Int32) -> Unit {
  match self.viewport_pin {
    Some(viewport_pin) =>
      if physical_equal(self.tracked_pins[index], viewport_pin) {
        self.tracked_pins[index].node = self.active_node
        self.tracked_pins[index].y = 0
        self.tracked_pins[index].x = 0
        self.tracked_pins[index].garbage = false
        return
      }
    None => ()
  }
  self.tracked_pins[index].node = self.active_node
  self.tracked_pins[index].y = 0
  self.tracked_pins[index].x = 0
  self.tracked_pins[index].garbage = true
}

///|
fn PageList::tracked_viewport_pin_index(self : PageList) -> Int32? {
  match self.viewport_pin {
    Some(pin) => self.tracked_pin_index(pin)
    None => None
  }
}

///|
fn PageList::reset_tracked_viewport_pin(
  self : PageList,
  row : PageListRow,
) -> Bool {
  match self.tracked_viewport_pin_index() {
    Some(index) => {
      self.tracked_pins[index].node = row.node
      self.tracked_pins[index].y = row.y
      self.tracked_pins[index].x = 0
      self.tracked_pins[index].garbage = false
      true
    }
    None => false
  }
}

///|
fn PageList::reset_or_create_viewport_pin(
  self : PageList,
  row : PageListRow,
) -> Unit {
  if !self.reset_tracked_viewport_pin(row) {
    self.viewport_pin = Some(self.track_pin(row.node, row.y, 0))
  }
}

///|
fn PageList::set_viewport_row_offset(self : PageList, row : Int32) -> Unit {
  if self.max_rows <= 0 {
    self.viewport = Active
    self.viewport_pin_row_offset = None
    return
  }
  let top = scrollback_clamp_int(row, 0, self.history.length())
  if top >= self.history.length() {
    self.viewport = Active
    self.viewport_pin_row_offset = None
  } else if top == 0 {
    self.viewport = Top
    self.viewport_pin_row_offset = None
  } else {
    let row = self.history[top]
    self.set_viewport_pin(row)
    self.viewport = Pin
    self.viewport_pin_row_offset = Some(top)
  }
}

///|
fn PageList::pin_is_active(self : PageList, pin : PageListPin) -> Bool {
  match self.row_source_for_pin(pin) {
    Some(Screen(_)) => true
    _ => false
  }
}

///|
fn PageList::fixup_viewport(self : PageList, removed : Int32) -> Unit {
  match self.viewport {
    Active => ()
    Pin =>
      match self.tracked_viewport_pin_index() {
        Some(index) =>
          if self.pin_is_active(self.tracked_pins[index]) {
            self.viewport = Active
            self.viewport_pin_row_offset = None
          } else {
            match self.viewport_pin_row_offset {
              Some(offset) =>
                if offset < removed {
                  self.viewport = Top
                  self.viewport_pin_row_offset = None
                } else {
                  self.viewport_pin_row_offset = Some(offset - removed)
                }
              None => ()
            }
          }
        None => {
          self.viewport = Active
          self.viewport_pin_row_offset = None
        }
      }
    Top =>
      // The viewport sits at the top of history; if history is now empty it
      // collapses back to the active screen. (Was: first node == active_node.)
      if self.history.is_empty() {
        self.viewport = Active
        self.viewport_pin_row_offset = None
      }
  }
}

///|
fn PageList::pin_row_offset(self : PageList, pin : PageListPin) -> Int32? {
  // A pin's absolute row offset: history rows precede the active screen, so a
  // history pin maps to its history index and an active pin to
  // history.length() + its screen row. Same mapping as
  // viewport_index_for_source; replaces the old backward node-list walk.
  match self.row_source_for_pin(pin) {
    Some(History(index)) => Some(index)
    Some(Screen(index)) => Some(self.history.length() + index)
    None => None
  }
}

///|
fn PageList::set_viewport_pin(self : PageList, row : PageListRow) -> Unit {
  self.reset_or_create_viewport_pin(row)
}

///|
pub fn PageList::point_from_point(
  self : PageList,
  grid : @grid.ScreenGridState,
  point : @point.Point,
  tag : @point.Tag,
) -> @point.Coordinate? {
  let x = point.coord().x()
  let x_idx = x.to_int()
  if x_idx < 0 || x_idx >= grid.cols.to_int() {
    return None
  }

  match self.row_source_for_point(grid, point) {
    Some(source) => self.point_from_source(grid, source, x, tag)
    None => None
  }
}

///|
pub fn PageList::cell_at_point(
  self : PageList,
  grid : @grid.ScreenGridState,
  point : @point.Point,
) -> @page.PageCellState? {
  let col_idx = point.coord().x().to_int()
  if col_idx < 0 || col_idx >= grid.cols.to_int() {
    return None
  }

  match self.row_source_for_point(grid, point) {
    Some(History(index)) => Some(self.history[index].cells[col_idx])
    Some(Screen(index)) => Some(grid.row_cells(index)[col_idx])
    None => None
  }
}

///|
fn PageList::visible_row_source(
  self : PageList,
  visible_rows : Int32,
  row_idx : Int32,
) -> PageListRowSource? {
  if row_idx < 0 || row_idx >= visible_rows {
    return None
  }

  let history_rows = self.history.length()
  let top_abs = self.viewport_row_offset()
  let display_row = top_abs + row_idx
  if display_row < history_rows {
    Some(History(display_row))
  } else {
    Some(Screen(display_row - history_rows))
  }
}

///|
fn PageList::row_source_for_point(
  self : PageList,
  grid : @grid.ScreenGridState,
  point : @point.Point,
) -> PageListRowSource? {
  let y = point.coord().y().reinterpret_as_int()
  match point {
    Active(_) => self.active_row_source(grid, y)
    Viewport(_) => self.visible_row_source(grid.rows.to_int(), y)
    Screen(_) => self.screen_row_source(grid, y)
    History(_) => self.history_row_source(y)
  }
}

///|
fn PageList::active_row_source(
  _self : PageList,
  grid : @grid.ScreenGridState,
  y : Int32,
) -> PageListRowSource? {
  if y < 0 || y >= grid.rows.to_int() {
    None
  } else {
    Some(Screen(y))
  }
}

///|
fn PageList::screen_row_source(
  self : PageList,
  grid : @grid.ScreenGridState,
  y : Int32,
) -> PageListRowSource? {
  if y < 0 {
    return None
  }

  let history_rows = self.history.length()
  if y < history_rows {
    Some(History(y))
  } else if y < history_rows + grid.rows.to_int() {
    Some(Screen(y - history_rows))
  } else {
    None
  }
}

///|
fn PageList::history_row_source(
  self : PageList,
  y : Int32,
) -> PageListRowSource? {
  if y < 0 || y >= self.history.length() {
    None
  } else {
    Some(History(y))
  }
}

///|
pub fn PageList::viewport_row_offset(self : PageList) -> Int32 {
  match self.viewport {
    Top => 0
    Active => self.history.length()
    Pin =>
      match self.viewport_pin_row_offset {
        Some(offset) => scrollback_clamp_int(offset, 0, self.history.length())
        None =>
          match self.tracked_viewport_pin_index() {
            Some(index) =>
              if !self.tracked_pins[index].garbage {
                match self.pin_row_offset(self.tracked_pins[index]) {
                  Some(row) => {
                    let offset = scrollback_clamp_int(
                      row,
                      0,
                      self.history.length(),
                    )
                    self.viewport_pin_row_offset = Some(offset)
                    offset
                  }
                  None => {
                    self.viewport = Active
                    self.history.length()
                  }
                }
              } else {
                self.viewport = Active
                self.history.length()
              }
            None => {
              self.viewport = Active
              self.history.length()
            }
          }
      }
  }
}

///|
fn PageList::shift_active_pins_top_region_up(
  self : PageList,
  bottom : Int32,
  count : Int32,
) -> Unit {
  let removed_count = min_int(count, bottom + 1)
  for index in 0..<self.tracked_pins.length() {
    if physical_equal(self.tracked_pins[index].node, self.active_node) &&
      !self.tracked_pins[index].garbage {
      let y = self.tracked_pins[index].y.to_int()
      if y <= bottom {
        if y >= count {
          self.tracked_pins[index].y = (y - count).to_uint16()
        } else if self.max_rows <= 0 && y < removed_count {
          self.mark_pin_garbage(index)
        }
      }
    }
  }
}

///|
fn PageList::shift_active_pins_down(self : PageList, count : Int32) -> Unit {
  let row_count = self.rows.to_int()
  let keep = row_count - count
  for index in 0..<self.tracked_pins.length() {
    if physical_equal(self.tracked_pins[index].node, self.active_node) &&
      !self.tracked_pins[index].garbage {
      let y = self.tracked_pins[index].y.to_int()
      if y >= keep {
        self.mark_pin_garbage(index)
      } else {
        self.tracked_pins[index].y = (y + count).to_uint16()
      }
    }
  }
}
