# The `terminal` Package — Navigation Map

This is a reading guide for `tonyfettes/ghostty/terminal` and its sub-packages.
For the upstream parser architecture and invariants, see
[`architecture.md`](architecture.md). This document maps the current MoonBit
code; the [README](../README.md#scope) describes project scope.

## Big picture: one data flow

```text
host bytes
    │
    ▼
Stream::next_slice                         terminal/stream.mbt
    │
    ▼
@vt.Stream                                 terminal/vt/stream.mbt
    ├── ground-state UTF-8 ──────────────▶ terminal/vt/utf8_decoder.mbt
    └── control parser ──────────────────▶ terminal/vt/parser.mbt (embeds OSC/SGR)
    │   CSI / ESC / OSC / SGR / APC semantics
    ▼
TerminalStreamHandler → Terminal           terminal/terminal_dispatch.mbt
    ├── terminal state ──────────────────▶ @screen (grid, pagelist, styles, cursor…)
    └── host effects ────────────────────▶ take_effects() -> Array[Effect] (WritePty, RingBell, SetTitle)

Terminal → Formatter (plain/VT/HTML) · RenderState
input events + terminal modes → @input encoders → bytes
```

The top-level `terminal` package integrates focused sub-packages into
`Terminal` (state machine), `Stream` (stateful VT byte stream created via
`Terminal::vt_stream()`), and output helpers (`Formatter`, `RenderState`).

## Sub-packages

Paths below are relative to `terminal/`. Package imports in each `moon.pkg` are
the source of truth for dependencies:

| Package | Dependencies | Role |
|---|---|---|
| [`internal/cimap`](../terminal/internal/cimap/) | *(leaf)* | Internal ASCII case-insensitive lookup map |
| [`color`](../terminal/color/) | `internal/cimap` | RGB values, dynamic/palette colors, X11 named-color tables |
| [`internal/ascii`](../terminal/internal/ascii/) | *(leaf)* | Internal ASCII parsing and formatting helpers shared across `vt`, `input`, `kitty`, and `terminal` |
| [`internal/wcwidth`](../terminal/internal/wcwidth/) | *(leaf)* | Internal Unicode display-width and emoji-modifier lookup tables |
| [`vt/internal/parse_table`](../terminal/vt/internal/parse_table/) | *(leaf)* | Internal DEC ANSI parser states, transition actions, and packed transition table |
| [`vt`](../terminal/vt/) | `color`, `internal/ascii`, `vt/internal/parse_table` | Complete VT parser and protocol layer: DEC ANSI parser, UTF-8 decoder, CSI, SGR, OSC, `Stream`, ANSI constants, modes, charsets, device/size reports, `MouseShape` |
| [`screen`](../terminal/screen/) | `color`, `vt` | Complete screen model: geometry (`CellCountInt`, `Point`, `Coordinate`), cell/row/grapheme `Page*` values, `CellStyle`/`StyleTable`, hyperlinks, cursor, tab stops, protected/display/metadata/semantic state, `ScreenGridState`, `PageList` (scrollback, viewport, pins, reflow, saved cursor), `Selection` |
| [`input`](../terminal/input/) | `vt`, `screen`, `internal/ascii` | Host input models and encoders: `KeyEvent`, `MouseInputEvent`, `KeyEncoder`, `MouseEncoder`, focus reports, bracketed paste |
| [`kitty`](../terminal/kitty/) | `screen`, `internal/ascii` | Kitty graphics protocol: APC handler, command parser, image/placement storage & execution, and read-only `Graphics`/`Placement` query views |

## The hub: `terminal/` files, grouped by job

The files below live directly in `terminal/`; related protocol, screen-model,
and input-encoding code lives in the sub-packages above.

### Terminal and VT stream

- [`terminal.mbt`](../terminal/terminal.mbt) defines `Terminal` (mirrors
  upstream `Terminal.zig`), holding screen state, snapshots, lifecycle, encoder
  sync, selections, and host configuration. Action handling is split by concern
  across:
  - [`terminal_dispatch.mbt`](../terminal/terminal_dispatch.mbt) (`StreamAction` dispatch)
  - [`terminal_edit.mbt`](../terminal/terminal_edit.mbt) (printing, cursor motion, tabs, scrolling)
  - [`terminal_modes.mbt`](../terminal/terminal_modes.mbt) (mode toggles, screen switching, margins)
  - [`terminal_colors.mbt`](../terminal/terminal_colors.mbt) (OSC/Kitty color operations)
  - [`terminal_queries.mbt`](../terminal/terminal_queries.mbt) (device/size/title/mode queries and semantic prompts)
  - [`terminal_kitty.mbt`](../terminal/terminal_kitty.mbt) (thin glue connecting APC/Kitty execution to `@kitty`)
- [`stream.mbt`](../terminal/stream.mbt) defines `Stream` and
  `Terminal::vt_stream()` (mirrors upstream `stream_terminal.zig`), wrapping
  `@vt.Stream` and the per-stream `@kitty.ApcHandler`.
- [`effects.mbt`](../terminal/effects.mbt) defines `Effect` (`WritePty`,
  `RingBell`, `SetTitle`), `ResizeError`, and the internal host configuration
  (`color_scheme`, `device_attributes`, `enquiry`, `xtversion`, and optional
  `decode_png` returning `@kitty.DecodedImage?`).

### Integrated state

- [`terminal_screen_storage.mbt`](../terminal/terminal_screen_storage.mbt)
  groups the grid, cursor, saved cursor, scrollback, graphics, and semantic
  state for primary/alternate screens.
- [`terminal_input_state.mbt`](../terminal/terminal_input_state.mbt) holds
  terminal input flags and Kitty keyboard state.
- [`selection_reexport.mbt`](../terminal/selection_reexport.mbt) re-exports
  `Selection` from `@screen` through the facade package.

### Output

- [`formatter.mbt`](../terminal/formatter.mbt),
  [`formatter_vt.mbt`](../terminal/formatter_vt.mbt), and
  [`formatter_html.mbt`](../terminal/formatter_html.mbt) format terminal
  contents as plain text, VT, or HTML.
- [`render_state.mbt`](../terminal/render_state.mbt) and
  [`render_row_iterator.mbt`](../terminal/render_row_iterator.mbt) provide
  render snapshots and row iteration.

## Where to start reading

1. **Bytes → actions:** `stream.mbt` → `vt/stream.mbt` →
   `vt/parser.mbt`; follow `vt/osc*.mbt` or `vt/sgr.mbt` for sequence-specific
   decoding.
2. **Actions → state:** `terminal_dispatch.mbt` → the topic file
   (`terminal_edit.mbt`, `terminal_modes.mbt`, etc.) →
   `screen/` (`grid.mbt`, `pagelist*.mbt`, `style.mbt`, etc.).
3. **State → output:** `formatter.mbt` or `render_state.mbt`.
4. **Input → bytes:** `input/` (`key_event.mbt`, `key_encoder.mbt`,
   `mouse_encoder.mbt`), with `Terminal::sync_key_encoder` /
   `sync_mouse_encoder` supplying modes.

The generated interface in [`terminal/pkg.generated.mbti`](../terminal/pkg.generated.mbti)
is the public facade reference. Each sub-package also has its own generated
interface and `moon.pkg` import list.
