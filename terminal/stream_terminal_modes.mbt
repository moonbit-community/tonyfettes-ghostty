///|
priv enum ScreenMode {
  Mode47
  Mode1047
  Mode1049
}

///|
fn StreamTerminalBridgeState::load_active_screen(
  self : StreamTerminalBridgeState,
  screen : @pagelist.TerminalScreen,
) -> Unit {
  self.screen = self.screen_storage(screen)
  self.active_screen = screen
}

///|
fn StreamTerminalBridgeState::switch_active_screen(
  self : StreamTerminalBridgeState,
  screen : @pagelist.TerminalScreen,
) -> Bool {
  if self.active_screen == screen {
    return false
  }

  self.load_active_screen(screen)
  true
}

///|
fn StreamTerminalBridgeState::copy_cursor_between_screens(
  self : StreamTerminalBridgeState,
  from : @pagelist.TerminalScreen,
  to : @pagelist.TerminalScreen,
) -> Unit {
  let source = self.screen_storage(from).cursor
  let target = self.screen_storage(to).cursor
  target.x = min_int(source.x().to_int(), target.columns.to_int() - 1).to_uint16()
  target.y = min_int(source.y().to_int(), target.rows.to_int() - 1).to_uint16()
  target.visual_style = source.visual_style()
  target.pending_wrap = source.pending_wrap()
  target.top_margin = source.top_margin()
  target.bottom_margin = min_int(
    source.bottom_margin().to_int(),
    target.rows.to_int() - 1,
  ).to_uint16()
  target.left_margin = source.left_margin()
  target.right_margin = min_int(
    source.right_margin().to_int(),
    target.columns.to_int() - 1,
  ).to_uint16()
}

///|
fn StreamTerminalBridgeState::clear_active_screen(
  self : StreamTerminalBridgeState,
) -> Unit {
  self.screen.kitty_graphics.full_reset(self.screen.scrollback)
  self.screen.grid.full_reset()
  self.screen.scrollback.full_reset(self.screen.grid.rows)
  // `full_reset` minted fresh intern tables and installed one persistent grid
  // over the now-blank active-page arrays. Reacquire that object so prints and
  // RenderState use the same fresh table identities; the old grid was normalized
  // before replacement, so no row-order state is lost.
  self.screen.grid = self.screen.scrollback.active_grid()
  // Wiping the screen also wipes the per-row OSC 133 markers, so the active
  // screen's semantic state machine must reset too — otherwise a reused
  // alternate screen keeps seen()=true and reports a phantom output zone.
  self.screen.semantic.full_reset()
}

///|
fn StreamTerminalBridgeState::switch_screen_mode(
  self : StreamTerminalBridgeState,
  mode : ScreenMode,
  enabled : Bool,
) -> Unit {
  match mode {
    Mode47 => ()
    Mode1047 =>
      if !enabled && self.active_screen == Alternate {
        self.clear_active_screen()
      }
    Mode1049 => if enabled { self.save_cursor() }
  }

  let from = self.active_screen
  let to = if enabled { @pagelist.TerminalScreen::Alternate } else { Primary }
  let changed = self.switch_active_screen(to)
  match mode {
    Mode47 | Mode1047 =>
      if changed {
        self.copy_cursor_between_screens(from, to)
      }
    Mode1049 =>
      if enabled {
        self.clear_active_screen()
        if changed {
          self.copy_cursor_between_screens(from, to)
        }
      } else {
        self.restore_cursor()
      }
  }
}

///|
fn StreamTerminalBridgeState::set_mode(
  self : StreamTerminalBridgeState,
  mode : @mode.Mode,
  enabled : Bool,
) -> Unit {
  self.modes = self.modes.set(mode, enabled)
  match mode {
    Origin => self.screen.cursor.set_cursor_pos(1, 1, self.modes.get(Origin))
    EnableLeftAndRightMargin =>
      if !enabled {
        self.reset_left_and_right_margin()
      }
    SaveCursor =>
      if enabled {
        self.save_cursor()
      } else {
        self.restore_cursor()
      }
    AltScreenLegacy => self.switch_screen_mode(Mode47, enabled)
    AltScreen => self.switch_screen_mode(Mode1047, enabled)
    AltScreenSaveCursorClearEnter => self.switch_screen_mode(Mode1049, enabled)
    MouseEventX10 => self.mouse_event = if enabled { X10 } else { None }
    MouseEventNormal => self.mouse_event = if enabled { Normal } else { None }
    MouseEventButton => self.mouse_event = if enabled { Button } else { None }
    MouseEventAny => self.mouse_event = if enabled { Any } else { None }
    MouseFormatUtf8 => self.mouse_format = if enabled { Utf8 } else { X10 }
    MouseFormatSgr => self.mouse_format = if enabled { Sgr } else { X10 }
    MouseFormatUrxvt => self.mouse_format = if enabled { Urxvt } else { X10 }
    MouseFormatSgrPixels =>
      self.mouse_format = if enabled { SgrPixels } else { X10 }
    _ => ()
  }
}

///|
fn StreamTerminalBridgeState::reset_left_and_right_margin(
  self : StreamTerminalBridgeState,
) -> Unit {
  let x = self.screen.cursor.x()
  let y = self.screen.cursor.y()
  let pending_wrap = self.screen.cursor.pending_wrap()
  self.screen.cursor.set_left_and_right_margin(
    true,
    1,
    DefaultColumns,
    self.modes.get(Origin),
  )
  self.screen.cursor.set_cursor_pos(y + 1, x + 1, false)
  self.screen.cursor.set_pending_wrap(pending_wrap)
}
