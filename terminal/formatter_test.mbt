///|
fn bytes_contains(haystack : Bytes, needle : Bytes) -> Bool {
  if needle.length() == 0 {
    return true
  }
  if needle.length() > haystack.length() {
    return false
  }

  let mut start = 0
  let last = haystack.length() - needle.length()
  while start <= last {
    let mut matched = true
    let mut idx = 0
    while idx < needle.length() {
      if haystack[start + idx] != needle[idx] {
        matched = false
        break
      }
      idx += 1
    }
    if matched {
      return true
    }
    start += 1
  }

  false
}

///|
fn plain_formatter(terminal : @terminal.Terminal) -> @terminal.Formatter {
  @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
}

///|
test "formatter/plain formats content and reflects terminal changes" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  let formatter = plain_formatter(terminal)

  stream.next_slice(b"Hello")
  guard formatter.format() == b"Hello" else {
    fail("expected plain formatter to emit current content")
  }

  stream.next_slice(b"\r\nWorld")
  guard formatter.format() == b"Hello\nWorld" else {
    fail("expected formatter to observe later terminal writes")
  }
}

///|
test "formatter/plain preserves combining marks" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  let formatter = plain_formatter(terminal)

  // 'e' + combining acute (U+0301) + combining grave (U+0300) on one cell.
  stream.next_slice(@utf8.encode("e\u{0301}\u{0300}X"))
  guard formatter.format() == @utf8.encode("e\u{0301}\u{0300}X") else {
    fail("expected formatter to emit base codepoint and all combining marks")
  }
}

///|
test "formatter/plain keeps space-based grapheme out of blank trimming" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  let formatter = plain_formatter(terminal)

  // A space carrying a combining mark is a real grapheme: blank-run trimming
  // must not treat it as padding and drop the mark.
  stream.next_slice(@utf8.encode(" \u{0301}X"))
  guard formatter.format() == @utf8.encode(" \u{0301}X") else {
    fail("expected space+combining-mark grapheme to survive blank trimming")
  }
}

///|
test "formatter/plain owned bytes keep exact formatted length" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  let formatter = plain_formatter(terminal)

  stream.next_slice(b"Hello")
  let output = formatter.format()
  guard output == b"Hello" && output.length() == 5 else {
    fail("expected owned formatter output to preserve exact size")
  }
}

///|
test "formatter/plain selection restricts output" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"Hello World")

  let selection = terminal
    .selection(
      start=Active(@screen.Coordinate::new(6, 0U)),
      end=Active(@screen.Coordinate::new(10, 0U)),
      rectangle=false,
    )
    .unwrap()
  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection~,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )

  guard formatter.format() == b"World" else {
    fail("expected formatter selection to stay inclusive")
  }
}

///|
test "formatter/plain tracked selection follows active row into scrollback" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=3, rows=2, cell_width_px=0U, cell_height_px=0U)
  stream.next_slice(b"abc\r\ndef")
  let selection = terminal
    .selection(
      start=Active(@screen.Coordinate::new(0, 0U)),
      end=Active(@screen.Coordinate::new(2, 0U)),
      rectangle=false,
    )
    .unwrap()

  stream.next_slice(b"\r\nghi")
  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection~,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )

  guard formatter.format() == b"abc" else {
    fail("expected tracked selection to keep pointing at scrolled row")
  }

  terminal.untrack_selection(selection)
}

///|
test "formatter/plain styles constructor stays text-only and blank selection is empty" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"abc")

  let styled_plain = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      extra=@terminal.FormatterTerminalExtra::styles(),
    ),
  )
  guard styled_plain.format() == b"abc" else {
    fail("expected plain formatter to ignore style-only extras")
  }

  terminal.mode_set(AltScreenLegacy, true)

  let stale_formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection=terminal
        .selection(
          start=Active(@screen.Coordinate::new(0, 0U)),
          end=Active(@screen.Coordinate::new(0, 0U)),
          rectangle=false,
        )
        .unwrap(),
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard stale_formatter.format() == b"" else {
    fail("expected blank active-screen selection to format as empty")
  }
}

///|
test "formatter/plain stale pin selection formats empty" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"abc")
  let selection = terminal
    .selection(
      start=Active(@screen.Coordinate::new(0, 0U)),
      end=Active(@screen.Coordinate::new(2, 0U)),
      rectangle=false,
    )
    .unwrap()
  terminal.reset()

  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection~,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard formatter.format() == b"" else {
    fail("expected stale pin selection to format as empty")
  }
}

///|
test "formatter/plain orders reversed and rectangle selections" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=4, rows=2, cell_width_px=0U, cell_height_px=0U)
  stream.next_slice(b"abcd\r\nwxyz")

  let reversed = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection=terminal
        .selection(
          start=Active(@screen.Coordinate::new(1, 0U)),
          end=Active(@screen.Coordinate::new(0, 0U)),
          rectangle=false,
        )
        .unwrap(),
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard reversed.format() == b"ab" else {
    fail("expected reversed linear selection to normalize order")
  }

  let rectangle = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Plain,
      selection=terminal
        .selection(
          start=Active(@screen.Coordinate::new(2, 1U)),
          end=Active(@screen.Coordinate::new(1, 0U)),
          rectangle=true,
        )
        .unwrap(),
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard rectangle.format() == b"bc\nxy" else {
    fail("expected rectangle selection to normalize both axes")
  }
}

///|
test "formatter/plain preserves interior spaces and wide-cell boundaries" {
  let spaced = @terminal.Terminal::new()
  let spaced_stream = spaced.vt_stream()
  spaced_stream.next_slice(b"a b")
  guard plain_formatter(spaced).format() == b"a b" else {
    fail("expected interior spaces to stay preserved")
  }

  let wide_tail = @terminal.Terminal::new()
  let wide_tail_stream = wide_tail.vt_stream()
  wide_tail.resize(columns=2, rows=2, cell_width_px=0U, cell_height_px=0U)
  wide_tail_stream.next_slice(@utf8.encode("你"))
  let tail_formatter = @terminal.Formatter::new(
    wide_tail,
    @terminal.FormatterOptions::new(
      Plain,
      selection=wide_tail
        .selection(
          start=Active(@screen.Coordinate::new(1, 0U)),
          end=Active(@screen.Coordinate::new(1, 0U)),
          rectangle=false,
        )
        .unwrap(),
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard tail_formatter.format() == @utf8.encode("你") else {
    fail("expected wide-tail selection to include the full codepoint")
  }

  let wide_head = @terminal.Terminal::new()
  let wide_head_stream = wide_head.vt_stream()
  wide_head.resize(columns=1, rows=2, cell_width_px=0U, cell_height_px=0U)
  wide_head_stream.next_slice(@utf8.encode("你"))
  let head_formatter = @terminal.Formatter::new(
    wide_head,
    @terminal.FormatterOptions::new(
      Plain,
      selection=wide_head
        .selection(
          start=Active(@screen.Coordinate::new(0, 1U)),
          end=Active(@screen.Coordinate::new(0, 1U)),
          rectangle=false,
        )
        .unwrap(),
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  guard head_formatter.format() == b"" else {
    fail("expected spacer-head selection to stay empty")
  }
}

///|
test "formatter/vt emits terminal and screen extras" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  terminal.resize(columns=4, rows=3, cell_width_px=0U, cell_height_px=0U)

  terminal.set_pwd("file:///tmp")
  terminal.mode_set(BracketedPaste, true)
  stream.next_slice(b"\x1B[>4;2m")
  stream.next_slice(b"\x1B[>3u")
  stream.next_slice(b"\x1B)A\x0E")
  stream.next_slice(b"\x1B[?69h\x1B[2;3r\x1B[2;4s")
  stream.next_slice(b"\x1B[1\"q")
  stream.next_slice(b"\x1B]8;id=foo;https://example.com\x1B\\")
  stream.next_slice(b"\x1B[1mA")

  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Vt,
      extra=@terminal.FormatterTerminalExtra::all(),
    ),
  )
  let output = formatter.format()

  guard bytes_contains(output, b"\x1B]4;0;rgb:") &&
    bytes_contains(output, b"\x1B[?2004h") &&
    bytes_contains(output, b"\x1B[2;3r") &&
    bytes_contains(output, b"\x1B[2;4s") &&
    bytes_contains(output, b"\x1B[3g") &&
    bytes_contains(output, b"\x1B[>4;2m") &&
    bytes_contains(output, b"\x1B]7;file:///tmp\x1B\\") &&
    bytes_contains(output, b"\x1B]8;id=foo;https://example.com\x1B\\") &&
    bytes_contains(output, b"\x1B[1\"q") &&
    bytes_contains(output, b"\x1B[=3;1u") &&
    bytes_contains(output, b"\x1B)A") &&
    bytes_contains(output, b"\x0E") &&
    bytes_contains(output, b"\x1B[1;2H") &&
    bytes_contains(output, b"A") else {
    fail("expected vt formatter extras to preserve current terminal state")
  }
}

///|
test "formatter/vt emits style transitions background cells and implicit screen state" {
  let terminal = @terminal.Terminal::new()
  let terminal_stream = terminal.vt_stream()
  terminal.resize(columns=2, rows=2, cell_width_px=0U, cell_height_px=0U)

  terminal_stream.next_slice(
    b"\x1B[1;2;3;4:5;5;7;8;9;53;38;2;1;2;3;48;5;4;58;2;4;5;6mZ\x1B[0mQ",
  )
  let vt_formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Vt,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  let vt_output = vt_formatter.format()
  guard bytes_contains(vt_output, b"\x1B[2m") &&
    bytes_contains(vt_output, b"\x1B[3m") &&
    bytes_contains(vt_output, b"\x1B[4:5m") &&
    bytes_contains(vt_output, b"\x1B[5m") &&
    bytes_contains(vt_output, b"\x1B[7m") &&
    bytes_contains(vt_output, b"\x1B[8m") &&
    bytes_contains(vt_output, b"\x1B[9m") &&
    bytes_contains(vt_output, b"\x1B[53m") &&
    bytes_contains(vt_output, b"\x1B[38;2;1;2;3m") &&
    bytes_contains(vt_output, b"\x1B[48;5;4m") &&
    bytes_contains(vt_output, b"\x1B[58;2;4;5;6m") &&
    bytes_contains(vt_output, b"Q") else {
    fail("expected vt formatter to re-emit rich cell styling")
  }

  let background = @terminal.Terminal::new()
  let background_stream = background.vt_stream()
  background.resize(columns=2, rows=1, cell_width_px=0U, cell_height_px=0U)
  background_stream.next_slice(b"\x1B[48;2;7;8;9m\x1B[X\x1B[CX")
  let html_formatter = @terminal.Formatter::new(
    background,
    @terminal.FormatterOptions::new(
      Html,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  )
  let html_output = html_formatter.format()
  guard bytes_contains(html_output, b"background-color: rgb(7, 8, 9);") &&
    bytes_contains(html_output, b"X") else {
    fail("expected html formatter to preserve background-only cells")
  }
}

///|
test "formatter/vt emits implicit hyperlink and alternate charset invocations" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"\x1B*0\x1B+B\x1Bn\x1B|\x1B]8;;https://example.com\x1B\\x")

  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Vt,
      extra=@terminal.FormatterTerminalExtra::new(
        screen=@terminal.FormatterScreenExtra::new(
          hyperlink=true,
          charsets=true,
        ),
      ),
    ),
  )
  let output = formatter.format()

  guard bytes_contains(output, b"\x1B*0") &&
    bytes_contains(output, b"\x1B+B") &&
    bytes_contains(output, b"\x1Bn") &&
    bytes_contains(output, b"\x1B|") &&
    bytes_contains(output, b"\x1B]8;;https://example.com\x1B\\") else {
    fail(
      "expected vt formatter to preserve implicit hyperlink and charset state",
    )
  }
}

///|
test "formatter/html escapes text styles and hyperlinks" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"plain\x1B[31m<tag>&\"'text")
  stream.next_slice(
    b"\x1B[0m\x1B]8;;https://example.com?a=1&b=2\x1B\\link\x1B]8;;\x1B\\",
  )
  stream.next_slice(@utf8.encode("é"))

  let formatter = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Html,
      extra=@terminal.FormatterTerminalExtra::new(palette=true),
    ),
  )
  let output = formatter.format()

  guard bytes_contains(output, b"<style>:root{") &&
    bytes_contains(output, b"var(--vt-palette-1)") &&
    bytes_contains(output, b"plain") &&
    bytes_contains(output, b"&lt;tag&gt;&amp;&quot;&#39;text") &&
    bytes_contains(
      output, b"<a href=\"https://example.com?a=1&amp;b=2\">link</a>",
    ) &&
    bytes_contains(output, b"&#233;") else {
    fail("expected html formatter to escape text and hyperlink attributes")
  }
}

///|
test "formatter/vt and html encode all sgr flags and underline styles" {
  let terminal = @terminal.Terminal::new()
  let stream = terminal.vt_stream()
  stream.next_slice(b"\x1B[1;2;3;4;5;7;8;9;53;38;2;1;2;3;48;5;4;58;2;5;6;7mA")
  stream.next_slice(b"\x1B[0;4:2mB\x1B[0;4:3mC\x1B[0;4:4mD\x1B[0;4:5mE")

  let vt = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Vt,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  ).format()
  guard bytes_contains(vt, b"\x1B[1m") &&
    bytes_contains(vt, b"\x1B[2m") &&
    bytes_contains(vt, b"\x1B[3m") &&
    bytes_contains(vt, b"\x1B[4m") &&
    bytes_contains(vt, b"\x1B[5m") &&
    bytes_contains(vt, b"\x1B[7m") &&
    bytes_contains(vt, b"\x1B[8m") &&
    bytes_contains(vt, b"\x1B[9m") &&
    bytes_contains(vt, b"\x1B[53m") &&
    bytes_contains(vt, b"\x1B[38;2;1;2;3m") &&
    bytes_contains(vt, b"\x1B[48;5;4m") &&
    bytes_contains(vt, b"\x1B[58;2;5;6;7m") &&
    bytes_contains(vt, b"\x1B[4:2m") &&
    bytes_contains(vt, b"\x1B[4:3m") &&
    bytes_contains(vt, b"\x1B[4:4m") &&
    bytes_contains(vt, b"\x1B[4:5m") else {
    fail(
      "expected VT formatter to encode all style flags and underline variants",
    )
  }

  let html = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Html,
      extra=@terminal.FormatterTerminalExtra::none(),
    ),
  ).format()
  guard bytes_contains(
      html, b"text-decoration-line: underline line-through overline blink;",
    ) &&
    bytes_contains(html, b"text-decoration-style: solid;") &&
    bytes_contains(html, b"text-decoration-style: double;") &&
    bytes_contains(html, b"text-decoration-style: wavy;") &&
    bytes_contains(html, b"text-decoration-style: dotted;") &&
    bytes_contains(html, b"text-decoration-style: dashed;") &&
    bytes_contains(html, b"font-weight: bold;") &&
    bytes_contains(html, b"font-style: italic;") &&
    bytes_contains(html, b"opacity: 0.5;") &&
    bytes_contains(html, b"visibility: hidden;") &&
    bytes_contains(html, b"filter: invert(100%);") else {
    fail(
      "expected HTML formatter to encode all style flags and underline variants",
    )
  }
}

///|
test "formatter/vt terminal extra fallbacks and silent default branches" {
  let terminal = @terminal.Terminal::new()
  terminal.resize(columns=10, rows=3, cell_width_px=0U, cell_height_px=0U)
  let stream = terminal.vt_stream()
  stream.next_slice(
    b"\x1B[1;2r\x1B[?69h\x1B[1;9s\x1B[>4;2m\x1B[?5W\x1B(B\x1Bo\x1B~",
  )

  let bytes = @terminal.Formatter::new(
    terminal,
    @terminal.FormatterOptions::new(
      Vt,
      extra=@terminal.FormatterTerminalExtra::new(
        modes=true,
        scrolling_region=true,
        tabstops=true,
        pwd=true,
        keyboard=true,
        screen=@terminal.FormatterScreenExtra::new(
          hyperlink=true,
          charsets=true,
        ),
      ),
    ),
  ).format()
  guard bytes_contains(bytes, b"\x1B[1;2r") &&
    bytes_contains(bytes, b"\x1B[1;9s") &&
    bytes_contains(bytes, b"\x1B[3g") &&
    bytes_contains(bytes, b"\x1B[9G\x1BH") &&
    bytes_contains(bytes, b"\x1B[>4;2m") &&
    bytes_contains(bytes, b"\x1B(B") &&
    bytes_contains(bytes, b"\x1Bo") &&
    bytes_contains(bytes, b"\x1B~") &&
    !bytes_contains(bytes, b"\x1B[?1l") &&
    !bytes_contains(bytes, b"\x1B]8;") else {
    fail("expected VT extras to emit only active non-default state")
  }
}
