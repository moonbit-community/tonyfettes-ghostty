///|
#derive(Eq, Debug)
pub(all) enum ScreenEraseLineMode {
  Right
  Left
  Complete
}

///|
#derive(Eq, Debug)
pub(all) enum ScreenEraseDisplayMode {
  Below
  Above
  Complete
  ScrollComplete
}

///|
// A screen's rows are stored as two parallel arrays — `descs[i]` is row `i`'s
// descriptor and `cells[i]` is the `cols`-wide buffer of its cells — rather than
// a single `Array[GridLine]` of heap row objects.
//
// Why parallel arrays instead of one array of row values? The descriptor
// (`PageRowState`, an unboxed `Int`) and the cells (a `FixedArray` reference)
// have opposite update profiles. A row descriptor is rewritten on nearly every
// printed cell (`mark_dirty`, flag maintenance); keeping `descs` a flat scalar
// array makes that a plain int store with no refcount traffic. A full-screen
// scroll changes one private circular origin, so all three row arrays keep their
// physical slots; partial-height shifts move only their affected rows. This
// follows Zig's cheap scalar `Row` rotation without reintroducing the per-row
// heap object the old `GridLine` wrapper allocated and dropped on every scroll.
//
// (The cells stay per-row `FixedArray`s rather than one flat buffer because a
// row scrolled into history is handed off by reference, zero-copy; a contiguous
// flat buffer would force a copy there. Fusing `descs`/`cells` into one flat
// value grid is the follow-on `#valtype PageCellState` change.)

///|
fn make_row_cells(cols : Int32) -> FixedArray[PageCellState] {
  // Allocate the row's cells in one shot. `FixedArray::make` fills every slot
  // with a copy of the (immutable value) blank cell — a single allocation,
  // versus a `push` loop that reallocs and ref-blits the growing buffer
  // ~log2(cols) times.
  FixedArray::make(cols, default_page_cell_state)
}

///|
/// Readonly outside this package because logical row order is represented by
/// the private circular `row_origin`. `PageList` still shares the immutable
/// array handles, but it constructs a view through `from_shared_storage` and
/// accesses logical rows through grid methods instead of assuming physical
/// index zero is the visible top.
struct ScreenGridState {
  rows : CellCountInt
  cols : CellCountInt
  // Parallel per-row arrays: `descs[i]` and `cells[i]` are row `i`'s descriptor
  // and cell buffer. See the comment above for why they are split.
  descs : FixedArray[PageRowState]
  cells : FixedArray[FixedArray[PageCellState]]
  // Per-row hyperlink ids, parallel to `cells`. `link_ids[i]` is `None` for the
  // overwhelmingly common link-free row (no allocation, the hot path), otherwise
  // a `cols`-wide array whose `[col]` is the cell's `HyperlinkId`. Only meaningful
  // where the cell's `has_hyperlink()` presence bit is set; entries under a
  // link-free cell are dead and never read. The id is stored out-of-cell so the
  // cell fits a `u64`; this side array travels with `cells` through every
  // scroll/blit/shift so a cell keeps its link as its row moves.
  link_ids : FixedArray[FixedArray[HyperlinkId]?]
  // Free list of `cols`-wide cell arrays harvested from rows evicted out of
  // scrollback, reused in place as the blank rows scrolled in at the bottom.
  // At a full scrollback buffer this makes a line feed allocation-free: the row
  // evicted from history becomes the new blank row instead of being GC'd while
  // a fresh 80-cell row is allocated. Bounded to the screen height.
  cell_pool : Array[FixedArray[PageCellState]]
  // The style intern table shared with the owning `PageList` (and thus with every
  // other grid view and scrollback row of the same screen). Cells store a
  // `StyleId` into this table rather than an inline style; writes intern here and
  // reads resolve here. A standalone grid (tests, fresh screen) owns its own
  // table; grids that share rows with a `PageList` must share its table, or a
  // cell's id would resolve against the wrong table after a scroll/resize.
  style_table : StyleTable
  // The hyperlink intern table, shared the same way as `style_table`: cells store
  // a `HyperlinkId` into it (0 = no link), writes intern here, the rare full-link
  // read resolves here. See `HyperlinkTable`.
  hyperlink_table : HyperlinkTable
  // The grapheme intern table, shared the same way: cells store a `GraphemeId`
  // (0 = no combining marks), the append path interns here, and text emission
  // resolves the marks here. See `GraphemeTable`.
  grapheme_table : GraphemeTable
  // Physical slot for logical row zero. Keeping this on the persistent grid
  // object makes a full-screen row relocation a scalar update; all three
  // parallel arrays map through the same value and therefore stay paired.
  mut row_origin : Int32
  // Whether any row on the active grid may contain a trailing `SpacerHead`
  // cell. False for all non-wide/unwrapped screens, letting full-width scrolls
  // skip dereferencing every surviving row's cell array.
  mut has_spacer_head : Bool
  // Whether every row in `descs` already has `dirty == true`, `wrap == false`,
  // and `wrap_continuation == false`. True after a whole-screen scroll and
  // preserved by prints and blank-row fills, letting subsequent whole-screen
  // scrolls skip the per-row `descs` sweep completely.
  mut all_rows_dirty_unwrapped : Bool
}

///|
pub fn ScreenGridState::rows(self : ScreenGridState) -> CellCountInt {
  self.rows
}

///|
pub fn ScreenGridState::cols(self : ScreenGridState) -> CellCountInt {
  self.cols
}

///|
pub fn ScreenGridState::style_table(self : ScreenGridState) -> StyleTable {
  self.style_table
}

///|
pub fn ScreenGridState::hyperlink_table(
  self : ScreenGridState,
) -> HyperlinkTable {
  self.hyperlink_table
}

///|
pub fn ScreenGridState::grapheme_table(self : ScreenGridState) -> GraphemeTable {
  self.grapheme_table
}

///|
pub fn ScreenGridState::cell(
  self : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> PageCellState? {
  let row_idx = row.to_int()
  let col_idx = col.to_int()
  if row_idx < 0 ||
    row_idx >= self.rows.to_int() ||
    col_idx < 0 ||
    col_idx >= self.cols.to_int() {
    None
  } else {
    Some(self.row_cells(row_idx)[col_idx])
  }
}

///|
pub fn ScreenGridState::cell_hyperlink(
  self : ScreenGridState,
  row : CellCountInt,
  col : CellCountInt,
) -> CellHyperlink? {
  let row_idx = row.to_int()
  let col_idx = col.to_int()
  if row_idx < 0 ||
    row_idx >= self.rows.to_int() ||
    col_idx < 0 ||
    col_idx >= self.cols.to_int() {
    return None
  }
  if self.row_cells(row_idx)[col_idx].has_hyperlink() {
    self.hyperlink_table.get(self.link_id_at(row_idx, col_idx))
  } else {
    None
  }
}

///|
/// Standalone grid that mints its own intern tables. Production paths that must
/// share tables with a `PageList` use `new_with_table` instead.
pub fn ScreenGridState::new(
  rows : CellCountInt,
  cols : CellCountInt,
) -> ScreenGridState {
  ScreenGridState::new_with_table(
    rows,
    cols,
    StyleTable::new(),
    HyperlinkTable::new(),
    GraphemeTable::new(),
  )
}

///|
fn ScreenGridState::new_with_table(
  rows : CellCountInt,
  cols : CellCountInt,
  style_table : StyleTable,
  hyperlink_table : HyperlinkTable,
  grapheme_table : GraphemeTable,
) -> ScreenGridState {
  let actual_rows = screen_dimension(rows)
  let actual_cols = screen_dimension(cols)
  let descs : FixedArray[PageRowState] = FixedArray::makei(
    actual_rows.to_int(),
    _ => PageRowState::new(),
  )
  let cells : FixedArray[FixedArray[PageCellState]] = FixedArray::makei(
    actual_rows.to_int(),
    _ => make_row_cells(actual_cols.to_int()),
  )
  ScreenGridState::from_shared_storage(
    actual_rows,
    actual_cols,
    descs,
    cells,
    FixedArray::make(actual_rows.to_int(), None),
    style_table,
    hyperlink_table,
    grapheme_table,
  )
}

///|
/// Construct the persistent grid that shares one `PageListPage`'s parallel row
/// arrays and intern tables. The incoming arrays are normalized: physical slot
/// zero is logical row zero. Each row buffer must contain at least `cols`
/// cells; extra backing cells are outside the logical grid. Zero columns are
/// allowed when constructing shared storage.
fn ScreenGridState::from_shared_storage(
  rows : CellCountInt,
  cols : CellCountInt,
  descs : FixedArray[PageRowState],
  cells : FixedArray[FixedArray[PageCellState]],
  link_ids : FixedArray[FixedArray[HyperlinkId]?],
  style_table : StyleTable,
  hyperlink_table : HyperlinkTable,
  grapheme_table : GraphemeTable,
) -> ScreenGridState {
  let mut has_spacer_head = false
  let last_col = cols.to_int() - 1
  if last_col >= 0 {
    for row_idx in 0..<cells.length() {
      let row_cells = cells[row_idx]
      if last_col < row_cells.length() &&
        row_cells[last_col].wide() is SpacerHead {
        has_spacer_head = true
        break
      }
    }
  }
  {
    rows,
    cols,
    descs,
    cells,
    link_ids,
    cell_pool: [],
    style_table,
    hyperlink_table,
    grapheme_table,
    row_origin: 0,
    has_spacer_head,
    all_rows_dirty_unwrapped: false,
  }
}

///|
/// Map a logical screen row to its physical slot. Both inputs are already
/// bounded by grid operations, so one subtraction is enough and avoids `%` on
/// every row access.
#inline
fn ScreenGridState::physical_row(
  self : ScreenGridState,
  row_idx : Int32,
) -> Int32 {
  let physical = self.row_origin + row_idx
  if physical >= self.rows.to_int() {
    physical - self.rows.to_int()
  } else {
    physical
  }
}

///|
/// Return the descriptor for a known in-range logical row.
#inline
fn ScreenGridState::row_state(
  self : ScreenGridState,
  row_idx : Int32,
) -> PageRowState {
  self.descs[self.physical_row(row_idx)]
}

///|
/// Store the descriptor for a known in-range logical row.
#inline
fn ScreenGridState::set_row_state(
  self : ScreenGridState,
  row_idx : Int32,
  desc : PageRowState,
) -> Unit {
  self.descs[self.physical_row(row_idx)] = desc
  if !desc.dirty() || desc.wrap() || desc.wrap_continuation() {
    self.all_rows_dirty_unwrapped = false
  }
}

///|
/// Return the cell buffer for a known in-range logical row.
#inline
fn ScreenGridState::row_cells(
  self : ScreenGridState,
  row_idx : Int32,
) -> FixedArray[PageCellState] {
  self.cells[self.physical_row(row_idx)]
}

///|
/// Return the optional hyperlink-id buffer for a known in-range logical row.
#inline
fn ScreenGridState::row_link_ids(
  self : ScreenGridState,
  row_idx : Int32,
) -> FixedArray[HyperlinkId]? {
  self.link_ids[self.physical_row(row_idx)]
}

///|
/// Store the optional hyperlink-id buffer for a known in-range logical row.
#inline
fn ScreenGridState::set_row_link_ids(
  self : ScreenGridState,
  row_idx : Int32,
  link_ids : FixedArray[HyperlinkId]?,
) -> Unit {
  self.link_ids[self.physical_row(row_idx)] = link_ids
}

///|
/// Replace all three storage components for one known in-range logical row.
/// `PageList` uses this while rebuilding a normalized grid from resized or
/// reflowed rows.
fn ScreenGridState::replace_row(
  self : ScreenGridState,
  row_idx : Int32,
  desc : PageRowState,
  cells : FixedArray[PageCellState],
  link_ids : FixedArray[HyperlinkId]?,
) -> Unit {
  let physical = self.physical_row(row_idx)
  self.descs[physical] = desc
  self.cells[physical] = cells
  self.link_ids[physical] = link_ids
  if !desc.dirty() || desc.wrap() || desc.wrap_continuation() {
    self.all_rows_dirty_unwrapped = false
  }
  let last_col = self.cols.to_int() - 1
  if last_col >= 0 &&
    last_col < cells.length() &&
    cells[last_col].wide() is SpacerHead {
    self.has_spacer_head = true
  }
}

///|
/// Read the `HyperlinkId` stored for the cell at `(row_idx, col_idx)`. Returns
/// `no_hyperlink_id` when the row has no link array (the common case). Callers
/// should gate on the cell's `has_hyperlink()` presence bit; a non-none result
/// here always coincides with that bit being set, but the converse read of a
/// dead slot is harmless.
fn ScreenGridState::link_id_at(
  self : ScreenGridState,
  row_idx : Int32,
  col_idx : Int32,
) -> HyperlinkId {
  match self.row_link_ids(row_idx) {
    Some(row) => row[col_idx]
    None => no_hyperlink_id
  }
}

///|
/// Store `id` for the cell at `(row_idx, col_idx)`, allocating the row's link
/// array on first use. Only called when `id` is a real link; the caller also sets
/// the cell's `has_hyperlink()` presence bit.
fn ScreenGridState::set_link_id(
  self : ScreenGridState,
  row_idx : Int32,
  col_idx : Int32,
  id : HyperlinkId,
) -> Unit {
  let row = match self.row_link_ids(row_idx) {
    Some(row) => row
    None => {
      let row = FixedArray::make(self.cols.to_int(), no_hyperlink_id)
      self.set_row_link_ids(row_idx, Some(row))
      row
    }
  }
  row[col_idx] = id
}

///|
/// Offer a `cols`-wide cell array (from a row evicted out of scrollback) to the
/// blank-row free list. Wrong-width arrays (e.g. across a resize) and overflow
/// past the screen height are dropped to GC rather than pooled.
fn ScreenGridState::recycle_row_cells(
  self : ScreenGridState,
  cells : FixedArray[PageCellState],
) -> Unit {
  if cells.length() == self.cols.to_int() &&
    self.cell_pool.length() < self.rows.to_int() {
    self.cell_pool.push(cells)
  }
}

///|
/// Fill row `row_idx`'s slot with a blank full-width line for a scroll, writing
/// the `descs[row_idx]`/`cells[row_idx]` slots directly — no intermediate row
/// object or tuple is allocated. The new blank row is marked dirty.
/// Reuses a recycled cell array (resetting every cell in place) when one is
/// pooled, otherwise allocates a fresh one. Always a
/// *distinct* cell buffer from any active row — the moved rows above may
/// transiently alias their source slot, and a distinct buffer breaks that alias
/// instead of clearing a shared line in place.
fn ScreenGridState::set_blank_row(
  self : ScreenGridState,
  row_idx : Int32,
  style : CellStyle,
) -> Unit {
  self.set_blank_row_physical(self.physical_row(row_idx), style)
}

///|
fn ScreenGridState::set_blank_row_physical(
  self : ScreenGridState,
  physical : Int32,
  style : CellStyle,
) -> Unit {
  let is_default_bg = style.bg_color().is_default()
  let cells = if self.cell_pool.length() > 0 {
    // The length check proves the unchecked pop is valid and avoids allocating
    // and dropping an `Option[FixedArray[PageCellState]]` for every pooled
    // blank row on the native backend.
    let cells = self.cell_pool.unsafe_pop()
    // A blank cell is an immutable packed value, so compute it once before
    // refilling the pooled buffer. Colored erase still interns the same
    // background-only style, but now does so once per row rather than once
    // per cell.
    let cell = if is_default_bg {
      default_page_cell_state
    } else {
      blank_cell(style, self.style_table)
    }
    cells.fill(cell)
    cells
  } else if is_default_bg {
    FixedArray::make(self.cols.to_int(), default_page_cell_state)
  } else {
    make_blank_row_cells(self.cols.to_int(), style, self.style_table)
  }
  // A blank row carries no hyperlinks; replacing the three logical components
  // together keeps their physical slot paired across origin wrap.
  self.descs[physical] = PageRowState::blank_dirty(styled=!is_default_bg)
  self.cells[physical] = cells
  self.link_ids[physical] = None
}

///|
pub fn ScreenGridState::row(
  self : ScreenGridState,
  row : CellCountInt,
) -> PageRowState? {
  let idx = row.to_int()
  if idx < 0 || idx >= self.rows.to_int() {
    None
  } else {
    Some(self.row_state(idx))
  }
}

///|
/// Set the semantic-prompt tag on a row by index, bounds-checked. `PageRowState`
/// is a value type, so callers cannot mutate the descriptor returned by `row`
/// in place — they go through here to write the `descs[idx]` slot.
pub fn ScreenGridState::set_row_semantic_prompt(
  self : ScreenGridState,
  row : CellCountInt,
  prompt : RowSemanticPrompt,
) -> Unit {
  let idx = row.to_int()
  if idx >= 0 && idx < self.rows.to_int() {
    self.set_row_state(idx, self.row_state(idx).with_semantic_prompt(prompt))
  }
}

///|
#inline
fn ScreenGridState::intern_style_fast(
  self : ScreenGridState,
  style : CellStyle,
) -> StyleId {
  if style.is_default() {
    default_style_id
  } else {
    self.style_table.intern(style)
  }
}

///|
pub fn ScreenGridState::print(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
  width : Int32,
  style : CellStyle,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  row_prompt : RowSemanticPrompt,
  hyperlink : CellHyperlink?,
  wraparound : Bool,
  insert_mode : Bool,
) -> Unit {
  if width <= 0 {
    return
  }

  // Fast lane for single narrow characters without hyperlinks, insert mode, or
  // pending wrap (the common case for short lines like `x\n` in scroll logs).
  if width == 1 && hyperlink is None && !insert_mode && !cursor.pending_wrap {
    let col_idx = cursor.x.to_int()
    let right_limit = if cursor.x > cursor.right_margin {
      self.cols.to_int()
    } else {
      cursor.right_margin.to_int() + 1
    }
    let physical_row = self.physical_row(cursor.y.to_int())
    let row_cells = self.cells[physical_row]
    let style_id = self.intern_style_fast(style)
    let has_styled = !style_id.is_default()
    let special_mask = if has_styled {
      CellOverwriteSpecialMaskNoStyle
    } else {
      CellOverwriteSpecialMask
    }
    if !row_cells[col_idx].has_overwrite_special(special_mask) {
      row_cells[col_idx] = PageCellState::new(
        codepoint~,
        style_id~,
        wide=Narrow,
        protected_flag~,
        hyperlink_present=false,
        semantic_content~,
      )
      self.descs[physical_row] = self.descs[physical_row].record_print_write(
        styled=has_styled,
        hyperlink=false,
        row_prompt~,
      )
      if col_idx == right_limit - 1 {
        cursor.pending_wrap = true
      } else {
        cursor.x = (col_idx + 1).to_uint16()
      }
      return
    }
  }

  let link_id = if hyperlink is Some(_) {
    self.hyperlink_table.intern(hyperlink)
  } else {
    no_hyperlink_id
  }
  let has_link = !link_id.is_none()
  let style_id = self.intern_style_fast(style)
  let has_styled = !style_id.is_default()
  self.print_with_ids(
    cursor, codepoint, width, style, style_id, has_styled, protected_flag, semantic_content,
    row_prompt, link_id, has_link, wraparound, insert_mode,
  )
}

///|
/// Print a contiguous slice of codepoints with uniform terminal state,
/// hoisting style/hyperlink interning and row descriptor updates out of the
/// per-character inner loop. Returns the last printed non-zero-width codepoint
/// (or `0U` when none were printed) so the caller can update `previous_char`.
pub fn ScreenGridState::print_slice(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoints : ArrayView[UInt32],
  style : CellStyle,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  row_prompt : RowSemanticPrompt,
  hyperlink : CellHyperlink?,
  wraparound : Bool,
  insert_mode : Bool,
) -> UInt32 {
  let len = codepoints.length()
  if len == 0 {
    return 0U
  }

  let link_id = if hyperlink is Some(_) {
    self.hyperlink_table.intern(hyperlink)
  } else {
    no_hyperlink_id
  }
  let has_link = !link_id.is_none()
  let style_id = self.intern_style_fast(style)
  let has_styled = !style_id.is_default()
  let narrow_base = PageCellState::new(
    style_id~,
    wide=Narrow,
    protected_flag~,
    hyperlink_present=has_link,
    semantic_content~,
  )
  let wide_base = PageCellState::new(
    style_id~,
    wide=Wide,
    protected_flag~,
    hyperlink_present=has_link,
    semantic_content~,
  )
  let spacer_tail_cell = PageCellState::new(
    style_id~,
    wide=SpacerTail,
    protected_flag~,
    hyperlink_present=has_link,
    semantic_content~,
  )
  let special_mask = if has_styled {
    CellOverwriteSpecialMaskNoStyle
  } else {
    CellOverwriteSpecialMask
  }

  let mut idx = 0
  let mut last_printed : UInt32 = 0U
  while idx < len {
    if !insert_mode && !has_link && !cursor.pending_wrap {
      let right_limit = if cursor.x > cursor.right_margin {
        self.cols.to_int()
      } else {
        cursor.right_margin.to_int() + 1
      }
      let cp0 = codepoints[idx]
      if cp0 != 0U && cp0 < 0x300U {
        let row_idx = cursor.y.to_int()
        let physical_row = self.physical_row(row_idx)
        let row_cells = self.cells[physical_row]
        let start_col = cursor.x.to_int()
        let mut col = start_col
        let last_col = right_limit - 1
        let mut hit_wrap = false
        while idx < len {
          let cp = codepoints[idx]
          if cp == 0U || cp >= 0x300U {
            break
          }
          if row_cells[col].has_overwrite_special(special_mask) {
            break
          }
          row_cells[col] = PageCellState::with_base_codepoint(narrow_base, cp)
          idx += 1
          if col == last_col {
            hit_wrap = true
            break
          }
          col += 1
        }
        if hit_wrap || col > start_col {
          last_printed = codepoints[idx - 1]
          self.descs[physical_row] = self.descs[physical_row].record_print_write(
            styled=has_styled,
            hyperlink=false,
            row_prompt~,
          )
          if hit_wrap {
            cursor.x = last_col.to_uint16()
            cursor.pending_wrap = true
          } else {
            cursor.x = col.to_uint16()
          }
          continue
        }
      } else if cp0 >= 0x4E00U &&
        cp0 <= 0xA4C6U &&
        right_limit - cursor.left_margin.to_int() > 1 {
        let row_idx = cursor.y.to_int()
        let physical_row = self.physical_row(row_idx)
        let row_cells = self.cells[physical_row]
        let start_col = cursor.x.to_int()
        let mut col = start_col
        let last_col = right_limit - 1
        let mut hit_wrap = false
        while idx < len && col < last_col {
          let cp = codepoints[idx]
          if cp < 0x4E00U || cp > 0xA4C6U {
            break
          }
          if row_cells[col].has_overwrite_special(special_mask) ||
            row_cells[col + 1].has_overwrite_special(special_mask) {
            break
          }
          row_cells[col] = PageCellState::with_base_codepoint(wide_base, cp)
          row_cells[col + 1] = spacer_tail_cell
          idx += 1
          if col + 1 == last_col {
            hit_wrap = true
            break
          }
          col += 2
        }
        if hit_wrap || col > start_col {
          last_printed = codepoints[idx - 1]
          self.descs[physical_row] = self.descs[physical_row].record_print_write(
            styled=has_styled,
            hyperlink=false,
            row_prompt~,
          )
          if hit_wrap {
            cursor.x = last_col.to_uint16()
            cursor.pending_wrap = true
          } else {
            cursor.x = col.to_uint16()
          }
          continue
        }
      }
    }

    let cp = codepoints[idx]
    idx += 1
    let width = if cp < 0x300U {
      if cp == 0U {
        0
      } else {
        1
      }
    } else {
      @wcwidth.codepoint_width(cp)
    }
    if width <= 0 || (cp >= 0x1F3FBU && @wcwidth.is_emoji_modifier(cp)) {
      self.append_grapheme(cursor, cp)
      continue
    }
    self.print_with_ids(
      cursor, cp, width, style, style_id, has_styled, protected_flag, semantic_content,
      row_prompt, link_id, has_link, wraparound, insert_mode,
    )
    last_printed = cp
  }
  last_printed
}

///|
fn ScreenGridState::print_with_ids(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
  width : Int32,
  style : CellStyle,
  style_id : StyleId,
  has_styled : Bool,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  row_prompt : RowSemanticPrompt,
  link_id : HyperlinkId,
  has_link : Bool,
  wraparound : Bool,
  insert_mode : Bool,
) -> Unit {
  let right_limit = if cursor.x > cursor.right_margin {
    self.cols.to_int()
  } else {
    cursor.right_margin.to_int() + 1
  }

  if cursor.pending_wrap && wraparound {
    self.print_wrap(cursor, style, semantic_content)
  }

  if insert_mode && cursor.x.to_int() + width < self.cols.to_int() {
    self.insert_blanks(cursor, style, width.to_uint16())
  }

  match width {
    1 =>
      self.print_cell_with_ids(
        cursor,
        codepoint,
        Narrow,
        style,
        style_id,
        has_styled,
        protected_flag,
        semantic_content,
        row_prompt,
        link_id,
        has_link,
      )
    2 =>
      if right_limit - cursor.left_margin.to_int() > 1 {
        if cursor.x.to_int() == right_limit - 1 {
          if !wraparound {
            return
          }

          if right_limit == self.cols.to_int() {
            let cy = cursor.y.to_int()
            self.set_row_state(cy, self.row_state(cy).with_wrap(true))
            self.print_cell_with_ids(
              cursor,
              0U,
              SpacerHead,
              style,
              style_id,
              has_styled,
              protected_flag,
              semantic_content,
              row_prompt,
              link_id,
              has_link,
            )
          } else {
            self.print_cell_with_ids(
              cursor,
              0U,
              Narrow,
              style,
              style_id,
              has_styled,
              protected_flag,
              semantic_content,
              row_prompt,
              link_id,
              has_link,
            )
          }
          self.print_wrap(cursor, style, semantic_content)
        }

        self.print_wide_cells_with_ids(
          cursor, codepoint, style, style_id, has_styled, protected_flag, semantic_content,
          row_prompt, link_id, has_link,
        )
      } else {
        self.print_cell_with_ids(
          cursor,
          0U,
          Narrow,
          style,
          style_id,
          has_styled,
          protected_flag,
          semantic_content,
          row_prompt,
          link_id,
          has_link,
        )
      }
    _ => return
  }

  if cursor.x.to_int() == right_limit - 1 {
    cursor.pending_wrap = true
    return
  }

  cursor.x = cursor.x + 1
}

///|
pub fn ScreenGridState::print_repeat(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
  width : Int32,
  style : CellStyle,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  row_prompt : RowSemanticPrompt,
  hyperlink : CellHyperlink?,
  wraparound : Bool,
  insert_mode : Bool,
  count_req : UInt16,
) -> Unit {
  let count = repeat_count(count_req)
  for _ in 0..<count {
    self.print(
      cursor, codepoint, width, style, protected_flag, semantic_content, row_prompt,
      hyperlink, wraparound, insert_mode,
    )
  }
}

///|
// Combine a zero-width codepoint onto the preceding logical cell.
// When cursor.pending_wrap is set the last-printed cell is at cursor.x;
// otherwise it is at cursor.x - 1. Skips SpacerTail to find the Wide base.
// Silently discards the codepoint when there is no preceding cell on this row.
pub fn ScreenGridState::append_grapheme(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
) -> Unit {
  let row_idx = cursor.y.to_int()
  if row_idx < 0 || row_idx >= self.descs.length() {
    return
  }
  let prev_x = if cursor.pending_wrap {
    cursor.x.to_int()
  } else if cursor.x.to_int() > 0 {
    cursor.x.to_int() - 1
  } else {
    return
  }
  if prev_x >= self.cols.to_int() {
    return
  }
  let row_cells = self.row_cells(row_idx)
  // Resolve SpacerTail → Wide base cell one column to the left.
  let target_x = if prev_x > 0 && row_cells[prev_x].wide() == SpacerTail {
    prev_x - 1
  } else {
    prev_x
  }
  let cell = row_cells[target_x]
  if cell.has_text() {
    // Variation selectors retroactively request emoji (U+FE0F → wide) or text
    // (U+FE0E → narrow) presentation for the base cluster. We don't re-width a
    // cell that's already been placed, so keep a selector only when it agrees
    // with the base's current width; otherwise the emitted grapheme would be
    // wider/narrower than its grid cell and overlap neighbours on a formatter
    // round-trip. (Full VS-driven re-width is part of the deferred
    // grapheme-width work.)
    let base_is_wide = cell.wide() == Wide
    if (codepoint == 0xFE0FU && !base_is_wide) ||
      (codepoint == 0xFE0EU && base_is_wide) {
      return
    }
    row_cells[target_x] = cell.with_grapheme_id(
      self.grapheme_table.append(cell.grapheme_id(), codepoint),
    )
    self.set_row_state(
      row_idx,
      self.row_state(row_idx).with_grapheme(true).with_dirty(true),
    )
  }
}

///|
pub fn ScreenGridState::insert_blanks(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  count : UInt16,
) -> Unit {
  cursor.pending_wrap = false
  if count == 0 {
    return
  }

  let x = cursor.x.to_int()
  let left = cursor.left_margin.to_int()
  let right = cursor.right_margin.to_int()
  if x < left || x > right {
    return
  }

  let row_idx = cursor.y.to_int()
  let blank_style = style
  let row_cells = self.row_cells(row_idx)
  let cell = row_cells[x]
  if cell.wide() == SpacerTail && x > 0 {
    self.clear_row_range(row_idx, x - 1, x + 1, blank_style, false)
  }

  let rem = right - x + 1
  let right_cell = row_cells[right]
  if right_cell.wide() == Wide && right + 1 < self.cols.to_int() {
    self.clear_row_range(row_idx, right, right + 2, blank_style, false)
  }

  let adjusted_count = min_int(count.to_int(), rem)
  let scroll_amount = rem - adjusted_count
  if scroll_amount > 0 {
    let end_col = x + scroll_amount - 1
    let end_cell = row_cells[end_col]
    if end_cell.wide() == Wide && end_col + 1 < self.cols.to_int() {
      self.clear_row_range(row_idx, end_col, end_col + 2, blank_style, false)
    }

    let mut col = end_col
    while col >= x {
      self.move_cell_in_row(row_idx, col + adjusted_count, col)
      if col == x {
        break
      }
      col -= 1
    }
  }

  self.clear_row_range(row_idx, x, x + adjusted_count, blank_style, false)
  self.cursor_mark_dirty(cursor)
}

///|
pub fn ScreenGridState::delete_chars(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  count_req : UInt16,
) -> Unit {
  if count_req == 0 {
    return
  }

  let x = cursor.x.to_int()
  let left = cursor.left_margin.to_int()
  let right = cursor.right_margin.to_int()
  if x < left || x > right {
    return
  }

  let row_idx = cursor.y.to_int()
  let count = min_int(count_req.to_int(), right - x + 1)
  self.split_cell_boundary(row_idx, x, style)
  self.split_cell_boundary(row_idx, x + count, style)
  self.split_cell_boundary(row_idx, right + 1, style)

  let rem = right - x + 1
  let scroll_amount = rem - count
  if scroll_amount > 0 {
    let mut col = x
    let last = x + scroll_amount - 1
    while col <= last {
      self.move_cell_in_row(row_idx, col, col + count)
      col += 1
    }
  }

  self.clear_row_range(row_idx, x + scroll_amount, x + rem, style, false)
  self.cursor_reset_wrap(cursor, style)
  self.cursor_mark_dirty(cursor)
}

///|
pub fn ScreenGridState::erase_chars(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  protected_mode : @vt.ProtectedMode,
  count_req : UInt16,
) -> Unit {
  let x = cursor.x.to_int()
  let remaining = self.cols.to_int() - x
  let requested = max_int(count_req.to_int(), 1)
  let mut count = min_int(remaining, requested)
  if count != remaining {
    let last_col = x + count - 1
    let last = self.row_cells(cursor.y.to_int())[last_col]
    if last.wide() == Wide {
      count += 1
    }
  }

  self.split_cell_boundary(cursor.y.to_int(), x, style)
  self.split_cell_boundary(cursor.y.to_int(), x + count, style)
  self.cursor_reset_wrap(cursor, style)
  self.cursor_mark_dirty(cursor)

  let respect_protected = protected_mode == Iso
  self.clear_row_range(
    cursor.y.to_int(),
    x,
    x + count,
    style,
    respect_protected,
  )
}

///|
pub fn ScreenGridState::erase_line(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  mode : ScreenEraseLineMode,
  protected_mode : @vt.ProtectedMode,
  protected_req : Bool,
) -> Unit {
  let row_idx = cursor.y.to_int()
  let x = cursor.x.to_int()
  let start = 0
  let end_ = self.cols.to_int()
  let row_cells = self.row_cells(row_idx)
  let (actual_start, actual_end) = match mode {
    Right => {
      self.cursor_reset_wrap(cursor, style)
      (if x > 0 && row_cells[x].wide() == SpacerTail { x - 1 } else { x }, end_)
    }
    Left => (start, if row_cells[x].wide() == Wide { x + 2 } else { x + 1 })
    Complete => (start, end_)
  }

  cursor.pending_wrap = false
  self.cursor_mark_dirty(cursor)
  let respect_protected = protected_mode == Iso || protected_req
  self.clear_row_range(
    row_idx, actual_start, actual_end, style, respect_protected,
  )
}

///|
pub fn ScreenGridState::erase_display(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  mode : ScreenEraseDisplayMode,
  protected_mode : @vt.ProtectedMode,
  protected_req : Bool,
) -> Unit {
  let respect_protected = protected_mode == Iso || protected_req
  match mode {
    ScrollComplete =>
      self.erase_display(cursor, style, Complete, protected_mode, protected_req)
    Complete => {
      self.clear_rows(0, self.rows.to_int(), style, respect_protected)
      cursor.pending_wrap = false
    }
    Below => {
      self.erase_line(cursor, style, Right, protected_mode, protected_req)
      if cursor.y.to_int() + 1 < self.rows.to_int() {
        self.clear_rows(
          cursor.y.to_int() + 1,
          self.rows.to_int(),
          style,
          respect_protected,
        )
      }
    }
    Above => {
      self.erase_line(cursor, style, Left, protected_mode, protected_req)
      if cursor.y.to_int() > 0 {
        self.clear_rows(0, cursor.y.to_int(), style, respect_protected)
      }
    }
  }
}

///|
pub fn ScreenGridState::insert_lines(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  count : UInt16,
) -> Unit {
  if count == 0 {
    return
  }

  let x = cursor.x.to_int()
  let y = cursor.y.to_int()
  let top = cursor.top_margin.to_int()
  let bottom = cursor.bottom_margin.to_int()
  let left = cursor.left_margin.to_int()
  let right = cursor.right_margin.to_int()
  if y < top || y > bottom || x < left || x > right {
    return
  }

  let start_y = y
  self.shift_region_down(start_y, bottom, left, right, count.to_int(), style)
  cursor.x = cursor.left_margin
  cursor.pending_wrap = false
}

///|
pub fn ScreenGridState::delete_lines(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  count : UInt16,
) -> Unit {
  if count == 0 {
    return
  }

  let x = cursor.x.to_int()
  let y = cursor.y.to_int()
  let top = cursor.top_margin.to_int()
  let bottom = cursor.bottom_margin.to_int()
  let left = cursor.left_margin.to_int()
  let right = cursor.right_margin.to_int()
  if y < top || y > bottom || x < left || x > right {
    return
  }

  let start_y = y
  self.shift_region_up(start_y, bottom, left, right, count.to_int(), style)
  cursor.x = cursor.left_margin
  cursor.pending_wrap = false
}

///|
pub fn ScreenGridState::scroll_down(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  count : UInt16,
) -> Unit {
  let old_x = cursor.x
  let old_y = cursor.y
  let old_wrap = cursor.pending_wrap
  cursor.x = cursor.left_margin
  cursor.y = cursor.top_margin
  self.insert_lines(cursor, style, count)
  cursor.x = old_x
  cursor.y = old_y
  cursor.pending_wrap = old_wrap
}

///|
pub fn ScreenGridState::scroll_up(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  count : UInt16,
) -> Unit {
  let old_x = cursor.x
  let old_y = cursor.y
  let old_wrap = cursor.pending_wrap
  cursor.x = cursor.left_margin
  cursor.y = cursor.top_margin
  self.delete_lines(cursor, style, count)
  cursor.x = old_x
  cursor.y = old_y
  cursor.pending_wrap = old_wrap
}

///|
pub fn ScreenGridState::decaln(
  self : ScreenGridState,
  style : CellStyle,
) -> Unit {
  let mut row_idx = 0
  while row_idx < self.rows.to_int() {
    self.clear_full_row(row_idx, CellStyle::new(), false)
    let mut col_idx = 0
    while col_idx < self.cols.to_int() {
      self.write_cell(
        row_idx,
        col_idx,
        0x45U,
        Narrow,
        style,
        false,
        Output,
        None,
      )
      col_idx += 1
    }
    // Every cell in the row was written with `style`, so the row is styled
    // exactly when `style` is non-default. `write_cell` does not maintain row
    // flags, so set it here — otherwise a styled DECALN row scrolled into
    // scrollback would report `styled == false`, since the harvest path trusts
    // the live descriptor flag instead of rescanning the cells.
    self.set_row_state(
      row_idx,
      self.row_state(row_idx).with_styled(!style.is_default()).with_dirty(true),
    )
    row_idx += 1
  }
}

///|
pub fn ScreenGridState::full_reset(self : ScreenGridState) -> Unit {
  let mut row_idx = 0
  while row_idx < self.rows.to_int() {
    self.clear_full_row(row_idx, CellStyle::new(), false)
    self.set_row_state(row_idx, self.row_state(row_idx).with_dirty(false))
    row_idx += 1
  }
  // Every physical slot is now an equivalent blank row, so resetting the
  // origin restores normalized storage without moving any references.
  self.row_origin = 0
  self.has_spacer_head = false
}

///|
fn ScreenGridState::print_cell_with_ids(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
  wide : PageCellWide,
  style : CellStyle,
  style_id : StyleId,
  has_styled : Bool,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  row_prompt : RowSemanticPrompt,
  link_id : HyperlinkId,
  has_link : Bool,
) -> Unit {
  let row_idx = cursor.y.to_int()
  let col_idx = cursor.x.to_int()
  // Keep the physical row scalar across the fused print path. Calling the
  // public row-buffer accessor here would return a reference-bearing array and
  // add one incref/decref per printed cell.
  let physical_row = self.physical_row(row_idx)
  let current = self.cells[physical_row][col_idx]
  // Only an existing Wide or SpacerTail cell needs cleanup when the new cell's
  // width differs (Narrow/SpacerHead were no-ops in the old `!= wide` form).
  // Folding the width-changed test into the tag match keeps it a plain tag
  // comparison (`is`) instead of a polymorphic Eq::not_equal/equal call.
  match current.wide() {
    Wide =>
      if !(wide is Wide) {
        if col_idx < self.cols.to_int() - 1 {
          self.clear_row_range(row_idx, col_idx, col_idx + 2, style, false)
        }
        if row_idx > 0 && col_idx <= 1 {
          self.clear_prev_row_spacer_head(row_idx, style)
        }
      }
    SpacerTail =>
      if !(wide is SpacerTail) {
        if col_idx > 0 {
          self.clear_row_range(row_idx, col_idx - 1, col_idx + 1, style, false)
        }
        if row_idx > 0 && col_idx <= 1 {
          self.clear_prev_row_spacer_head(row_idx, style)
        }
      }
    Narrow | SpacerHead => ()
  }

  // Capture flags the overwritten cell contributed before replacing it.
  let lost_grapheme = current.has_grapheme()
  let lost_styled = current.has_styling()
  let lost_hyperlink = current.has_hyperlink()
  let cell = PageCellState::new(
    codepoint~,
    style_id~,
    wide~,
    protected_flag~,
    hyperlink_present=has_link,
    semantic_content~,
  )
  self.cells[physical_row][col_idx] = cell
  if wide is SpacerHead {
    self.has_spacer_head = true
  }
  if has_link {
    self.set_link_id(row_idx, col_idx, link_id)
  }
  self.descs[physical_row] = self.descs[physical_row].record_print_write(
    styled=has_styled,
    hyperlink=has_link,
    row_prompt~,
  )
  if lost_grapheme ||
    (lost_styled && !has_styled) ||
    (lost_hyperlink && !has_link) {
    self.recompute_row_flags(row_idx)
  }
}

///|
fn ScreenGridState::print_wide_cells_with_ids(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  codepoint : UInt32,
  style : CellStyle,
  style_id : StyleId,
  has_styled : Bool,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  row_prompt : RowSemanticPrompt,
  link_id : HyperlinkId,
  has_link : Bool,
) -> Unit {
  let row_idx = cursor.y.to_int()
  let col_idx = cursor.x.to_int()
  let next_col = col_idx + 1
  let physical_row = self.physical_row(row_idx)

  let current0 = self.cells[physical_row][col_idx]
  if current0.wide() is SpacerTail {
    if col_idx > 0 {
      self.clear_row_range(row_idx, col_idx - 1, col_idx + 1, style, false)
    }
    if row_idx > 0 && col_idx <= 1 {
      self.clear_prev_row_spacer_head(row_idx, style)
    }
  }
  let current1 = self.cells[physical_row][next_col]
  if current1.wide() is Wide {
    if next_col < self.cols.to_int() - 1 {
      self.clear_row_range(row_idx, next_col, next_col + 2, style, false)
    }
    if row_idx > 0 && next_col <= 1 {
      self.clear_prev_row_spacer_head(row_idx, style)
    }
  }

  let lost_grapheme = current0.has_grapheme() || current1.has_grapheme()
  let lost_styled = current0.has_styling() || current1.has_styling()
  let lost_hyperlink = current0.has_hyperlink() || current1.has_hyperlink()

  let wide_cell = PageCellState::new(
    codepoint~,
    style_id~,
    wide=Wide,
    protected_flag~,
    hyperlink_present=has_link,
    semantic_content~,
  )
  let tail_cell = PageCellState::new(
    codepoint=0U,
    style_id~,
    wide=SpacerTail,
    protected_flag~,
    hyperlink_present=has_link,
    semantic_content~,
  )
  let row_cells = self.cells[physical_row]
  row_cells[col_idx] = wide_cell
  row_cells[next_col] = tail_cell
  if has_link {
    self.set_link_id(row_idx, col_idx, link_id)
    self.set_link_id(row_idx, next_col, link_id)
  }
  self.descs[physical_row] = self.descs[physical_row].record_print_write(
    styled=has_styled,
    hyperlink=has_link,
    row_prompt~,
  )
  if lost_grapheme ||
    (lost_styled && !has_styled) ||
    (lost_hyperlink && !has_link) {
    self.recompute_row_flags(row_idx)
  }
  cursor.x = next_col.to_uint16()
}

///|
fn ScreenGridState::print_wrap(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
  semantic_content : SemanticContent,
) -> Unit {
  let row_idx = cursor.y.to_int()
  let mark_wrap = cursor.x.to_int() == self.cols.to_int() - 1
  if mark_wrap {
    self.set_row_state(row_idx, self.row_state(row_idx).with_wrap(true))
  }

  cursor.pending_wrap = false
  self.index(cursor, style)
  cursor.x = cursor.left_margin
  let cy = cursor.y.to_int()
  if semantic_content is Prompt {
    self.set_row_state(
      cy,
      self.row_state(cy).with_semantic_prompt(PromptContinuation),
    )
  }
  if mark_wrap {
    self.set_row_state(cy, self.row_state(cy).with_wrap_continuation(true))
  }
}

///|
pub fn ScreenGridState::index(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
) -> Unit {
  if cursor.y == cursor.bottom_margin {
    if cursor.left_margin == 0 && cursor.right_margin == self.cols - 1 {
      // Steady-state whole-screen 1-row scroll: every row is already dirty,
      // unwrapped, and spacer-head-free, so advance `row_origin` by 1 and
      // blank the old top slot (which is now logical bottom) directly.
      if cursor.top_margin == 0 &&
        cursor.bottom_margin == self.rows - 1 &&
        !self.has_spacer_head &&
        self.all_rows_dirty_unwrapped {
        let old_origin = self.row_origin
        let next_origin = old_origin + 1
        self.row_origin = if next_origin >= self.rows.to_int() {
          0
        } else {
          next_origin
        }
        self.set_blank_row_physical(old_origin, style)
        return
      }
      self.shift_full_width_up(
        cursor.top_margin.to_int(),
        cursor.bottom_margin.to_int(),
        1,
        style,
      )
    } else {
      self.shift_region_up(
        cursor.top_margin.to_int(),
        cursor.bottom_margin.to_int(),
        cursor.left_margin.to_int(),
        cursor.right_margin.to_int(),
        1,
        style,
      )
    }
  } else if cursor.y.to_int() < self.rows.to_int() - 1 {
    cursor.y = cursor.y + 1
  }
}

///|
fn ScreenGridState::shift_region_down(
  self : ScreenGridState,
  start_y : Int32,
  bottom : Int32,
  left : Int32,
  right : Int32,
  count_req : Int32,
  style : CellStyle,
) -> Unit {
  let rem = bottom - start_y + 1
  let count = min_int(count_req, rem)
  if left == 0 && right == self.cols.to_int() - 1 {
    self.shift_full_width_down(start_y, bottom, count, style)
    return
  }
  let mut row_idx = bottom
  while row_idx >= start_y {
    self.row_will_be_shifted(row_idx, left, right, style)
    if row_idx - count >= start_y {
      let src = row_idx - count
      self.row_will_be_shifted(src, left, right, style)
      self.copy_row_region(src, row_idx, left, right)
    } else {
      self.clear_row_range(row_idx, left, right + 1, style, false)
    }
    self.recompute_row_flags(row_idx)
    self.set_row_state(row_idx, self.row_state(row_idx).with_dirty(true))
    if row_idx == start_y {
      break
    }
    row_idx -= 1
  }
}

///|
/// Move one complete logical row between slots, keeping its descriptor, cell
/// buffer, and hyperlink buffer paired. Used only for partial-height full-width
/// shifts; whole-screen shifts rotate `row_origin` instead.
fn ScreenGridState::move_row(
  self : ScreenGridState,
  dst_row : Int32,
  src_row : Int32,
) -> Unit {
  let src = self.physical_row(src_row)
  let dst = self.physical_row(dst_row)
  self.descs[dst] = self.descs[src]
  self.cells[dst] = self.cells[src]
  self.link_ids[dst] = self.link_ids[src]
}

///|
/// Full-width scroll-down of rows `[start_y, bottom]` by `count`: the bottom
/// `count` rows scroll off, the survivors slide down, and `count` fresh blank
/// rows fill the top. A whole-screen move rotates `row_origin`; a partial-height
/// full-width move copies only the affected logical rows. Unlike scroll-up this
/// path never harvests into history, so survivor rows can be cleaned in place.
fn ScreenGridState::shift_full_width_down(
  self : ScreenGridState,
  start_y : Int32,
  bottom : Int32,
  count : Int32,
  style : CellStyle,
) -> Unit {
  let move_len = bottom - start_y + 1 - count
  let whole_screen = start_y == 0 && bottom == self.rows.to_int() - 1
  if move_len > 0 {
    // Survivors are the rows above the scrolled-off block: `[start_y, bottom -
    // count]`. Detaching each from the row that used to precede it breaks any
    // wrap link and orphans a trailing SpacerHead, so clean both before moving.
    if self.has_spacer_head {
      let last = self.cols.to_int() - 1
      let mut src = bottom - count
      while src >= start_y {
        let physical = self.physical_row(src)
        let trailing = self.cells[physical][last]
        if trailing.wide() is SpacerHead {
          self.clear_row_range(src, last, last + 1, style, false)
        }
        self.descs[physical] = self.descs[physical].mark_shifted()
        src -= 1
      }
      if whole_screen {
        self.has_spacer_head = false
      }
    } else if whole_screen {
      // Every physical slot is either a survivor or about to be overwritten by
      // `set_blank_row` below, so update the compact descriptor array linearly
      // (skipping the sweep altogether when every row is already dirty & unwrapped).
      if !self.all_rows_dirty_unwrapped {
        for i in 0..<self.descs.length() {
          self.descs[i] = self.descs[i].mark_shifted()
        }
      }
    } else {
      let mut src = bottom - count
      while src >= start_y {
        let physical = self.physical_row(src)
        self.descs[physical] = self.descs[physical].mark_shifted()
        src -= 1
      }
    }
  }
  if whole_screen {
    self.all_rows_dirty_unwrapped = true
    // Moving the logical top backward exposes the old bottom slots as the new
    // top. Those slots are replaced with blank rows below.
    let origin = self.row_origin - count
    self.row_origin = if origin < 0 {
      origin + self.rows.to_int()
    } else {
      origin
    }
  } else if move_len > 0 {
    // Partial-height full-width shifts cannot rotate the whole screen. Copy
    // backward so a source is read before its overlapping destination changes.
    let mut src = bottom - count
    while src >= start_y {
      self.move_row(src + count, src)
      src -= 1
    }
  }
  // Fresh dirty blank rows scroll in at the top (reusing pooled cell arrays).
  let mut row_idx = start_y
  while row_idx < start_y + count {
    self.set_blank_row(row_idx, style)
    row_idx += 1
  }
}

///|
fn ScreenGridState::shift_region_up(
  self : ScreenGridState,
  start_y : Int32,
  bottom : Int32,
  left : Int32,
  right : Int32,
  count_req : Int32,
  style : CellStyle,
) -> Unit {
  let rem = bottom - start_y + 1
  let count = min_int(count_req, rem)
  // The full-width case is the line-feed/scroll hot path; it moves whole line
  // refs (not per-cell) and so can hoist the per-row work out of the move and
  // bulk-shift the line array. See `shift_full_width_up`.
  if left == 0 && right == self.cols.to_int() - 1 {
    self.shift_full_width_up(start_y, bottom, count, style)
    return
  }
  let mut row_idx = start_y
  while row_idx <= bottom {
    self.row_will_be_shifted(row_idx, left, right, style)
    if row_idx + count <= bottom {
      let src = row_idx + count
      self.row_will_be_shifted(src, left, right, style)
      self.copy_row_region(src, row_idx, left, right)
    } else {
      self.clear_row_range(row_idx, left, right + 1, style, false)
    }
    self.recompute_row_flags(row_idx)
    self.set_row_state(row_idx, self.row_state(row_idx).with_dirty(true))
    row_idx += 1
  }
}

///|
/// Full-width scroll-up of rows `[start_y, bottom]` by `count`: the top `count`
/// rows scroll off (already harvested into history by the caller, so their cell
/// arrays must not be touched here), the survivors slide up, and `count` fresh
/// blank rows fill the bottom.
///
/// A whole-screen move advances the private origin, so the three reference
/// arrays are not blitted. Survivor cleanup also marks each moved row dirty;
/// only row relocation becomes constant time. A partial-height full-width move
/// copies the affected logical rows because rotating the whole screen would
/// disturb rows outside the region.
fn ScreenGridState::shift_full_width_up(
  self : ScreenGridState,
  start_y : Int32,
  bottom : Int32,
  count : Int32,
  style : CellStyle,
) -> Unit {
  let move_len = bottom - start_y + 1 - count
  let whole_screen = start_y == 0 && bottom == self.rows.to_int() - 1
  if move_len > 0 {
    // Survivors are the rows below the scrolled-off block: `[start_y + count,
    // bottom]`. Clean each before the move — the move detaches it from the row
    // that used to follow it, so any wrap relationship is gone and a trailing
    // SpacerHead (a wide char deferred across the old wrap boundary) is orphaned.
    if self.has_spacer_head {
      let last = self.cols.to_int() - 1
      let mut src = start_y + count
      while src <= bottom {
        let physical = self.physical_row(src)
        let trailing = self.cells[physical][last]
        if trailing.wide() is SpacerHead {
          self.clear_row_range(src, last, last + 1, style, false)
        }
        self.descs[physical] = self.descs[physical].mark_shifted()
        src += 1
      }
      if whole_screen {
        self.has_spacer_head = false
      }
    } else if whole_screen {
      // Every physical slot is either a survivor or about to be overwritten by
      // `set_blank_row` below, so update the compact descriptor array linearly
      // (skipping the sweep altogether when every row is already dirty & unwrapped).
      if !self.all_rows_dirty_unwrapped {
        for i in 0..<self.descs.length() {
          self.descs[i] = self.descs[i].mark_shifted()
        }
      }
    } else {
      let mut src = start_y + count
      while src <= bottom {
        let physical = self.physical_row(src)
        self.descs[physical] = self.descs[physical].mark_shifted()
        src += 1
      }
    }
  }
  if whole_screen {
    self.all_rows_dirty_unwrapped = true
    // The old top slots become the blank rows at the logical bottom after this
    // scalar origin update. `count <= rows`, so one subtraction wraps it.
    let origin = self.row_origin + count
    self.row_origin = if origin >= self.rows.to_int() {
      origin - self.rows.to_int()
    } else {
      origin
    }
  } else if move_len > 0 {
    // Partial-height full-width shifts copy forward so each source remains live
    // until its overlapping destination has consumed it.
    let mut src = start_y + count
    while src <= bottom {
      self.move_row(src - count, src)
      src += 1
    }
  }
  // Fresh dirty blank rows scroll in at the bottom (reusing pooled cell arrays).
  let mut row_idx = bottom - count + 1
  while row_idx <= bottom {
    self.set_blank_row(row_idx, style)
    row_idx += 1
  }
}

///|
fn ScreenGridState::row_will_be_shifted(
  self : ScreenGridState,
  row_idx : Int32,
  left : Int32,
  right : Int32,
  style : CellStyle,
) -> Unit {
  let mut changed = false
  let row_cells = self.row_cells(row_idx)
  if right == self.cols.to_int() - 1 || left < 2 {
    let end_cell = row_cells[self.cols.to_int() - 1]
    if end_cell.wide() == SpacerHead {
      self.clear_row_range(
        row_idx,
        self.cols.to_int() - 1,
        self.cols.to_int(),
        style,
        false,
      )
      changed = true
    }
  }

  let left_cell = row_cells[left]
  if left > 0 && left_cell.wide() == SpacerTail {
    self.clear_row_range(row_idx, left - 1, left + 1, style, false)
    changed = true
  }

  let right_cell = row_cells[right]
  if right + 1 < self.cols.to_int() && right_cell.wide() == Wide {
    self.clear_row_range(row_idx, right, right + 2, style, false)
    changed = true
  }

  if changed {
    self.recompute_row_flags(row_idx)
  }
}

///|
fn ScreenGridState::split_cell_boundary(
  self : ScreenGridState,
  row_idx : Int32,
  x : Int32,
  style : CellStyle,
) -> Unit {
  let row_cells = self.row_cells(row_idx)
  if x == self.cols.to_int() {
    if !self.row_state(row_idx).wrap() {
      return
    }

    let end_cell = row_cells[self.cols.to_int() - 1]
    if end_cell.wide() == SpacerHead {
      self.clear_row_range(
        row_idx,
        self.cols.to_int() - 1,
        self.cols.to_int(),
        style,
        false,
      )
    }
    return
  }

  if (x == 0 || x == 1) &&
    self.row_state(row_idx).wrap_continuation() &&
    row_idx > 0 {
    let first = row_cells[0]
    if first.wide() == Wide {
      self.clear_prev_row_spacer_head(row_idx, style)
    }
  }

  if x == 0 {
    return
  }

  let left_cell = row_cells[x - 1]
  if left_cell.wide() == Wide {
    self.clear_row_range(row_idx, x - 1, x + 1, style, false)
  }
}

///|
fn ScreenGridState::cursor_reset_wrap(
  self : ScreenGridState,
  cursor : TerminalCursorState,
  style : CellStyle,
) -> Unit {
  let row_idx = cursor.y.to_int()
  cursor.pending_wrap = false
  self.set_row_state(row_idx, self.row_state(row_idx).with_wrap(false))
  if row_idx + 1 < self.rows.to_int() {
    self.set_row_state(
      row_idx + 1,
      self.row_state(row_idx + 1).with_wrap_continuation(false),
    )
  }
  let end_cell = self.row_cells(row_idx)[self.cols.to_int() - 1]
  if end_cell.wide() == SpacerHead {
    self.clear_row_range(
      row_idx,
      self.cols.to_int() - 1,
      self.cols.to_int(),
      style,
      false,
    )
  }
}

///|
fn ScreenGridState::cursor_mark_dirty(
  self : ScreenGridState,
  cursor : TerminalCursorState,
) -> Unit {
  let cy = cursor.y.to_int()
  let physical = self.physical_row(cy)
  self.descs[physical] = self.descs[physical].with_dirty(true)
}

///|
fn ScreenGridState::clear_rows(
  self : ScreenGridState,
  start_row : Int32,
  end_row : Int32,
  style : CellStyle,
  respect_protected : Bool,
) -> Unit {
  let mut row_idx = start_row
  while row_idx < end_row {
    self.clear_full_row(row_idx, style, respect_protected)
    row_idx += 1
  }
}

///|
fn ScreenGridState::clear_full_row(
  self : ScreenGridState,
  row_idx : Int32,
  style : CellStyle,
  respect_protected : Bool,
) -> Unit {
  if respect_protected {
    self.clear_row_range(row_idx, 0, self.cols.to_int(), style, true)
  } else {
    // Load the row's cell buffer once: mapping it again per column
    // would reload (and refcount) the `FixedArray` reference out of the parallel
    // `cells` array on every cell.
    let row_cells = self.row_cells(row_idx)
    let cols = self.cols.to_int()
    if cols > 0 {
      // Like upstream's @memset(cells, self.blankCell()), construct one packed
      // value for the row. An empty shared row must not intern an unused style.
      let blank = blank_cell(style, self.style_table)
      // Checking the last logical cell validates the entire fixed range below.
      ignore(row_cells[cols - 1])
      // No callbacks or buffer resizing can invalidate the checked range.
      for col_idx in 0..<cols {
        row_cells.unsafe_set(col_idx, blank)
      }
    }
    // Reset to a blank descriptor, then restore `styled`: `full_reset` cleared
    // it, but a colored erase fills the row with bg-styled blanks, so the flag
    // must track the cells.
    self.set_row_state(
      row_idx,
      PageRowState::new().with_styled(blank_row_is_styled(style)),
    )
  }
  self.set_row_state(row_idx, self.row_state(row_idx).with_dirty(true))
}

///|
fn ScreenGridState::clear_row_range(
  self : ScreenGridState,
  row_idx : Int32,
  start_col : Int32,
  end_col : Int32,
  style : CellStyle,
  respect_protected : Bool,
) -> Unit {
  let row_cells = self.row_cells(row_idx)
  let mut col_idx = clamp_int(start_col, 0, self.cols.to_int())
  let limit = clamp_int(end_col, 0, self.cols.to_int())
  while col_idx < limit {
    let cell = row_cells[col_idx]
    if !respect_protected || !cell.is_protected() {
      row_cells[col_idx] = blank_cell(style, self.style_table)
    }
    col_idx += 1
  }
  self.recompute_row_flags(row_idx)
}

///|
fn ScreenGridState::copy_row_region(
  self : ScreenGridState,
  src_row : Int32,
  dst_row : Int32,
  left : Int32,
  right : Int32,
) -> Unit {
  let src_cells = self.row_cells(src_row)
  let dst_cells = self.row_cells(dst_row)
  let mut col_idx = left
  while col_idx <= right {
    dst_cells[col_idx] = src_cells[col_idx]
    col_idx += 1
  }
  // Carry the hyperlink ids for the moved column range. Only the source rows that
  // actually hold links allocate a destination array; a link-free source leaves
  // the destination untouched, since its copied cells have no presence bit and any
  // stale destination slot is dead.
  if self.row_link_ids(src_row) is Some(src_links) {
    let dst_links = match self.row_link_ids(dst_row) {
      Some(row) => row
      None => {
        let row = FixedArray::make(self.cols.to_int(), no_hyperlink_id)
        self.set_row_link_ids(dst_row, Some(row))
        row
      }
    }
    let mut col = left
    while col <= right {
      dst_links[col] = src_links[col]
      col += 1
    }
  }
}

///|
fn ScreenGridState::clear_prev_row_spacer_head(
  self : ScreenGridState,
  row_idx : Int32,
  style : CellStyle,
) -> Unit {
  let prev_row = row_idx - 1
  let last_col = self.cols.to_int() - 1
  let head = self.row_cells(prev_row)[last_col]
  if head.wide() == SpacerHead {
    self.clear_row_range(prev_row, last_col, self.cols.to_int(), style, false)
  }
}

///|
pub fn ScreenGridState::write_cell(
  self : ScreenGridState,
  row_idx : Int32,
  col_idx : Int32,
  codepoint : UInt32,
  wide : PageCellWide,
  style : CellStyle,
  protected_flag : Bool,
  semantic_content : SemanticContent,
  hyperlink : CellHyperlink?,
) -> Unit {
  // Intern the optional link; `None` is the free fast path → id 0. The id is kept
  // in the per-row `link_ids` side array (not the cell); the cell only records
  // its presence as a flag bit. Guard the call on `Some`: `intern(None)` only
  // fast-returns `no_hyperlink_id`, but the call itself forces a per-cell
  // incref/decref of the table, so the common unlinked write skips it entirely.
  let link_id = if hyperlink is Some(_) {
    self.hyperlink_table.intern(hyperlink)
  } else {
    no_hyperlink_id
  }
  let has_link = !link_id.is_none()
  // Intern the incoming style into the screen's shared table; the cell keeps only
  // the id. Default/unstyled prints hit the table's pre-seeded id 0.
  let style_id = self.style_table.intern(style)
  // A printed character fully defines the cell, so pack one fresh `u64` — there is
  // nothing to read from the old cell. Pack into a local first so the indexed
  // store below has no intervening call; otherwise the row array is held live
  // across `style_table.intern` and takes an incref/decref per cell.
  let cell = PageCellState::new(
    codepoint~,
    style_id~,
    wide~,
    protected_flag~,
    // A printed base char has no combining marks yet; they are appended later via
    // the grapheme table. (`write_cell` is never the grapheme-append path.)
    hyperlink_present=has_link,
    semantic_content~,
  )
  // The store is a single inline word write, no allocation.
  self.row_cells(row_idx)[col_idx] = cell
  if wide is SpacerHead {
    self.has_spacer_head = true
  }
  // Record the link id by column only when there is one; a link-free write leaves
  // the row's (possibly absent) link array untouched, since the cleared presence
  // bit makes any stale slot dead.
  if has_link {
    self.set_link_id(row_idx, col_idx, link_id)
  }
  self.set_row_state(
    row_idx,
    self
    .row_state(row_idx)
    .record_cell_write(styled=!style.is_default(), hyperlink=has_link),
  )
}

///|
/// Move the cell (and its hyperlink id) from `src_col` to `dst_col` within one
/// row — the per-cell step of the intra-row shifts (`insert_blanks` /
/// `delete_chars`). The cell value carries its own presence bit; the link id
/// lives in the row's side array, so it is moved alongside when the row has one.
fn ScreenGridState::move_cell_in_row(
  self : ScreenGridState,
  row_idx : Int32,
  dst_col : Int32,
  src_col : Int32,
) -> Unit {
  let row_cells = self.row_cells(row_idx)
  row_cells[dst_col] = row_cells[src_col]
  if self.row_link_ids(row_idx) is Some(links) {
    links[dst_col] = links[src_col]
  }
}

///|
fn ScreenGridState::recompute_row_flags(
  self : ScreenGridState,
  row_idx : Int32,
) -> Unit {
  let row_cells = self.row_cells(row_idx)
  let mut grapheme = false
  let mut styled = false
  let mut hyperlink = false
  let mut col_idx = 0
  while col_idx < self.cols.to_int() {
    let cell = row_cells[col_idx]
    if cell.has_grapheme() {
      grapheme = true
    }
    if cell.has_styling() {
      styled = true
    }
    if cell.has_hyperlink() {
      hyperlink = true
    }
    col_idx += 1
  }
  self.set_row_state(
    row_idx,
    self
    .row_state(row_idx)
    .with_grapheme(grapheme)
    .with_styled(styled)
    .with_hyperlink(hyperlink)
    .with_kitty_virtual_placeholder(false),
  )
}

///|
fn screen_dimension(value : CellCountInt) -> CellCountInt {
  if value == 0 {
    1
  } else {
    value
  }
}

///|
fn repeat_count(count_req : UInt16) -> Int32 {
  let value = count_req.to_int()
  if value <= 0 {
    1
  } else {
    value
  }
}

///|
fn min_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_int(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn clamp_int(value : Int32, min_ : Int32, max_ : Int32) -> Int32 {
  if value < min_ {
    min_
  } else if value > max_ {
    max_
  } else {
    value
  }
}

///|
// A blank cell that carries the erase style's background color (and nothing
// else): a glyph-less cell whose `style` holds just the bg, so a run of them
// renders as a colored gap.
fn blank_cell(style : CellStyle, style_table : StyleTable) -> PageCellState {
  let bg = style.bg_color()
  // Common case (erase with no SGR background): the shared blank cell, no alloc
  // and no intern. Only a colored erase pays to intern a bg-only style.
  if bg.is_default() {
    default_page_cell_state
  } else {
    let bg_style = CellStyle::new().with_bg_color(bg)
    PageCellState::new(style_id=style_table.intern(bg_style))
  }
}

///|
// Whether a row filled entirely with `blank_cell(style)` should report
// `styled()`. A blank carries at most a background color — never a grapheme or
// hyperlink — so such a row is styled exactly when that background is
// non-default, mirroring `blank_cell`'s own default-vs-bg-only choice. The
// full-row blank/clear paths use this to keep the row descriptor's flags in sync
// with its cells in O(1), upholding the same invariant `recompute_row_flags`
// would (otherwise a colored erase leaves `styled()`/`managed_memory()` false
// while the cells report `has_styling()`).
fn blank_row_is_styled(style : CellStyle) -> Bool {
  !style.bg_color().is_default()
}

///|
/// A fresh `cols`-wide buffer of blank cells for a full-width scroll's
/// scrolled-in row. A *distinct* buffer from any active row — the moved rows
/// above may transiently alias their source slot, and a fresh buffer breaks that
/// alias instead of clearing a shared line in place.
fn make_blank_row_cells(
  cols : Int32,
  style : CellStyle,
  style_table : StyleTable,
) -> FixedArray[PageCellState] {
  // One allocation filled with the blank cell value, instead of growing an empty
  // array by `push` (which reallocs and ref-blits ~log2(cols) times). This is the
  // hot path for a line feed when the cell pool is empty (scrollback not yet full).
  FixedArray::make(cols, blank_cell(style, style_table))
}
