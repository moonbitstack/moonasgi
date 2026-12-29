// The message and scope dicts of the specification, as JSON.
//
// The seam carries a typed sum rather than the reference implementation's
// stringly-keyed dicts, but a log line, a trace viewer or a debug tool has to
// show what a reader of the specification expects to see. This module is that
// translation and nothing else: `Json(event)` is the dict the specification
// describes for that message, key for key, and `Event::kind` is its `type`.
//
// ASGI types its byte strings as bytes. JSON has no bytes, so they are written
// as latin-1 text — the same bijection `latin1_decode` uses for headers, one
// code point per byte, so nothing is lost on the way in or out.

///|
/// The specification's name for a message: `http.request`, `websocket.accept`,
/// `lifespan.shutdown.failed`. The `type` key of the dict `Json(event)` writes,
/// on its own — a log line, a metrics label or a match on the message family
/// without building the whole dict.
///
/// An `Other` message is named by the type the two sides agreed on, since that
/// is what it is.
pub fn Event::kind(self : Event) -> String {
  match self {
    HttpRequest(_) => "http.request"
    HttpDisconnect => "http.disconnect"
    HttpResponseStart(_) => "http.response.start"
    HttpResponseBody(_) => "http.response.body"
    HttpResponseInformational(_) => "http.response.informational"
    HttpResponseTrailers(_) => "http.response.trailers"
    HttpResponsePush(_) => "http.response.push"
    HttpResponsePathSend(_) => "http.response.pathsend"
    HttpResponseZeroCopySend(_) => "http.response.zerocopysend"
    HttpResponseDebug(_) => "http.response.debug"
    HttpResponseEarlyHint(_) => "http.response.early_hint"
    WebSocketConnect => "websocket.connect"
    WebSocketReceive(_) => "websocket.receive"
    WebSocketDisconnect(_) => "websocket.disconnect"
    WebSocketAccept(_) => "websocket.accept"
    WebSocketSendText(_) | WebSocketSendBytes(_) => "websocket.send"
    WebSocketClose(_) => "websocket.close"
    WebSocketHttpResponseStart(_) => "websocket.http.response.start"
    WebSocketHttpResponseBody(_) => "websocket.http.response.body"
    WebTransportConnect => "webtransport.connect"
    WebTransportAccept => "webtransport.accept"
    WebTransportReject(_) => "webtransport.reject"
    WebTransportStreamReceive(_) => "webtransport.stream.receive"
    WebTransportStreamSend(_) => "webtransport.stream.send"
    WebTransportStreamReset(_) => "webtransport.stream.reset"
    WebTransportDatagramReceive(_) => "webtransport.datagram.receive"
    WebTransportDatagramSend(_) => "webtransport.datagram.send"
    WebTransportClose(_) => "webtransport.close"
    LifespanStartup => "lifespan.startup"
    LifespanShutdown => "lifespan.shutdown"
    LifespanStartupComplete => "lifespan.startup.complete"
    LifespanStartupFailed(_) => "lifespan.startup.failed"
    LifespanShutdownComplete => "lifespan.shutdown.complete"
    LifespanShutdownFailed(_) => "lifespan.shutdown.failed"
    Other(type_~, ..) => type_
  }
}

///|
/// A byte string as the dict carries it: latin-1 text, one code point per byte.
fn bytes_text(bytes : Bytes) -> Json {
  Json::string(latin1_decode(bytes))
}

///|
/// A wire header list, `[["content-type", "text/plain"]]`, each pair a two-element
/// list in the order the specification writes it.
fn headers_value(headers : Array[(String, String)]) -> Json {
  Json::array(
    headers.map(fn(pair) {
      Json::array([Json::string(pair.0), Json::string(pair.1)])
    }),
  )
}

///|
/// A keyed object with `type` first, then the rest in the order the
/// specification lists them.
fn dict(type_ : String, fields : Array[(String, Json)]) -> Json {
  let out = Map([])
  out["type"] = Json::string(type_)
  for pair in fields {
    out[pair.0] = pair.1
  }
  Json::object(out)
}

///|
/// The dict of a scope or a message, shaped as the specification writes it.
///
/// `Json(event)` gives `{"type": "http.response.start", "status": 200,
/// "headers": [["content-type", "text/plain"]], "trailers": false}`, and
/// `Json(scope)` gives the scope dict with `asgi`, the connection metadata and
/// `extensions` in the specification's order. Byte strings are latin-1 text, so
/// `latin1_encode` turns one back into the bytes.
pub impl ToJson for Event with fn to_json(self) {
  match self {
    HttpRequest(body~, more_body~) =>
      dict(self.kind(), [
        ("body", bytes_text(body)),
        ("more_body", Json::boolean(more_body)),
      ])
    HttpDisconnect => dict(self.kind(), [])
    HttpResponseStart(status~, headers~, trailers~) =>
      dict(self.kind(), [
        ("status", integer(status)),
        ("headers", headers_value(headers)),
        ("trailers", Json::boolean(trailers)),
      ])
    HttpResponseBody(body~, more_body~) =>
      dict(self.kind(), [
        ("body", bytes_text(body)),
        ("more_body", Json::boolean(more_body)),
      ])
    HttpResponseInformational(status~, headers~) =>
      dict(self.kind(), [
        ("status", integer(status)),
        ("headers", headers_value(headers)),
      ])
    HttpResponseTrailers(headers~, more_trailers~) =>
      dict(self.kind(), [
        ("headers", headers_value(headers)),
        ("more_trailers", Json::boolean(more_trailers)),
      ])
    HttpResponsePush(path~, headers~) =>
      dict(self.kind(), [
        ("path", Json::string(path)),
        ("headers", headers_value(headers)),
      ])
    HttpResponsePathSend(path~) =>
      dict(self.kind(), [("path", Json::string(path))])
    // The specification calls the descriptor `file`; `offset` and `count` come
    // from the two-way form and are absent from the one-way one.
    HttpResponseZeroCopySend(fd~, offset~, count~, more_body~) =>
      dict(self.kind(), [
        ("file", integer(fd)),
        ("offset", optional(offset, integer64)),
        ("count", optional(count, integer64)),
        ("more_body", Json::boolean(more_body)),
      ])
    HttpResponseDebug(info~) => dict(self.kind(), [("info", info)])
    HttpResponseEarlyHint(links~) =>
      dict(self.kind(), [("links", Json::array(links.map(Json::string)))])
    WebSocketConnect => dict(self.kind(), [])
    // One of the two is `null`, as the specification's own example writes it.
    WebSocketReceive(text~, bytes~) =>
      dict(self.kind(), [
        ("text", optional(text, Json::string)),
        ("bytes", optional(bytes, bytes_text)),
      ])
    WebSocketDisconnect(code~, reason~) =>
      dict(self.kind(), [
        ("code", integer(code)),
        ("reason", optional(reason, Json::string)),
      ])
    WebSocketAccept(subprotocol~, headers~) =>
      dict(self.kind(), [
        ("subprotocol", optional(subprotocol, Json::string)),
        ("headers", headers_value(headers)),
      ])
    WebSocketSendText(text) =>
      dict(self.kind(), [("text", Json::string(text)), ("bytes", Json::null())])
    WebSocketSendBytes(bytes) =>
      dict(self.kind(), [("text", Json::null()), ("bytes", bytes_text(bytes))])
    WebSocketClose(code~, reason~) =>
      dict(self.kind(), [
        ("code", integer(code)),
        ("reason", Json::string(reason)),
      ])
    // The WebSocket denial response has no trailers in the specification: a
    // handshake is refused with a status, a header list and a body.
    WebSocketHttpResponseStart(status~, headers~, ..) =>
      dict(self.kind(), [
        ("status", integer(status)),
        ("headers", headers_value(headers)),
      ])
    WebSocketHttpResponseBody(body~, more_body~) =>
      dict(self.kind(), [
        ("body", bytes_text(body)),
        ("more_body", Json::boolean(more_body)),
      ])
    WebTransportConnect | WebTransportAccept => dict(self.kind(), [])
    WebTransportReject(status~, headers~) =>
      dict(self.kind(), [
        ("status", integer(status)),
        ("headers", headers_value(headers)),
      ])
    WebTransportStreamReceive(stream~, data~, more_body~)
    | WebTransportStreamSend(stream~, data~, more_body~) =>
      dict(self.kind(), [
        ("stream", integer64(stream)),
        ("data", bytes_text(data)),
        ("more_body", Json::boolean(more_body)),
      ])
    WebTransportStreamReset(stream~, code~) =>
      dict(self.kind(), [
        ("stream", integer64(stream)),
        ("code", integer64(code)),
      ])
    WebTransportDatagramReceive(data~) | WebTransportDatagramSend(data~) =>
      dict(self.kind(), [("data", bytes_text(data))])
    WebTransportClose(code~, reason~) =>
      dict(self.kind(), [
        ("code", integer64(code)),
        ("reason", Json::string(reason)),
      ])
    LifespanStartup
    | LifespanShutdown
    | LifespanStartupComplete
    | LifespanShutdownComplete => dict(self.kind(), [])
    LifespanStartupFailed(message=reason)
    | LifespanShutdownFailed(message=reason) =>
      dict(self.kind(), [("message", Json::string(reason))])
    // An agreed-on type is a dict of its own: its payload's keys sit beside
    // `type`, and a payload that is not an object goes under `payload` rather
    // than disappearing.
    Other(type_~, payload~) =>
      match payload {
        Object(fields) => {
          let out = Map([])
          out["type"] = Json::string(type_)
          for key, value in fields {
            if key != "type" {
              out[key] = value
            }
          }
          Json::object(out)
        }
        other => dict(type_, [("payload", other)])
      }
  }
}

///|
/// A number as JSON a reader recognises: `200`, not `200.000000`. `Double` holds
/// every `Int32` and every `Int64` up to 2^53 exactly, and the digits are written
/// from the integer rather than from the `Double`, so a large one stays right.
fn integer(value : Int32) -> Json {
  Json::number(value.to_double(), repr=value.to_string())
}

///|
/// A 64-bit integer serialized with exact decimal representation so offsets
/// larger than `2^31` (or `2^53`) never truncate in JSON snapshots.
fn integer64(value : Int64) -> Json {
  Json::number(value.to_double(), repr=value.to_string())
}

///|
/// A field the dict carries as `null` when the message did not set it.
fn[T] optional(value : T?, write : (T) -> Json) -> Json {
  match value {
    Some(v) => write(v)
    None => Json::null()
  }
}

///|
/// A `(host, port)` peer as the dict writes it: `["127.0.0.1", 8000]`, or `null`
/// when the transport did not report one.
fn peer(value : (String, Int32)?) -> Json {
  match value {
    Some(host_port) =>
      Json::array([Json::string(host_port.0), integer(host_port.1)])
    None => Json::null()
  }
}

///|
/// A listening `(host, port)` as the dict writes it, with the port optionally
/// unknown: `["127.0.0.1", 8000]` or `["127.0.0.1", null]`.
fn server_peer(value : (String, Int32?)?) -> Json {
  match value {
    Some(host_port) =>
      Json::array([Json::string(host_port.0), optional(host_port.1, integer)])
    None => Json::null()
  }
}

///|
pub extend Event with ToJson::{to_json}
