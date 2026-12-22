///|
test "sgr parser/new empty parser yields unset once" {
  let parser = @vt.SgrParser::new()
  guard parser.next() == Some(Unset) else {
    fail("expected empty public sgr parser to yield unset")
  }
  guard parser.next() == None else {
    fail("expected empty public sgr parser to finish after unset")
  }
}

///|
test "sgr parser/set params parses and reset rewinds iteration" {
  let parser = @vt.SgrParser::new()
  guard parser.set_params([1, 38, 2, 40, 44, 52], []) else {
    fail("expected sgr params to be accepted")
  }

  guard parser.next() == Some(Bold) else {
    fail("expected first sgr attribute to be bold")
  }
  guard parser.next() == Some(DirectColorFg(@color.RGB::new(40, 44, 52))) else {
    fail("expected second sgr attribute to be direct foreground color")
  }
  guard parser.next() == None else {
    fail("expected parser to finish after parsed attributes")
  }

  parser.reset()
  guard parser.next() == Some(Bold) else {
    fail("expected reset to rewind sgr parser iteration")
  }
}

///|
test "sgr parser/unknown payload stays visible through public attribute surface" {
  let parser = @vt.SgrParser::new()
  guard parser.set_params([0, 4, 1], [b':', b';', b';']) else {
    fail("expected colon-marked sgr params to be accepted")
  }

  guard parser.next() is Some(Unknown(unknown)) &&
    unknown.full == [0, 4, 1] &&
    unknown.partial == [0, 4] else {
    fail("expected unknown sgr payload to stay observable")
  }
  guard parser.next() == Some(Bold) else {
    fail("expected parser to continue after unknown payload")
  }
}

///|
test "sgr parser/rejects invalid separator lengths" {
  let parser = @vt.SgrParser::new()
  guard !parser.set_params([1], [b':', b':']) else {
    fail("expected mismatched separator lengths to be rejected")
  }
}

///|
test "sgr parser/rejects oversized parameter payloads" {
  let parser = @vt.SgrParser::new()
  let oversized : Array[UInt16] = []
  for value in 0..<65 {
    oversized.push(value.to_uint16())
  }

  guard !parser.set_params(oversized, []) else {
    fail("expected oversized sgr parameter payload to be rejected")
  }
}

///|
fn sgr_test_parse(params : Array[UInt16]) -> @vt.SgrAttribute {
  let parser = @vt.SgrParser::from_params(params, @vt.SepList::init_empty())
  parser.next().unwrap()
}

///|
fn sgr_parser_with_colons(
  params : Array[UInt16],
  colon_indices : Array[Int32],
) -> @vt.SgrParser {
  let mut params_sep = @vt.SepList::init_empty()
  for index in colon_indices {
    params_sep = params_sep.set(index)
  }
  @vt.SgrParser::from_params(params, params_sep)
}

///|
fn expect_sgr_attr_eq(
  actual : @vt.SgrAttribute,
  expected : @vt.SgrAttribute,
  message : String,
) -> Unit raise {
  guard actual == expected else { fail(message) }
}

///|
fn expect_sgr_next_eq(
  parser : @vt.SgrParser,
  expected : @vt.SgrAttribute,
  message : String,
) -> Unit raise {
  guard parser.next() == Some(expected) else { fail(message) }
}

///|
fn expect_sgr_none(parser : @vt.SgrParser, message : String) -> Unit raise {
  guard parser.next() == None else { fail(message) }
}

///|
test "sgr/parser basic direct colors and empty input" {
  let empty = @vt.SgrParser::new()
  expect_sgr_next_eq(empty, Unset, "expected empty sgr parser to yield unset")
  expect_sgr_attr_eq(sgr_test_parse([0]), Unset, "expected sgr 0 to unset")

  guard sgr_test_parse([38, 2, 40, 44, 52]) is DirectColorFg(rgb) &&
    rgb == @color.RGB::new(40, 44, 52) else {
    fail("expected direct fg color")
  }

  guard sgr_test_parse([48, 2, 40, 44, 52]) is DirectColorBg(rgb) &&
    rgb == @color.RGB::new(40, 44, 52) else {
    fail("expected direct bg color")
  }
}

///|
test "sgr/parser multiple next calls and null termination" {
  let parser = @vt.SgrParser::from_params(
    [0, 38, 2, 40, 44, 52],
    @vt.SepList::init_empty(),
  )
  expect_sgr_next_eq(parser, Unset, "expected first value to unset")
  guard parser.next() is Some(DirectColorFg(rgb)) &&
    rgb == @color.RGB::new(40, 44, 52) else {
    fail("expected direct fg color on second item")
  }
  expect_sgr_none(parser, "expected parser to finish after direct fg")
  expect_sgr_none(parser, "expected parser to stay finished")
}

///|
test "sgr/unsupported colon runs degrade to unknown and continue" {
  let one = sgr_parser_with_colons([0, 4, 1], [0])
  guard one.next() is Some(Unknown(_)) else {
    fail("expected first colon run to be unknown")
  }
  expect_sgr_next_eq(one, Bold, "expected bold after unknown colon run")
  expect_sgr_none(one, "expected one colon parser to finish")

  let many = sgr_parser_with_colons([0, 4, 2, 1], [0, 1])
  guard many.next() is Some(Unknown(_)) else {
    fail("expected multi-colon run to be unknown")
  }
  expect_sgr_next_eq(many, Bold, "expected bold after multi-colon unknown run")
  expect_sgr_none(many, "expected multi-colon parser to finish")
}

///|
test "sgr/style toggles and resets" {
  expect_sgr_attr_eq(sgr_test_parse([1]), Bold, "expected bold")
  expect_sgr_attr_eq(sgr_test_parse([2]), Faint, "expected faint")
  expect_sgr_attr_eq(sgr_test_parse([22]), ResetBold, "expected reset bold")
  expect_sgr_attr_eq(sgr_test_parse([3]), Italic, "expected italic")
  expect_sgr_attr_eq(sgr_test_parse([23]), ResetItalic, "expected reset italic")
  expect_sgr_attr_eq(sgr_test_parse([5]), Blink, "expected blink")
  expect_sgr_attr_eq(
    sgr_test_parse([6]),
    Blink,
    "expected rapid blink to map to blink",
  )
  expect_sgr_attr_eq(sgr_test_parse([25]), ResetBlink, "expected reset blink")
  expect_sgr_attr_eq(sgr_test_parse([7]), Inverse, "expected inverse")
  expect_sgr_attr_eq(
    sgr_test_parse([27]),
    ResetInverse,
    "expected reset inverse",
  )
  expect_sgr_attr_eq(sgr_test_parse([8]), Invisible, "expected invisible")
  expect_sgr_attr_eq(
    sgr_test_parse([28]),
    ResetInvisible,
    "expected reset invisible",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([9]),
    Strikethrough,
    "expected strikethrough",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([29]),
    ResetStrikethrough,
    "expected reset strikethrough",
  )
  expect_sgr_attr_eq(sgr_test_parse([53]), Overline, "expected overline")
  expect_sgr_attr_eq(
    sgr_test_parse([55]),
    ResetOverline,
    "expected reset overline",
  )
}

///|
test "sgr/fallback branches and all named color codes" {
  let trailing_unknown = sgr_parser_with_colons([1], [0])
  guard trailing_unknown.next() is Some(Unknown(unknown)) else {
    fail("expected trailing-colon run to be unknown")
  }
  guard unknown.partial == [1] else {
    fail("expected trailing-colon partial slice")
  }

  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 9], [0]),
    Underline(Single),
    "expected unknown underline style to fall back to single",
  )
  expect_sgr_attr_eq(sgr_test_parse([39]), ResetFg, "expected reset fg")
  expect_sgr_attr_eq(sgr_test_parse([49]), ResetBg, "expected reset bg")

  guard sgr_test_parse([999]) is Unknown(_) else {
    fail("expected unrecognized sgr to be unknown")
  }
  guard sgr_test_parse([38]) is Unknown(_) else {
    fail("expected short color selector to be unknown")
  }
  guard sgr_test_parse([38, 9]) is Unknown(_) else {
    fail("expected invalid color selector mode to be unknown")
  }
  guard sgr_test_parse([58]) is Unknown(_) else {
    fail("expected short underline color selector to be unknown")
  }
  guard sgr_test_parse([58, 5]) is Unknown(_) else {
    fail("expected short underline 256 selector to be unknown")
  }
  guard sgr_test_parse([58, 2, 1, 2]) is Unknown(_) else {
    fail("expected short direct underline selector to be unknown")
  }

  expect_sgr_attr_eq(
    sgr_test_parse([30]),
    Color8Fg(Black),
    "expected black code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([32]),
    Color8Fg(Green),
    "expected green code",
  )
  expect_sgr_attr_eq(sgr_test_parse([34]), Color8Fg(Blue), "expected blue code")
  expect_sgr_attr_eq(
    sgr_test_parse([35]),
    Color8Fg(Magenta),
    "expected magenta code",
  )
  expect_sgr_attr_eq(sgr_test_parse([36]), Color8Fg(Cyan), "expected cyan code")
  expect_sgr_attr_eq(
    sgr_test_parse([37]),
    Color8Fg(White),
    "expected white code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([91]),
    BrightColor8Fg(BrightRed),
    "expected bright red code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([92]),
    BrightColor8Fg(BrightGreen),
    "expected bright green code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([94]),
    BrightColor8Fg(BrightBlue),
    "expected bright blue code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([95]),
    BrightColor8Fg(BrightMagenta),
    "expected bright magenta code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([96]),
    BrightColor8Fg(BrightCyan),
    "expected bright cyan code",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([97]),
    BrightColor8Fg(BrightWhite),
    "expected bright white code",
  )
}

///|
test "sgr/underline forms and styles" {
  expect_sgr_attr_eq(
    sgr_test_parse([4]),
    Underline(Single),
    "expected single underline",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([24]),
    Underline(None),
    "expected underline none",
  )
  expect_sgr_attr_eq(
    sgr_test_parse([21]),
    Underline(Double),
    "expected double underline",
  )

  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 0], [0]),
    Underline(None),
    "expected underline style none",
  )
  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 1], [0]),
    Underline(Single),
    "expected underline style single",
  )
  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 2], [0]),
    Underline(Double),
    "expected underline style double",
  )
  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 3], [0]),
    Underline(Curly),
    "expected underline style curly",
  )
  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 4], [0]),
    Underline(Dotted),
    "expected underline style dotted",
  )
  expect_sgr_next_eq(
    sgr_parser_with_colons([4, 5], [0]),
    Underline(Dashed),
    "expected underline style dashed",
  )
}

///|
test "sgr/underline colon regressions preserve continuation" {
  let extra = sgr_parser_with_colons([4, 2, 1], [0])
  expect_sgr_next_eq(extra, Underline(Double), "expected double underline")
  expect_sgr_next_eq(extra, Bold, "expected bold after underline style")
  expect_sgr_none(extra, "expected underline-style parser to finish")

  let too_many = sgr_parser_with_colons([4, 2, 3, 1], [0, 1])
  guard too_many.next() is Some(Unknown(_)) else {
    fail("expected underline with too many colons to be unknown")
  }
  expect_sgr_next_eq(
    too_many,
    Bold,
    "expected bold after too-many-colons unknown",
  )
  expect_sgr_none(too_many, "expected too-many-colons parser to finish")
}

///|
test "sgr/named colors and bright colors" {
  let parser = @vt.SgrParser::from_params(
    [31, 43, 90, 103],
    @vt.SepList::init_empty(),
  )
  expect_sgr_next_eq(parser, Color8Fg(Red), "expected red fg")
  expect_sgr_next_eq(parser, Color8Bg(Yellow), "expected yellow bg")
  expect_sgr_next_eq(
    parser,
    BrightColor8Fg(BrightBlack),
    "expected bright black fg",
  )
  expect_sgr_next_eq(
    parser,
    BrightColor8Bg(BrightYellow),
    "expected bright yellow bg",
  )
  expect_sgr_none(parser, "expected named-color parser to finish")
}

///|
test "sgr/256-color selectors" {
  let parser = @vt.SgrParser::from_params(
    [38, 5, 161, 48, 5, 236],
    @vt.SepList::init_empty(),
  )
  expect_sgr_next_eq(parser, Color256Fg(161), "expected 256 fg")
  expect_sgr_next_eq(parser, Color256Bg(236), "expected 256 bg")
  expect_sgr_none(parser, "expected 256-color parser to finish")

  let underline = @vt.SgrParser::from_params(
    [58, 5, 9],
    @vt.SepList::init_empty(),
  )
  expect_sgr_next_eq(
    underline,
    Color256Underline(9),
    "expected underline 256 color",
  )
  expect_sgr_none(underline, "expected underline 256 parser to finish")
}

///|
test "sgr/direct and underline colors in colon forms" {
  guard sgr_parser_with_colons([48, 2, 1, 2, 3], [0, 1, 2, 3]).next()
    is Some(DirectColorBg(rgb0)) &&
    rgb0 == @color.RGB::new(1, 2, 3) else {
    fail("expected colon direct bg")
  }

  guard sgr_parser_with_colons([58, 2, 1, 2, 3], [0, 1, 2, 3]).next()
    is Some(UnderlineColor(rgb1)) &&
    rgb1 == @color.RGB::new(1, 2, 3) else {
    fail("expected colon underline color")
  }

  guard sgr_parser_with_colons([58, 2, 0, 1, 2, 3], [0, 1, 2, 3, 4]).next()
    is Some(UnderlineColor(rgb2)) &&
    rgb2 == @color.RGB::new(1, 2, 3) else {
    fail("expected colon underline color with colorspace")
  }

  expect_sgr_attr_eq(
    sgr_test_parse([59]),
    ResetUnderlineColor,
    "expected reset underline color",
  )
}

///|
test "sgr/underline fg and bg mixed sequence" {
  let parser = @vt.SgrParser::from_params(
    [4, 38, 2, 255, 247, 219, 48, 2, 242, 93, 147, 4],
    @vt.SepList::init_empty(),
  )
  expect_sgr_next_eq(parser, Underline(Single), "expected first underline")
  guard parser.next() is Some(DirectColorFg(fg)) &&
    fg == @color.RGB::new(255, 247, 219) else {
    fail("expected direct fg")
  }
  guard parser.next() is Some(DirectColorBg(bg)) &&
    bg == @color.RGB::new(242, 93, 147) else {
    fail("expected direct bg")
  }
  expect_sgr_next_eq(parser, Underline(Single), "expected final underline")
  expect_sgr_none(parser, "expected mixed underline fg bg parser to finish")
}

///|
test "sgr/missing selector payloads degrade to unknown instead of crashing" {
  guard sgr_test_parse([38, 5]) is Unknown(_) else {
    fail("expected fg short 256 selector to be unknown")
  }
  guard sgr_test_parse([48, 5]) is Unknown(_) else {
    fail("expected bg short 256 selector to be unknown")
  }
  guard sgr_test_parse([38, 2, 44, 52]) is Unknown(_) else {
    fail("expected short direct fg selector to be unknown")
  }
  guard sgr_test_parse([48, 2, 44, 52]) is Unknown(_) else {
    fail("expected short direct bg selector to be unknown")
  }
}

///|
test "sgr/direct color colorspace handling matches upstream" {
  guard sgr_parser_with_colons([38, 2, 0, 1, 2, 3], [0, 1, 2, 3, 4]).next()
    is Some(DirectColorFg(rgb0)) &&
    rgb0 == @color.RGB::new(1, 2, 3) else {
    fail("expected colon direct fg with colorspace")
  }
  guard sgr_parser_with_colons([48, 2, 0, 1, 2, 3], [0, 1, 2, 3, 4]).next()
    is Some(DirectColorBg(rgb1)) &&
    rgb1 == @color.RGB::new(1, 2, 3) else {
    fail("expected colon direct bg with colorspace")
  }
  guard sgr_parser_with_colons([58, 2, 0, 1, 2, 3], [0, 1, 2, 3, 4]).next()
    is Some(UnderlineColor(rgb2)) &&
    rgb2 == @color.RGB::new(1, 2, 3) else {
    fail("expected colon underline with colorspace")
  }

  guard sgr_test_parse([38, 2, 0, 1, 2, 3]) is DirectColorFg(rgb3) &&
    rgb3 == @color.RGB::new(0, 1, 2) else {
    fail("expected semicolon direct fg to treat colorspace slot as red")
  }
  guard sgr_test_parse([48, 2, 0, 1, 2, 3]) is DirectColorBg(rgb4) &&
    rgb4 == @color.RGB::new(0, 1, 2) else {
    fail("expected semicolon direct bg to treat colorspace slot as red")
  }
  guard sgr_test_parse([58, 2, 0, 1, 2, 3]) is UnderlineColor(rgb5) &&
    rgb5 == @color.RGB::new(0, 1, 2) else {
    fail("expected semicolon underline to treat colorspace slot as red")
  }
}

///|
test "sgr/direct-color colon continuation and malformed runs" {
  let extra_colorspace = sgr_parser_with_colons([38, 2, 0, 1, 2, 3, 1], [
    0, 1, 2, 3, 4,
  ])
  guard extra_colorspace.next() is Some(DirectColorFg(rgb0)) &&
    rgb0 == @color.RGB::new(1, 2, 3) else {
    fail("expected direct fg with colorspace and extra param")
  }
  expect_sgr_next_eq(
    extra_colorspace,
    Bold,
    "expected bold after colorspace direct fg",
  )
  expect_sgr_none(
    extra_colorspace, "expected colorspace direct fg parser to finish",
  )

  let extra_plain = sgr_parser_with_colons([38, 2, 1, 2, 3, 1], [0, 1, 2, 3])
  guard extra_plain.next() is Some(DirectColorFg(rgb1)) &&
    rgb1 == @color.RGB::new(1, 2, 3) else {
    fail("expected direct fg without colorspace and extra param")
  }
  expect_sgr_next_eq(extra_plain, Bold, "expected bold after plain direct fg")
  expect_sgr_none(extra_plain, "expected plain direct fg parser to finish")

  let malformed = sgr_parser_with_colons([38, 2, 0, 1, 2, 3, 4, 1], [
    0, 1, 2, 3, 4, 5,
  ])
  guard malformed.next() is Some(Unknown(_)) else {
    fail("expected malformed direct fg colon run to be unknown")
  }
  expect_sgr_next_eq(malformed, Bold, "expected bold after malformed direct fg")
  expect_sgr_none(malformed, "expected malformed direct fg parser to finish")
}

///|
test "sgr/kakoune and trailing-colon regressions stay non-panicking" {
  let kakoune = sgr_parser_with_colons(
    [0, 4, 3, 38, 2, 175, 175, 215, 58, 2, 0, 190, 80, 70],
    [1, 8, 9, 10, 11, 12],
  )
  expect_sgr_next_eq(kakoune, Unset, "expected kakoune unset")
  expect_sgr_next_eq(kakoune, Underline(Curly), "expected kakoune underline")
  guard kakoune.next() is Some(DirectColorFg(fg)) &&
    fg == @color.RGB::new(175, 175, 215) else {
    fail("expected kakoune direct fg")
  }
  guard kakoune.next() is Some(UnderlineColor(ul)) &&
    ul == @color.RGB::new(190, 80, 70) else {
    fail("expected kakoune underline color")
  }

  let kakoune2 = sgr_parser_with_colons(
    [4, 3, 38, 2, 51, 51, 51, 48, 2, 170, 170, 170, 58, 2, 255, 97, 136],
    [0],
  )
  expect_sgr_next_eq(
    kakoune2,
    Underline(Curly),
    "expected second kakoune underline",
  )
  guard kakoune2.next() is Some(DirectColorFg(fg2)) &&
    fg2 == @color.RGB::new(51, 51, 51) else {
    fail("expected second kakoune direct fg")
  }
  guard kakoune2.next() is Some(DirectColorBg(bg2)) &&
    bg2 == @color.RGB::new(170, 170, 170) else {
    fail("expected second kakoune direct bg")
  }
  guard kakoune2.next() is Some(UnderlineColor(ul2)) &&
    ul2 == @color.RGB::new(255, 97, 136) else {
    fail("expected second kakoune underline color")
  }
  expect_sgr_none(kakoune2, "expected second kakoune parser to finish")

  let trailing = sgr_parser_with_colons([58, 4], [0, 1])
  guard trailing.next() is Some(Unknown(_)) else {
    fail("expected malformed underline color to be unknown")
  }
  guard trailing.next() is Some(Unknown(_)) else {
    fail("expected trailing-colon underline to remain unknown")
  }
  expect_sgr_none(trailing, "expected trailing-colon parser to finish")
}
