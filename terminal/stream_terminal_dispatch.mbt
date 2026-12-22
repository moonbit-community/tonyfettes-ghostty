///|
fn StreamTerminalBridgeState::apply(
  self : StreamTerminalBridgeState,
  action : @stream.StreamAction,
) -> Bool {
  match action {
    StreamPrint(codepoint) => {
      self.print(codepoint)
      true
    }
    StreamPrintRepeat(count) => {
      self.print_repeat(count)
      true
    }
    StreamBell => {
      self.bell()
      true
    }
    StreamBackspace => {
      self.cursor_left(CursorMovement(1))
      true
    }
    StreamCarriageReturn => {
      self.carriage_return()
      true
    }
    StreamLinefeed => {
      self.linefeed()
      true
    }
    StreamIndex => {
      self.index()
      true
    }
    StreamNextLine => {
      self.index()
      self.carriage_return()
      true
    }
    StreamReverseIndex => {
      self.reverse_index()
      true
    }
    StreamEnquiry => {
      self.report_enquiry()
      true
    }
    StreamProtectedModeOff => {
      self.protected_state.set(Off)
      true
    }
    StreamProtectedModeIso => {
      self.protected_state.set(Iso)
      true
    }
    StreamProtectedModeDec => {
      self.protected_state.set(Dec)
      true
    }
    StreamActiveStatusDisplay(display) => {
      self.display_state.set_status_display(display)
      true
    }
    StreamMouseShape(shape) => {
      self.display_state.set_mouse_shape(shape)
      true
    }
    StreamColorOperation(command) => {
      self.apply_color_operation(command)
      true
    }
    StreamKittyColorReport(command) => {
      self.apply_kitty_color_report(command)
      true
    }
    StreamInvokeCharset(charset) => {
      self.charset.invoke(charset.bank, charset.charset, charset.locking)
      true
    }
    StreamConfigureCharset(charset) => {
      self.charset.configure(charset.slot, charset.charset)
      true
    }
    StreamSaveCursor => {
      self.save_cursor()
      true
    }
    StreamRestoreCursor => {
      self.restore_cursor()
      true
    }
    StreamSetMode(mode) => {
      self.set_mode(mode, true)
      true
    }
    StreamResetMode(mode) => {
      self.set_mode(mode, false)
      true
    }
    StreamSaveMode(mode) => {
      self.modes = self.modes.save(mode)
      true
    }
    StreamRestoreMode(mode) => {
      self.set_mode(mode, self.modes.saved_value(mode))
      true
    }
    StreamRequestMode(mode) => {
      self.request_mode(mode)
      true
    }
    StreamRequestModeUnknown(tag) => {
      self.request_mode_unknown(tag)
      true
    }
    StreamCursorUp(movement) => {
      self.cursor_up(movement)
      true
    }
    StreamCursorDown(movement) => {
      self.cursor_down(movement)
      true
    }
    StreamCursorLeft(movement) => {
      self.cursor_left(movement)
      true
    }
    StreamCursorRight(movement) => {
      self.cursor_right(movement)
      true
    }
    StreamCursorCol(movement) => {
      self.screen.cursor.set_cursor_pos(
        self.screen.cursor.y() + 1,
        movement_count(movement),
        self.modes.get(Origin),
      )
      true
    }
    StreamCursorRow(movement) => {
      self.screen.cursor.set_cursor_pos(
        movement_count(movement),
        self.screen.cursor.x() + 1,
        self.modes.get(Origin),
      )
      true
    }
    StreamCursorColRelative(movement) => {
      self.screen.cursor.set_cursor_pos(
        self.screen.cursor.y() + 1,
        saturated_request(
          self.screen.cursor.x().to_int() + 1 + movement_count_int(movement),
        ),
        self.modes.get(Origin),
      )
      true
    }
    StreamCursorRowRelative(movement) => {
      self.screen.cursor.set_cursor_pos(
        saturated_request(
          self.screen.cursor.y().to_int() + 1 + movement_count_int(movement),
        ),
        self.screen.cursor.x() + 1,
        self.modes.get(Origin),
      )
      true
    }
    StreamCursorPos(position) => {
      self.screen.cursor.set_cursor_pos(
        position.row,
        position.col,
        self.modes.get(Origin),
      )
      true
    }
    StreamCursorStyle(style) => {
      self.modes = self.modes.set(
        CursorBlinking,
        self.screen.cursor.apply_cursor_style(style),
      )
      true
    }
    StreamSetAttribute(attribute) => {
      self.set_attribute(attribute)
      true
    }
    StreamTabSet => {
      self.tabstops.set(self.screen.cursor.x())
      true
    }
    StreamTabClearCurrent => {
      self.tabstops.unset(self.screen.cursor.x())
      true
    }
    StreamTabClearAll => {
      self.tabstops.reset(0)
      true
    }
    StreamTabReset => {
      self.tabstops.reset(8)
      true
    }
    StreamHorizontalTab(count) => {
      self.horizontal_tab(count)
      true
    }
    StreamHorizontalTabBack(count) => {
      self.horizontal_tab_back(count)
      true
    }
    StreamTopAndBottomMargin(margin) => {
      self.screen.cursor.set_top_and_bottom_margin(
        margin.top_left,
        margin.bottom_right,
        self.modes.get(Origin),
      )
      true
    }
    StreamLeftAndRightMargin(margin) => {
      self.screen.cursor.set_left_and_right_margin(
        self.modes.get(EnableLeftAndRightMargin),
        margin.top_left,
        margin.bottom_right,
        self.modes.get(Origin),
      )
      true
    }
    StreamLeftAndRightMarginAmbiguous => {
      if self.modes.get(EnableLeftAndRightMargin) {
        self.screen.cursor.set_left_and_right_margin(
          true,
          0,
          0,
          self.modes.get(Origin),
        )
      } else {
        self.save_cursor()
      }
      true
    }
    StreamModifyKeyFormat(format) => {
      self.input_flags.apply_modify_key_format(format)
      true
    }
    StreamMouseShiftCapture(enabled) => {
      self.input_flags.set_mouse_shift_capture(enabled)
      true
    }
    StreamSizeReport(style) => {
      self.report_size(style)
      true
    }
    StreamTitlePush(_) => true
    StreamTitlePop(_) => true
    StreamXtversion => {
      self.report_xtversion()
      true
    }
    StreamWindowTitle(title) => {
      self.window_title(title)
      true
    }
    StreamClipboardContents(_) => true
    StreamReportPwd(_) => true
    StreamShowDesktopNotification(_) => true
    StreamProgressReport(_) => true
    StreamEraseDisplayBelow(protected_req) => {
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        Below,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseDisplayAbove(protected_req) => {
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        Above,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseDisplayComplete(protected_req) => {
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        Complete,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseDisplayScrollback(protected_req) => {
      ignore(protected_req)
      self.screen.scrollback.clear_history()
      self.scrollback_cleared = true
      true
    }
    StreamEraseDisplayScrollComplete(protected_req) => {
      self.screen.scrollback.clear_history()
      self.scrollback_cleared = true
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        ScrollComplete,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseLineRight(protected_req) => {
      self.screen.grid.erase_line(
        self.screen.cursor,
        self.current_style,
        Right,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseLineLeft(protected_req) => {
      self.screen.grid.erase_line(
        self.screen.cursor,
        self.current_style,
        Left,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseLineComplete(protected_req) => {
      self.screen.grid.erase_line(
        self.screen.cursor,
        self.current_style,
        Complete,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    StreamEraseLineRightUnlessPendingWrap(protected_req) => {
      if !self.screen.cursor.pending_wrap() {
        self.screen.grid.erase_line(
          self.screen.cursor,
          self.current_style,
          Right,
          self.protected_state.mode(),
          protected_req,
        )
      }
      true
    }
    StreamDeleteChars(count) => {
      self.screen.grid.delete_chars(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    StreamEraseChars(count) => {
      self.screen.grid.erase_chars(
        self.screen.cursor,
        self.current_style,
        self.protected_state.mode(),
        count,
      )
      true
    }
    StreamInsertLines(count) => {
      self.screen.grid.insert_lines(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    StreamInsertBlanks(count) => {
      self.screen.grid.insert_blanks(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    StreamDeleteLines(count) => {
      self.screen.grid.delete_lines(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    StreamScrollUp(count) => {
      if self.primary_top_scroll_region_captures_scrollback() {
        self.screen.scrollback.capture_top_scroll_region_up(
          self.screen.grid,
          self.screen.cursor.bottom_margin().to_int(),
          count.to_int(),
        )
      }
      self.screen.grid.scroll_up(self.screen.cursor, self.current_style, count)
      true
    }
    StreamScrollDown(count) => {
      if self.active_screen == Primary &&
        self.screen.cursor.top_margin() == 0 &&
        self.screen.cursor.bottom_margin() == self.screen.grid.rows - 1 &&
        self.screen.cursor.left_margin() == 0 &&
        self.screen.cursor.right_margin() == self.screen.grid.cols - 1 {
        self.screen.scrollback.capture_full_screen_scroll_down(
          self.screen.grid,
          count.to_int(),
        )
      }
      self.screen.grid.scroll_down(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    StreamDecaln => {
      self.decaln()
      true
    }
    StreamFullReset => {
      self.full_reset()
      true
    }
    StreamStartHyperlink(link) => {
      self.hyperlink.start(link.uri(), link.id())
      true
    }
    StreamEndHyperlink => {
      self.hyperlink.end()
      true
    }
    StreamSemanticPrompt(prompt) => {
      self.apply_semantic_prompt(prompt)
      true
    }
    StreamKittyKeyboardPush(flags) => {
      self.kitty_keyboard.push(flags)
      true
    }
    StreamKittyKeyboardPop(count) => {
      self.kitty_keyboard.pop(count)
      true
    }
    StreamKittyKeyboardSet(flags) => {
      self.kitty_keyboard.set(flags)
      true
    }
    StreamKittyKeyboardSetOr(flags) => {
      self.kitty_keyboard.set_or(flags)
      true
    }
    StreamKittyKeyboardSetNot(flags) => {
      self.kitty_keyboard.set_not(flags)
      true
    }
    StreamDeviceAttributes(request) => {
      self.report_device_attributes(request)
      true
    }
    StreamDeviceStatus(request) => {
      self.device_status(request)
      true
    }
    StreamKittyKeyboardQuery => {
      self.query_kitty_keyboard()
      true
    }
    StreamDcsHook(_) => true
    StreamDcsPut(_) => true
    StreamDcsUnhook => true
    StreamApcStart => {
      self.apc_handler.start()
      true
    }
    StreamApcPut(value) => {
      self.apc_handler.feed(value)
      true
    }
    StreamApcEnd => {
      self.handle_apc_end()
      true
    }
  }
}
