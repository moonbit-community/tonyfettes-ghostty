///|
pub fn Terminal::kitty_graphics(self : Terminal) -> @kitty.Graphics {
  let screen = self.active_screen()
  let storage = self.screen_storage(screen)
  storage.kitty_graphics.view(screen~, metrics=fn() {
    let live = self.screen_storage(screen)
    @kitty.ScreenMetrics::new(
      grid=live.grid,
      scrollback=live.scrollback,
      width_px=self.width_px,
      height_px=self.height_px,
    )
  })
}

///|
fn Terminal::handle_apc_command(
  self : Terminal,
  command : @kitty.ApcCommand?,
) -> Unit {
  match command {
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
