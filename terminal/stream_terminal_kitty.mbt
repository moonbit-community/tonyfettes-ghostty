///|
pub fn StreamTerminal::kitty_graphics(self : StreamTerminal) -> @kitty.Graphics {
  let bridge = self.bridge()
  let screen = self.active_screen()
  let storage = bridge.screen_storage(screen)
  storage.kitty_graphics.view(screen~, metrics=fn() {
    let live = bridge.screen_storage(screen)
    @kitty.ScreenMetrics::new(
      grid=live.grid,
      scrollback=live.scrollback,
      width_px=bridge.width_px,
      height_px=bridge.height_px,
    )
  })
}

///|
fn StreamTerminalBridgeState::handle_apc_end(
  self : StreamTerminalBridgeState,
) -> Unit {
  match self.apc_handler.end() {
    Some(Kitty(command)) => {
      let result = self.screen.kitty_graphics.execute(
        command,
        grid=self.screen.grid,
        scrollback=self.screen.scrollback,
        cursor_x=self.screen.cursor.x(),
        cursor_y=self.screen.cursor.y(),
        width_px=self.width_px,
        height_px=self.height_px,
        decode_png?=self.host.decode_png,
      )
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
    None => ()
  }
}
