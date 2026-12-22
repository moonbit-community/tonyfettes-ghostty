///|
test "mouse/shape lookup covers w3c and xterm aliases" {
  guard @vt.MouseShape::from_string("default") == Some(Default) else {
    fail("expected default cursor")
  }
  guard @vt.MouseShape::from_string("zoom-in") == Some(ZoomIn) else {
    fail("expected zoom-in cursor")
  }
  guard @vt.MouseShape::from_string("left_ptr") == Some(Default) else {
    fail("expected left_ptr alias")
  }
  guard @vt.MouseShape::from_string("xterm") == Some(Text) else {
    fail("expected xterm alias")
  }
  guard @vt.MouseShape::from_string("fleur") == Some(AllScroll) else {
    fail("expected fleur alias")
  }
  guard @vt.MouseShape::from_string("nosuchshape") == None else {
    fail("unexpected unknown shape")
  }
}
