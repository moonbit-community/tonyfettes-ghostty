///|
fn bench_apc(handler : @kitty.ApcHandler, payload : BytesView) -> Unit {
  handler.start()
  handler.feed_slice(payload)
  handler.end() |> ignore
}

///|
test (b : @bench.T) {
  let handler = @kitty.ApcHandler::new()

  // Full transmit-and-display header (15 keys) with a temp-file path payload.
  let tx_display_file : BytesView = b"Ga=T,t=f,f=32,i=1,p=1,s=1920,v=1080,c=80,r=24,x=0,y=0,w=1920,h=1080,z=-1,q=2;L3RtcC90dHktZ3JhcGhpY3MtcHJvdG9jb2wtaW1n"
  b.bench(name="tx_display_file_15keys", fn() {
    b.keep(bench_apc(handler, tx_display_file))
  })

  // Display command exercising all 18 control keys and empty payload.
  let display_full : BytesView = b"Ga=p,i=9,p=2,x=4,y=5,w=6,h=7,X=8,Y=9,c=10,r=11,C=1,U=1,P=12,Q=13,H=-2,V=-3,z=-4;"
  b.bench(name="display_full_18keys", fn() {
    b.keep(bench_apc(handler, display_full))
  })

  // Delete command with signed z-index.
  let delete_z : BytesView = b"Ga=d,d=Q,x=12,y=24,z=-1;"
  b.bench(name="delete_cell_z", fn() { b.keep(bench_apc(handler, delete_z)) })

  // External shared-memory query probe.
  let query_shm : BytesView = b"Ga=q,t=s,f=32,i=31,s=1,v=1;L2tpdHR5LXNobS0x"
  b.bench(name="query_shm", fn() { b.keep(bench_apc(handler, query_shm)) })

  // Direct continuation chunk (minimal header).
  let chunk : BytesView = b"Gm=1;QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFB"
  b.bench(name="direct_chunk", fn() { b.keep(bench_apc(handler, chunk)) })
}
