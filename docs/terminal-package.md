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
StreamTerminal::next_slice                 terminal/stream_terminal.mbt
    │
    ▼
@vt.Stream                                 terminal/vt/stream.mbt
    ├── ground-state UTF-8 ──────────────▶ terminal/vt/utf8_decoder.mbt
    └── control parser ──────────────────▶ terminal/vt/parser.mbt (embeds OSC/SGR)
    │   CSI / ESC / OSC / SGR semantics
    ▼
StreamTerminalHandler → bridge            terminal/stream_terminal_dispatch.mbt
    ├── terminal state ──────────────────▶ @screen (grid, pagelist, styles, cursor…)
    └── host effects ────────────────────▶ callbacks (PTY writes, bell, title…)

terminal state → Formatter (plain/VT/HTML) · RenderState
input events + terminal modes → @input encoders → bytes
```

The top-level `terminal` package integrates five focused sub-packages into a
single host facade (`StreamTerminal`), output helpers (`Formatter`,
`RenderState`), and Kitty graphics integration.

## Sub-packages

Paths below are relative to `terminal/`. Package imports in each `moon.pkg` are
the source of truth for dependencies:

| Package | Dependencies | Role |
|---|---|---|
| [`color`](../terminal/color/) | *(leaf)* | RGB values, dynamic/palette colors, X11 named-color tables (private case-insensitive map) |
| [`internal/ascii`](../terminal/internal/ascii/) | *(leaf)* | Internal ASCII parsing and formatting helpers shared across `vt`, `input`, and `terminal` |
| [`vt`](../terminal/vt/) | `color`, `internal/ascii` | Complete VT parser and protocol layer: DEC ANSI parser/table, UTF-8 decoder, CSI, SGR, OSC, `Stream`, ANSI constants, modes, charsets, device/size reports, `MouseShape`, `TerminalResultCode` |
| [`screen`](../terminal/screen/) | `color`, `vt` | Complete screen model: geometry (`CellCountInt`, `Point`, `Coordinate`), cell/row/grapheme `Page*` values, `CellStyle`/`StyleTable`, hyperlinks, cursor, tab stops, protected/display/metadata/semantic state, `ScreenGridState`, `PageList` (scrollback, viewport, pins, reflow, saved cursor), `Selection` |
| [`input`](../terminal/input/) | `vt`, `screen`, `internal/ascii` | Host input models and encoders: `KeyEvent`, `MouseInputEvent`, `KeyEncoder`, `MouseEncoder`, focus reports, bracketed paste |

## The hub: `terminal/` files, grouped by job

The files below live directly in `terminal/`; related protocol, screen-model,
and input-encoding code lives in the sub-packages above.

### Facade and action application

- [`stream_terminal.mbt`](../terminal/stream_terminal.mbt) defines
  `StreamTerminal`, its stream handler, and public methods such as `new`,
  `next`, `next_slice`, and `resize`. It also synchronizes terminal modes into
  the key and mouse encoders.
- [`bridge_effects.mbt`](../terminal/bridge_effects.mbt) holds the swappable
  host-effect callbacks (PTY writes, bell, title changes, host queries).
- [`stream_terminal_bridge.mbt`](../terminal/stream_terminal_bridge.mbt)
  holds the terminal bridge state, snapshots, lifecycle, and screen selection,
  with action handling split by concern across:
  - [`stream_terminal_dispatch.mbt`](../terminal/stream_terminal_dispatch.mbt) (`StreamAction` dispatch)
  - [`stream_terminal_edit.mbt`](../terminal/stream_terminal_edit.mbt) (printing, cursor motion, tabs, scrolling)
  - [`stream_terminal_modes.mbt`](../terminal/stream_terminal_modes.mbt) (mode toggles, screen switching, margins)
  - [`stream_terminal_colors.mbt`](../terminal/stream_terminal_colors.mbt) (OSC/Kitty color operations)
  - [`stream_terminal_queries.mbt`](../terminal/stream_terminal_queries.mbt) (device/size/title/mode queries and semantic prompts)
  - [`stream_terminal_kitty.mbt`](../terminal/stream_terminal_kitty.mbt) (APC and Kitty graphics command handling)
  - [`codepoint_width.mbt`](../terminal/codepoint_width.mbt) (Unicode width tables)
- [`apc.mbt`](../terminal/apc.mbt) handles the APC lifecycle and payload.

### Integrated state

- [`terminal_screen_storage.mbt`](../terminal/terminal_screen_storage.mbt)
  groups the grid, cursor, saved cursor, scrollback, graphics, and semantic
  state for primary/alternate screens.
- [`terminal_input_state.mbt`](../terminal/terminal_input_state.mbt) holds
  terminal input flags and Kitty keyboard state.
- [`selection_reexport.mbt`](../terminal/selection_reexport.mbt) re-exports
  `Selection` from `@screen` through the facade package.

### Output and graphics

- [`formatter.mbt`](../terminal/formatter.mbt),
  [`formatter_vt.mbt`](../terminal/formatter_vt.mbt), and
  [`formatter_html.mbt`](../terminal/formatter_html.mbt) format terminal
  contents as plain text, VT, or HTML.
- [`render_state.mbt`](../terminal/render_state.mbt) and
  [`render_row_iterator.mbt`](../terminal/render_row_iterator.mbt) provide
  render snapshots and row iteration.
- [`kitty_graphics_command.mbt`](../terminal/kitty_graphics_command.mbt),
  [`kitty_graphics_state.mbt`](../terminal/kitty_graphics_state.mbt), and
  [`kitty_graphics.mbt`](../terminal/kitty_graphics.mbt) cover graphics command
  parsing, image/placement state, and terminal integration.

### Host services and package metadata

- [`terminal_system.mbt`](../terminal/terminal_system.mbt) provides host hooks
  such as PNG decoding and logging.
- [`terminal_surface_registry.mbt`](../terminal/terminal_surface_registry.mbt)
  records the translated C-surface type registry.
- [`build_info.mbt`](../terminal/build_info.mbt),
  [`build_info_optimize_debug.mbt`](../terminal/build_info_optimize_debug.mbt),
  and [`build_info_optimize_release.mbt`](../terminal/build_info_optimize_release.mbt)
  expose build information; `moon.pkg` selects debug/release variants.

## Where to start reading

1. **Bytes → actions:** `stream_terminal.mbt` → `vt/stream.mbt` →
   `vt/parser.mbt`; follow `vt/osc*.mbt` or `vt/sgr.mbt` for sequence-specific
   decoding.
2. **Actions → state:** `stream_terminal_dispatch.mbt` → the topic file
   (`stream_terminal_edit.mbt`, `stream_terminal_modes.mbt`, etc.) →
   `screen/` (`grid.mbt`, `pagelist*.mbt`, `style.mbt`, etc.).
3. **State → output:** `formatter.mbt` or `render_state.mbt`.
4. **Input → bytes:** `input/` (`key_event.mbt`, `key_encoder.mbt`,
   `mouse_encoder.mbt`), with `StreamTerminal::sync_key_encoder` /
   `sync_mouse_encoder` supplying modes.

The generated interface in [`terminal/pkg.generated.mbti`](../terminal/pkg.generated.mbti)
is the public facade reference. Each sub-package also has its own generated
interface and `moon.pkg` import list.
