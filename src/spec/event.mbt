///|
/// A protocol event flowing between server and application, covering HTTP,
/// WebSocket, Lifespan, WebTransport, and standard ASGI extensions.
#derive(Eq, Debug)
pub(all) enum Event {
  HttpRequest(body~ : Bytes, more_body~ : Bool)
  HttpDisconnect
  HttpResponseStart(
    status~ : Int32,
    headers~ : Array[(String, String)],
    trailers~ : Bool,
  )
  HttpResponseBody(body~ : Bytes, more_body~ : Bool)
  // `http.response.informational` extension: any `1xx` response (`100`, `102`,
  // `103`, etc.) emitted before `HttpResponseStart`.
  HttpResponseInformational(status~ : Int32, headers~ : Array[(String, String)])
  HttpResponseTrailers(
    headers~ : Array[(String, String)],
    more_trailers~ : Bool,
  )
  HttpResponsePush(path~ : String, headers~ : Array[(String, String)])
  HttpResponsePathSend(path~ : String)
  // `http.response.zerocopysend` with 64-bit `offset` / `count` to support
  // files larger than 2 GiB.
  HttpResponseZeroCopySend(
    fd~ : Int32,
    offset~ : Int64?,
    count~ : Int64?,
    more_body~ : Bool,
  )
  HttpResponseDebug(info~ : Json)
  HttpResponseEarlyHint(links~ : Array[String])
  WebSocketConnect
  WebSocketReceive(text~ : String?, bytes~ : Bytes?)
  WebSocketDisconnect(code~ : Int32, reason~ : String?)
  WebSocketAccept(subprotocol~ : String?, headers~ : Array[(String, String)])
  WebSocketSendText(String)
  WebSocketSendBytes(Bytes)
  WebSocketClose(code~ : Int32, reason~ : String)
  WebSocketHttpResponseStart(
    status~ : Int32,
    headers~ : Array[(String, String)],
    trailers~ : Bool,
  )
  WebSocketHttpResponseBody(body~ : Bytes, more_body~ : Bool)
  WebTransportConnect
  WebTransportAccept
  WebTransportReject(status~ : Int32, headers~ : Array[(String, String)])
  WebTransportStreamReceive(stream~ : Int64, data~ : Bytes, more_body~ : Bool)
  WebTransportStreamSend(stream~ : Int64, data~ : Bytes, more_body~ : Bool)
  WebTransportStreamReset(stream~ : Int64, code~ : Int64)
  WebTransportDatagramReceive(data~ : Bytes)
  WebTransportDatagramSend(data~ : Bytes)
  WebTransportClose(code~ : Int64, reason~ : String)
  LifespanStartup
  LifespanShutdown
  LifespanStartupComplete
  LifespanStartupFailed(message~ : String)
  LifespanShutdownComplete
  LifespanShutdownFailed(message~ : String)
  Other(type_~ : String, payload~ : Json)
}

///|
/// Pull the next inbound event.
pub type Receive = async () -> Event

///|
/// Push an outbound event.
pub type Send = async (Event) -> Unit

///|
/// The load-bearing ASGI callable: `(scope, receive, send)`.
pub type AsgiApp = async (Scope, Receive, Send) -> Unit

///|
pub extend Event with Eq::{not_equal, equal}

///|
pub extend Event with Debug::{to_repr}
