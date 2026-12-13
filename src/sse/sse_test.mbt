// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "sse::headers sets content-type and cache-control" {
  let h = @sse.headers(extra=[("x-stream", "1")])
  assert_eq(h[0], ("content-type", "text/event-stream; charset=utf-8"))
  assert_eq(h[1], ("cache-control", "no-cache"))
  assert_eq(h[2], ("x-stream", "1"))
}

///|
async test "sse::respond emits ASGI frames and round-trips via parse_body" {
  let emitted : Array[@spec.Event] = []
  let send : async (@spec.Event) -> Unit = fn(ev) { emitted.push(ev) }
  let evs = [
    @hsse.Event::new(data="hello", id="1"),
    @hsse.Event::new(data="world", kind="update"),
  ]
  @sse.respond(send, evs[:])
  assert_eq(emitted.length(), 4)
  assert_true(emitted[0] is @spec.Event::HttpResponseStart(status=200, ..))
  let buf : Array[Byte] = []
  for ev in emitted {
    match ev {
      @spec.Event::HttpResponseBody(body~, ..) =>
        for b in body {
          buf.push(b)
        }
      _ => ()
    }
  }
  let raw = Bytes::from_array(buf[:])
  let parsed = @sse.parse_body(raw[:])
  assert_eq(parsed.length(), 2)
  assert_eq(parsed[0].data, "hello")
  assert_eq(parsed[0].id, Some("1"))
  assert_eq(parsed[1].kind, Some("update"))
  assert_eq(parsed[1].data, "world")
}
