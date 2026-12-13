// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Standard Server-Sent Events media type (`text/event-stream`).
pub let media_type : String = @sse.media_type

///|
/// Build SSE response headers (`content-type: text/event-stream; charset=utf-8`
/// and `cache-control: no-cache`) followed by any `extra` headers.
pub fn headers(
  extra~ : Array[(String, String)] = [],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = [
    ("content-type", @sse.media_type + "; charset=utf-8"),
    ("cache-control", "no-cache"),
  ]
  for pair in extra {
    out.push(pair)
  }
  out
}

///|
/// Send `HttpResponseStart` with SSE headers.
pub async fn start(
  send : async (@spec.Event) -> Unit,
  status~ : Int32 = 200,
  extra~ : Array[(String, String)] = [],
) -> Unit {
  send(
    @spec.Event::HttpResponseStart(
      status~,
      headers=headers(extra~),
      trailers=false,
    ),
  )
}

///|
/// Encode and send a single `@sse.Event` frame as `HttpResponseBody`.
pub async fn push(
  send : async (@spec.Event) -> Unit,
  event : @sse.Event,
  more_body~ : Bool = true,
) -> Unit {
  let wire = @utf8.encode(event.encode()[:])
  send(@spec.Event::HttpResponseBody(body=wire, more_body~))
}

///|
/// Close an SSE response stream by sending an empty terminal `HttpResponseBody`.
pub async fn finish(send : async (@spec.Event) -> Unit) -> Unit {
  send(@spec.Event::HttpResponseBody(body=b"", more_body=false))
}

///|
/// Send a complete SSE response from `events` and close the stream.
pub async fn respond(
  send : async (@spec.Event) -> Unit,
  events : ArrayView[@sse.Event],
  status~ : Int32 = 200,
  extra~ : Array[(String, String)] = [],
) -> Unit {
  start(send, status~, extra~)
  for ev in events {
    push(send, ev, more_body=true)
  }
  finish(send)
}

///|
/// Decode an SSE response body using `moonhttp/sse`'s incremental parser.
pub fn parse_body(body : BytesView, raw~ : Bool = false) -> Array[@sse.Event] {
  let parser = @sse.Parser::new(raw~)
  let out : Array[@sse.Event] = []
  for ev in parser.push_bytes(body) {
    out.push(ev)
  }
  for ev in parser.finish() {
    out.push(ev)
  }
  out
}
