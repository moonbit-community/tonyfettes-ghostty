///|
test "kitty graphics command/parses opaque AST fields not yet consumed by executor" {
  guard parse_command_bytes(b"a=q,t=s,f=100,S=12,O=3,i=7,I=8,p=4,o=z;QUFBQQ==")
    is Some(query) else {
    fail("expected kitty query parse")
  }
  guard query.quiet == No else { fail("expected default quiet mode") }
  guard query.control is Query(value) &&
    value.format == Png &&
    value.medium == SharedMemory &&
    value.size == 12U &&
    value.offset == 3U &&
    value.image_id == 7U &&
    value.image_number == 8U &&
    value.placement_id == 4U &&
    value.compression == ZlibDeflate else {
    fail("expected parsed query control")
  }
  guard query.data == b"AAAA" else { fail("expected decoded query payload") }

  guard parse_command_bytes(b"a=t,f=32,t=f") is Some(file_cmd) &&
    file_cmd.control is Transmit(file_tx) &&
    file_tx.format == Rgba &&
    file_tx.medium == File &&
    parse_command_bytes(b"a=t,t=t") is Some(temp_cmd) &&
    temp_cmd.control is Transmit(temp_tx) &&
    temp_tx.medium == TemporaryFile else {
    fail("expected file and temporary-file medium parsing")
  }

  guard parse_command_bytes(
      b"a=p,i=9,p=2,x=4,y=5,w=6,h=7,X=8,Y=9,c=10,r=11,C=1,U=1,P=12,Q=13,H=-2,V=-3,z=-4",
    )
    is Some(display_command) else {
    fail("expected kitty display parse")
  }
  guard display_command.control is Display(display) &&
    display.image_id == 9U &&
    display.placement_id == 2U &&
    display.x == 4U &&
    display.y == 5U &&
    display.width == 6U &&
    display.height == 7U &&
    display.x_offset == 8U &&
    display.y_offset == 9U &&
    display.columns == 10U &&
    display.rows == 11U &&
    display.cursor_movement == None &&
    display.virtual_placement &&
    display.parent_id == 12U &&
    display.parent_placement_id == 13U &&
    display.horizontal_offset == -2 &&
    display.vertical_offset == -3 &&
    display.z == -4 else {
    fail("expected parsed display fields")
  }

  guard parse_command_bytes(b"a=p,I=8,C=0,U=0") is Some(default_display_cmd) &&
    default_display_cmd.control is Display(default_display) &&
    default_display.image_number == 8U &&
    default_display.cursor_movement == After &&
    !default_display.virtual_placement else {
    fail("expected explicit default display fields")
  }

  guard parse_command_bytes(b"a=f") is Some(unsupported_action_command) &&
    unsupported_action_command.control is Unsupported(b'f') else {
    fail("expected unsupported action tag")
  }
}

///|
test "kitty graphics command/delete parser covers all selector families" {
  guard parse_command_bytes(b"a=d,d=a")
    is Some({ control: Delete(All(false)), .. }) &&
    parse_command_bytes(b"a=d,d=A") is Some({ control: Delete(All(true)), .. }) &&
    parse_command_bytes(b"a=d,d=c")
    is Some({ control: Delete(IntersectCursor(false)), .. }) &&
    parse_command_bytes(b"a=d,d=C")
    is Some({ control: Delete(IntersectCursor(true)), .. }) &&
    parse_command_bytes(b"a=d,d=f")
    is Some({ control: Delete(AnimationFrames(false)), .. }) &&
    parse_command_bytes(b"a=d,d=F")
    is Some({ control: Delete(AnimationFrames(true)), .. }) else {
    fail("expected all, cursor, and animation delete selectors")
  }

  guard parse_command_bytes(b"a=d,d=i,i=1,p=2")
    is Some({ control: Delete(Id(id_val)), .. }) &&
    !id_val.delete &&
    id_val.image_id == 1U &&
    id_val.placement_id == 2U &&
    parse_command_bytes(b"a=d,d=I,i=1")
    is Some({ control: Delete(Id(del_id_val)), .. }) &&
    del_id_val.delete &&
    del_id_val.image_id == 1U else {
    fail("expected delete-by-id selectors")
  }

  guard parse_command_bytes(b"a=d,d=n,I=5")
    is Some({ control: Delete(Newest(n_val)), .. }) &&
    !n_val.delete &&
    n_val.image_number == 5U &&
    parse_command_bytes(b"a=d,d=N,I=5,p=2")
    is Some({ control: Delete(Newest(del_n_val)), .. }) &&
    del_n_val.delete &&
    del_n_val.image_number == 5U &&
    del_n_val.placement_id == 2U else {
    fail("expected newest delete selectors")
  }

  guard parse_command_bytes(b"a=d,d=p,x=3,y=4")
    is Some({ control: Delete(IntersectCell(cell_val)), .. }) &&
    !cell_val.delete &&
    cell_val.x == 3U &&
    cell_val.y == 4U &&
    parse_command_bytes(b"a=d,d=P,x=3,y=4")
    is Some({ control: Delete(IntersectCell(del_cell_val)), .. }) &&
    del_cell_val.delete &&
    del_cell_val.x == 3U &&
    del_cell_val.y == 4U else {
    fail("expected intersect-cell delete selectors")
  }

  guard parse_command_bytes(b"a=d,d=q,x=3,y=4,z=-1")
    is Some({ control: Delete(IntersectCellZ(cz_val)), .. }) &&
    !cz_val.delete &&
    cz_val.x == 3U &&
    cz_val.y == 4U &&
    cz_val.z == -1 &&
    parse_command_bytes(b"a=d,d=Q,x=3,y=4,z=-1")
    is Some({ control: Delete(IntersectCellZ(del_cz_val)), .. }) &&
    del_cz_val.delete &&
    del_cz_val.x == 3U &&
    del_cz_val.y == 4U &&
    del_cz_val.z == -1 else {
    fail("expected intersect-cell-z delete selectors")
  }

  guard parse_command_bytes(b"a=d,d=R,x=1,y=3")
    is Some({ control: Delete(Range(range_val)), .. }) &&
    range_val.delete &&
    range_val.first == 1U &&
    range_val.last == 3U else {
    fail("expected range delete selector")
  }

  guard parse_command_bytes(b"a=d,d=x,x=8")
    is Some({ control: Delete(Column(col_val)), .. }) &&
    !col_val.delete &&
    col_val.x == 8U &&
    parse_command_bytes(b"a=d,d=X,x=8")
    is Some({ control: Delete(Column(del_col_val)), .. }) &&
    del_col_val.delete &&
    del_col_val.x == 8U &&
    parse_command_bytes(b"a=d,d=y,y=9")
    is Some({ control: Delete(Row(row_val)), .. }) &&
    !row_val.delete &&
    row_val.y == 9U &&
    parse_command_bytes(b"a=d,d=Y,y=9")
    is Some({ control: Delete(Row(del_row_val)), .. }) &&
    del_row_val.delete &&
    del_row_val.y == 9U &&
    parse_command_bytes(b"a=d,d=z,z=-2")
    is Some({ control: Delete(Z(z_val)), .. }) &&
    !z_val.delete &&
    z_val.z == -2 &&
    parse_command_bytes(b"a=d,d=Z,z=-2")
    is Some({ control: Delete(Z(del_z_val)), .. }) &&
    del_z_val.delete &&
    del_z_val.z == -2 else {
    fail("expected column, row, and z delete selectors")
  }
}
