///|
pub fn Terminal::kitty_graphics(self : Terminal) -> @kitty.Graphics {
  let screen = self.active_screen()
  let storage = self.screen_storage(screen)
  storage.kitty_graphics.view(
    screen~,
    metrics=fn() {
      let live = self.screen_storage(screen)
      @kitty.ScreenMetrics::new(
        grid=live.grid,
        scrollback=live.scrollback,
        width_px=self.width_px,
        height_px=self.height_px,
      )
    },
    mediums=self.host.kitty_mediums,
  )
}

///|
fn Terminal::apply_kitty_exec_result(
  self : Terminal,
  result : @kitty.ExecResult,
) -> Unit {
  if result.response() is Some(encoded) {
    self.write_pty(encoded)
  }
  if result.cursor_advance() is Some(advance) {
    for _ in 0..<advance.index_rows() {
      self.index()
    }
    if self.screen.scrollback.pin_x(advance.pin()) is Some(x) {
      let target_col = (x.to_int() + advance.cols().reinterpret_as_int() + 1).to_uint16()
      self.screen.cursor.set_cursor_pos(
        self.screen.cursor.y() + 1,
        target_col,
        false,
      )
    }
  }
}

///|
fn Terminal::handle_apc_command(
  self : Terminal,
  command : @kitty.ApcCommand?,
  allow_suspend~ : Bool = false,
) -> @kitty.PendingMedium? {
  match command {
    Some(Kitty(command)) => {
      let mediums = if allow_suspend {
        self.host.kitty_mediums
      } else {
        @kitty.MediumSupport::none()
      }
      match
        self.screen.kitty_graphics.execute_step(
          command,
          grid=self.screen.grid,
          scrollback=self.screen.scrollback,
          cursor_x=self.screen.cursor.x(),
          cursor_y=self.screen.cursor.y(),
          width_px=self.width_px,
          height_px=self.height_px,
          mediums~,
        ) {
        Done(result) => {
          self.apply_kitty_exec_result(result)
          None
        }
        NeedMedium(pending) => Some(pending)
      }
    }
    None => None
  }
}

///|
fn Terminal::complete_kitty_medium(
  self : Terminal,
  pending : @kitty.PendingMedium,
  data : Bytes,
) -> Unit {
  let result = self.screen.kitty_graphics.complete_medium(
    pending,
    data,
    grid=self.screen.grid,
    scrollback=self.screen.scrollback,
    cursor_x=self.screen.cursor.x(),
    cursor_y=self.screen.cursor.y(),
    width_px=self.width_px,
    height_px=self.height_px,
  )
  self.apply_kitty_exec_result(result)
}

///|
fn Terminal::fail_kitty_medium(
  self : Terminal,
  pending : @kitty.PendingMedium,
  error : @kitty.MediumError,
) -> Unit {
  let result = self.screen.kitty_graphics.fail_medium(
    pending,
    error,
    scrollback=self.screen.scrollback,
  )
  self.apply_kitty_exec_result(result)
}
