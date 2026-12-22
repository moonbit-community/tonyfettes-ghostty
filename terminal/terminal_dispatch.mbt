///|
fn Terminal::apply(self : Terminal, action : @vt.StreamAction) -> Bool {
  match action {
    Print(codepoint) => {
      self.print(codepoint)
      true
    }
    PrintRepeat(count) => {
      self.print_repeat(count)
      true
    }
    Bell => {
      self.bell()
      true
    }
    Backspace => {
      self.cursor_left(@vt.CursorMovement::new(1))
      true
    }
    CarriageReturn => {
      self.carriage_return()
      true
    }
    Linefeed => {
      self.linefeed()
      true
    }
    Index => {
      self.index()
      true
    }
    NextLine => {
      self.index()
      self.carriage_return()
      true
    }
    ReverseIndex => {
      self.reverse_index()
      true
    }
    Enquiry => {
      self.report_enquiry()
      true
    }
    ProtectedModeOff => {
      self.protected_state.set(Off)
      true
    }
    ProtectedModeIso => {
      self.protected_state.set(Iso)
      true
    }
    ProtectedModeDec => {
      self.protected_state.set(Dec)
      true
    }
    ActiveStatusDisplay(display) => {
      self.display_state.set_status_display(display)
      true
    }
    MouseShape(shape) => {
      self.display_state.set_mouse_shape(shape)
      true
    }
    ColorOperation(command) => {
      self.apply_color_operation(command)
      true
    }
    KittyColorReport(command) => {
      self.apply_kitty_color_report(command)
      true
    }
    InvokeCharset(charset) => {
      self.charset.invoke(charset.bank(), charset.charset(), charset.locking())
      true
    }
    ConfigureCharset(charset) => {
      self.charset.configure(charset.slot(), charset.charset())
      true
    }
    SaveCursor => {
      self.save_cursor()
      true
    }
    RestoreCursor => {
      self.restore_cursor()
      true
    }
    SetMode(mode) => {
      self.set_mode(mode, true)
      true
    }
    ResetMode(mode) => {
      self.set_mode(mode, false)
      true
    }
    SaveMode(mode) => {
      self.modes = self.modes.save(mode)
      true
    }
    RestoreMode(mode) => {
      self.set_mode(mode, self.modes.saved_value(mode))
      true
    }
    RequestMode(mode) => {
      self.request_mode(mode)
      true
    }
    RequestModeUnknown(tag) => {
      self.request_mode_unknown(tag)
      true
    }
    CursorUp(movement) => {
      self.cursor_up(movement)
      true
    }
    CursorDown(movement) => {
      self.cursor_down(movement)
      true
    }
    CursorLeft(movement) => {
      self.cursor_left(movement)
      true
    }
    CursorRight(movement) => {
      self.cursor_right(movement)
      true
    }
    CursorCol(movement) => {
      self.screen.cursor.set_cursor_pos(
        self.screen.cursor.y() + 1,
        movement_count(movement),
        self.modes.get(Origin),
      )
      true
    }
    CursorRow(movement) => {
      self.screen.cursor.set_cursor_pos(
        movement_count(movement),
        self.screen.cursor.x() + 1,
        self.modes.get(Origin),
      )
      true
    }
    CursorColRelative(movement) => {
      self.screen.cursor.set_cursor_pos(
        self.screen.cursor.y() + 1,
        saturated_request(
          self.screen.cursor.x().to_int() + 1 + movement_count_int(movement),
        ),
        self.modes.get(Origin),
      )
      true
    }
    CursorRowRelative(movement) => {
      self.screen.cursor.set_cursor_pos(
        saturated_request(
          self.screen.cursor.y().to_int() + 1 + movement_count_int(movement),
        ),
        self.screen.cursor.x() + 1,
        self.modes.get(Origin),
      )
      true
    }
    CursorPos(position) => {
      self.screen.cursor.set_cursor_pos(
        position.row(),
        position.col(),
        self.modes.get(Origin),
      )
      true
    }
    CursorStyle(style) => {
      self.modes = self.modes.set(
        CursorBlinking,
        self.screen.cursor.apply_cursor_style(style),
      )
      true
    }
    SetAttribute(attribute) => {
      self.set_attribute(attribute)
      true
    }
    TabSet => {
      self.tabstops.set(self.screen.cursor.x())
      true
    }
    TabClearCurrent => {
      self.tabstops.unset(self.screen.cursor.x())
      true
    }
    TabClearAll => {
      self.tabstops.reset(0)
      true
    }
    TabReset => {
      self.tabstops.reset(8)
      true
    }
    HorizontalTab(count) => {
      self.horizontal_tab(count)
      true
    }
    HorizontalTabBack(count) => {
      self.horizontal_tab_back(count)
      true
    }
    TopAndBottomMargin(margin) => {
      self.screen.cursor.set_top_and_bottom_margin(
        margin.top_left(),
        margin.bottom_right(),
        self.modes.get(Origin),
      )
      true
    }
    LeftAndRightMargin(margin) => {
      self.screen.cursor.set_left_and_right_margin(
        self.modes.get(EnableLeftAndRightMargin),
        margin.top_left(),
        margin.bottom_right(),
        self.modes.get(Origin),
      )
      true
    }
    LeftAndRightMarginAmbiguous => {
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
    ModifyKeyFormat(format) => {
      self.input_flags.apply_modify_key_format(format)
      true
    }
    MouseShiftCapture(enabled) => {
      self.input_flags.set_mouse_shift_capture(enabled)
      true
    }
    SizeReport(style) => {
      self.report_size(style)
      true
    }
    TitlePush(_) => true
    TitlePop(_) => true
    Xtversion => {
      self.report_xtversion()
      true
    }
    WindowTitle(title) => {
      self.window_title(title)
      true
    }
    ClipboardContents(_) => true
    ReportPwd(_) => true
    ShowDesktopNotification(_) => true
    ProgressReport(_) => true
    EraseDisplayBelow(protected_req) => {
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        Below,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    EraseDisplayAbove(protected_req) => {
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        Above,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    EraseDisplayComplete(protected_req) => {
      self.screen.grid.erase_display(
        self.screen.cursor,
        self.current_style,
        Complete,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    EraseDisplayScrollback(protected_req) => {
      ignore(protected_req)
      self.screen.scrollback.clear_history()
      self.scrollback_cleared = true
      true
    }
    EraseDisplayScrollComplete(protected_req) => {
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
    EraseLineRight(protected_req) => {
      self.screen.grid.erase_line(
        self.screen.cursor,
        self.current_style,
        Right,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    EraseLineLeft(protected_req) => {
      self.screen.grid.erase_line(
        self.screen.cursor,
        self.current_style,
        Left,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    EraseLineComplete(protected_req) => {
      self.screen.grid.erase_line(
        self.screen.cursor,
        self.current_style,
        Complete,
        self.protected_state.mode(),
        protected_req,
      )
      true
    }
    EraseLineRightUnlessPendingWrap(protected_req) => {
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
    DeleteChars(count) => {
      self.screen.grid.delete_chars(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    EraseChars(count) => {
      self.screen.grid.erase_chars(
        self.screen.cursor,
        self.current_style,
        self.protected_state.mode(),
        count,
      )
      true
    }
    InsertLines(count) => {
      self.screen.grid.insert_lines(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    InsertBlanks(count) => {
      self.screen.grid.insert_blanks(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    DeleteLines(count) => {
      self.screen.grid.delete_lines(
        self.screen.cursor,
        self.current_style,
        count,
      )
      true
    }
    ScrollUp(count) => {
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
    ScrollDown(count) => {
      if self.active_screen == Primary &&
        self.screen.cursor.top_margin() == 0 &&
        self.screen.cursor.bottom_margin() == self.screen.grid.rows() - 1 &&
        self.screen.cursor.left_margin() == 0 &&
        self.screen.cursor.right_margin() == self.screen.grid.cols() - 1 {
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
    Decaln => {
      self.decaln()
      true
    }
    FullReset => {
      self.full_reset()
      true
    }
    StartHyperlink(link) => {
      self.hyperlink.start(link.uri(), link.id())
      true
    }
    EndHyperlink => {
      self.hyperlink.end()
      true
    }
    SemanticPrompt(prompt) => {
      self.apply_semantic_prompt(prompt)
      true
    }
    KittyKeyboardPush(flags) => {
      self.kitty_keyboard.push(flags)
      true
    }
    KittyKeyboardPop(count) => {
      self.kitty_keyboard.pop(count)
      true
    }
    KittyKeyboardSet(flags) => {
      self.kitty_keyboard.set(flags)
      true
    }
    KittyKeyboardSetOr(flags) => {
      self.kitty_keyboard.set_or(flags)
      true
    }
    KittyKeyboardSetNot(flags) => {
      self.kitty_keyboard.set_not(flags)
      true
    }
    DeviceAttributes(request) => {
      self.report_device_attributes(request)
      true
    }
    DeviceStatus(request) => {
      self.device_status(request)
      true
    }
    KittyKeyboardQuery => {
      self.query_kitty_keyboard()
      true
    }
    DcsHook(_) => true
    DcsPut(_) => true
    DcsUnhook => true
    ApcStart | ApcPut(_) | ApcEnd => true
  }
}
