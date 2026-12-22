///|
test "sgr/impossible colorspace guard returns none" {
  let impossible_colorspace : SgrParser = {
    params: [0, 38, 2, 0, 1, 2],
    params_sep: SepList::init_empty(),
    idx: 1,
  }
  impossible_colorspace.params_sep = impossible_colorspace.params_sep.set(1)
  impossible_colorspace.params_sep = impossible_colorspace.params_sep.set(2)
  impossible_colorspace.params_sep = impossible_colorspace.params_sep.set(3)
  impossible_colorspace.params_sep = impossible_colorspace.params_sep.set(4)
  guard impossible_colorspace.parse_direct_color(1, true) == None else {
    fail("expected short colorspace path to return none")
  }
}
