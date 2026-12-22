///|
test "style table interns default at id 0 and dedups" {
  let table = @screen.StyleTable::new()
  // The default style is pre-seeded at id 0.
  guard table.length() == 1 else {
    fail("fresh table should hold only the default")
  }
  let default = @screen.CellStyle::new()
  guard table.intern(default) == @screen.StyleId::default() else {
    fail("default style must intern to id 0")
  }
  guard table.length() == 1 else { fail("interning the default must not grow") }

  // A distinct style gets a fresh id; re-interning returns the same id.
  let bold = @screen.CellStyle::new().apply_attribute(Bold)
  let bold_id = table.intern(bold)
  guard !bold_id.is_default() else { fail("bold must not be the default id") }
  guard table.length() == 2 else { fail("a new style should grow the table") }
  guard table.intern(bold) == bold_id else {
    fail("re-intern must be idempotent")
  }
  guard table.length() == 2 else { fail("re-intern must not grow") }

  // Round-trips back to the same value.
  guard table.get(bold_id) == bold else {
    fail("get must return the interned style")
  }
  guard table.get(@screen.StyleId::default()) == default else {
    fail("id 0 must resolve to the default")
  }
}
