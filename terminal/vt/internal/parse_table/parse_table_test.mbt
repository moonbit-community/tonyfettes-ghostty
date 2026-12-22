///|
fn transition_action_ordinal(action : @parse_table.TransitionAction) -> Int32 {
  match action {
    None => 0
    Ignore => 1
    Print => 2
    Execute => 3
    Collect => 4
    Param => 5
    EscDispatch => 6
    CsiDispatch => 7
    Put => 8
    OscPut => 9
    ApcPut => 10
  }
}

///|
fn expect_transition(
  transition : @parse_table.Transition,
  state : @parse_table.ParserState,
  action : @parse_table.TransitionAction,
  message : String,
) -> Unit raise {
  guard transition.state == state &&
    transition_action_ordinal(transition.action) ==
    transition_action_ordinal(action) else {
    fail(message)
  }
}

///|
test "parser core types/parser state roundtrip and count" {
  let states : Array[(@parse_table.ParserState, Int32)] = [
    (Ground, 0),
    (Escape, 1),
    (EscapeIntermediate, 2),
    (CsiEntry, 3),
    (CsiIntermediate, 4),
    (CsiParam, 5),
    (CsiIgnore, 6),
    (DcsEntry, 7),
    (DcsParam, 8),
    (DcsIntermediate, 9),
    (DcsPassthrough, 10),
    (DcsIgnore, 11),
    (OscString, 12),
    (SosPmApcString, 13),
  ]

  assert_eq(@parse_table.ParserStateCount, states.length())
  for entry in states {
    assert_eq(entry.0.ordinal(), entry.1)
    guard @parse_table.parser_state_from_int(entry.1) == entry.0 else {
      fail("expected parser state roundtrip for \{entry.1}")
    }
  }
}

///|
test "parser core types/transition action roundtrip" {
  let actions : Array[(@parse_table.TransitionAction, Int32)] = [
    (None, 0),
    (Ignore, 1),
    (Print, 2),
    (Execute, 3),
    (Collect, 4),
    (Param, 5),
    (EscDispatch, 6),
    (CsiDispatch, 7),
    (Put, 8),
    (OscPut, 9),
    (ApcPut, 10),
  ]

  for entry in actions {
    assert_eq(transition_action_ordinal(entry.0), entry.1)
    guard transition_action_ordinal(
        @parse_table.transition_action_from_int(entry.1),
      ) ==
      entry.1 else {
      fail("expected transition action roundtrip for \{entry.1}")
    }
  }
}

///|
test "parse table/anywhere transitions" {
  let escape = @parse_table.transition_for(0x1B, Ground)
  expect_transition(escape, Escape, None, "expected ESC anywhere transition")

  let csi = @parse_table.transition_for(0x9B, DcsIgnore)
  expect_transition(csi, CsiEntry, None, "expected C1 CSI anywhere transition")

  let dcs = @parse_table.transition_for(0x90, Ground)
  expect_transition(dcs, DcsEntry, None, "expected C1 DCS anywhere transition")

  let osc = @parse_table.transition_for(0x9D, Ground)
  expect_transition(osc, OscString, None, "expected C1 OSC anywhere transition")

  let st = @parse_table.transition_for(0x9C, DcsPassthrough)
  expect_transition(st, Ground, None, "expected ST anywhere transition")

  let cancel = @parse_table.transition_for(0x18, Escape)
  expect_transition(cancel, Ground, Execute, "expected CAN anywhere transition")
}

///|
test "parse table/ground transitions" {
  let printable = @parse_table.transition_for(0x41, Ground)
  expect_transition(
    printable,
    Ground,
    Print,
    "expected printable ground transition",
  )

  let execute = @parse_table.transition_for(0x1F, Ground)
  expect_transition(
    execute,
    Ground,
    Execute,
    "expected execute ground transition",
  )
}

///|
test "parse table/escape transitions" {
  let intermediate = @parse_table.transition_for(0x28, Escape)
  expect_transition(
    intermediate,
    EscapeIntermediate,
    Collect,
    "expected ESC intermediate collect",
  )

  let dispatch = @parse_table.transition_for(0x42, EscapeIntermediate)
  expect_transition(
    dispatch,
    Ground,
    EscDispatch,
    "expected ESC intermediate dispatch",
  )
}

///|
test "parse table/csi transitions preserve colon rules" {
  let entry_digit = @parse_table.transition_for(0x30, CsiEntry)
  expect_transition(
    entry_digit,
    CsiParam,
    Param,
    "expected CSI digit to enter param state",
  )

  let entry_semicolon = @parse_table.transition_for(0x3B, CsiEntry)
  expect_transition(
    entry_semicolon,
    CsiParam,
    Param,
    "expected CSI semicolon to stay in param state",
  )

  let entry_colon = @parse_table.transition_for(0x3A, CsiEntry)
  expect_transition(
    entry_colon,
    CsiIgnore,
    None,
    "expected CSI entry colon to go to ignore state",
  )

  let param_colon = @parse_table.transition_for(0x3A, CsiParam)
  expect_transition(
    param_colon,
    CsiParam,
    Param,
    "expected CSI param colon to be preserved",
  )

  let dispatch = @parse_table.transition_for(0x41, CsiParam)
  expect_transition(
    dispatch,
    Ground,
    CsiDispatch,
    "expected CSI final byte dispatch",
  )

  let delete = @parse_table.transition_for(0x7F, CsiParam)
  expect_transition(
    delete,
    CsiParam,
    Ignore,
    "expected DEL to be ignored in CSI param",
  )
}

///|
test "parse table/dcs transitions" {
  let entry = @parse_table.transition_for(0x50, Escape)
  expect_transition(entry, DcsEntry, None, "expected ESC P to enter DCS")

  let entry_colon = @parse_table.transition_for(0x3A, DcsEntry)
  expect_transition(
    entry_colon,
    DcsIgnore,
    None,
    "expected DCS entry colon to ignore",
  )

  let passthrough = @parse_table.transition_for(0x41, DcsPassthrough)
  expect_transition(
    passthrough,
    DcsPassthrough,
    Put,
    "expected DCS passthrough put",
  )

  let fallback = @parse_table.transition_for(0x30, DcsIgnore)
  expect_transition(fallback, DcsIgnore, None, "expected DCS ignore fallback")
}

///|
test "parse table/osc and apc transitions" {
  let osc_put = @parse_table.transition_for(0x41, OscString)
  expect_transition(osc_put, OscString, OscPut, "expected OSC payload byte")

  let osc_bel = @parse_table.transition_for(0x07, OscString)
  expect_transition(osc_bel, Ground, None, "expected BEL to terminate OSC")

  let apc_put = @parse_table.transition_for(0x41, SosPmApcString)
  expect_transition(
    apc_put,
    SosPmApcString,
    ApcPut,
    "expected APC payload byte",
  )
}

///|
test "parse table/decode transition unpacks state and action nibbles" {
  let decoded = @parse_table.decode_transition(0x58)
  expect_transition(decoded, CsiParam, Put, "expected packed transition decode")
}

// `decode_transition` aborts on the invalid nibble before it returns, so the
// `.state` field access is dead code — it is there only to *use* the result
// instead of discarding it. Discarding a multi-field `#valtype` return whole
// (`ignore(...)` or `let _ = ...`) miscompiles on the Wasm backend ("expected N
// elements on the stack for fallthru, found N+1"); touching a field sidesteps
// it. Native is unaffected. Minimal repro: a 2-field `#valtype` returned and
// then `ignore`d.

///|
test "panic parse table/decode transition rejects invalid state nibble" {
  ignore(@parse_table.decode_transition(0xE0).state)
}

///|
test "panic parse table/decode transition rejects invalid action nibble" {
  ignore(@parse_table.decode_transition(0x0B).state)
}
