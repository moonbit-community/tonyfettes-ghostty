///|
test "build_info/release builds collapse to release_safe optimize mode" {
  guard @terminal.build_info().optimize() == ReleaseSafe else {
    fail("expected release_safe optimize mode")
  }
}
