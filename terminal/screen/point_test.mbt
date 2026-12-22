///|
test "point/coord returns payload" {
  let coord : @screen.Coordinate = @screen.Coordinate::new(42, 80)
  let point = @screen.Point::Viewport(coord)
  guard point.coord() == coord else { fail("expected coord payload") }
}

///|
test "point/coordinate equality checks both axes" {
  let a : @screen.Coordinate = @screen.Coordinate::new(12, 34)
  let b : @screen.Coordinate = @screen.Coordinate::new(12, 34)
  let c : @screen.Coordinate = @screen.Coordinate::new(12, 35)
  guard a == b else { fail("expected equal coordinates") }
  guard a != c else { fail("expected differing y coordinate") }
}

///|
test "point/constructors cover all point tags" {
  let coord : @screen.Coordinate = @screen.Coordinate::new(1, 2)
  ignore(@screen.Tag::Active)
  ignore(@screen.Tag::Viewport)
  ignore(@screen.Tag::Screen)
  ignore(@screen.Tag::History)
  ignore(@screen.Point::Active(coord))
  ignore(@screen.Point::Viewport(coord))
  ignore(@screen.Point::Screen(coord))
  ignore(@screen.Point::History(coord))
}

///|
test "point/coord handles every point variant" {
  let coords : Array[@screen.Coordinate] = [
    @screen.Coordinate::new(3, 4),
    @screen.Coordinate::new(5, 6),
    @screen.Coordinate::new(7, 8),
    @screen.Coordinate::new(9, 10),
  ]
  let points : Array[@screen.Point] = [
    Active(coords[0]),
    Viewport(coords[1]),
    Screen(coords[2]),
    History(coords[3]),
  ]

  for i in 0..<points.length() {
    guard points[i].coord() == coords[i] else {
      fail("expected point variant to preserve coordinate payload")
    }
  }
}

///|
test "point/coordinate constructor and accessors" {
  let coord = @screen.Coordinate::new(7, 9)
  assert_eq(coord.x(), 7)
  assert_eq(coord.y(), 9)
}
