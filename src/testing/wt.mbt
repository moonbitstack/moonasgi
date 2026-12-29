///|
/// An interactive WebTransport session opened by `Client::webtransport`.
pub struct WtSession {
  comm : Communicator
  mut closed : Bool
}

///|
/// Send bytes on a WebTransport stream.
pub async fn WtSession::send_stream(
  self : WtSession,
  stream~ : Int64,
  data : Bytes,
  more_body~ : Bool = false,
) -> Unit {
  self.comm.send(WebTransportStreamReceive(stream~, data~, more_body~))
}

///|
/// Send an unreliable WebTransport datagram.
pub async fn WtSession::send_datagram(self : WtSession, data : Bytes) -> Unit {
  self.comm.send(WebTransportDatagramReceive(data~))
}

///|
/// Receive the next outbound event from the WebTransport application.
pub async fn WtSession::receive(self : WtSession) -> @spec.Event {
  let ev = self.comm.receive()
  if ev is WebTransportClose(..) {
    self.closed = true
  }
  ev
}

///|
/// Close the WebTransport session.
pub async fn WtSession::close(
  self : WtSession,
  code~ : Int64 = 0L,
  reason~ : String = "",
) -> Unit {
  if !self.closed {
    self.closed = true
    self.comm.send(WebTransportClose(code~, reason~))
  }
}

///|
/// Open a WebTransport session to `path` and drive `body` against the accepted
/// `WtSession`.
pub async fn[X] Client::webtransport(
  self : Client,
  path~ : String,
  body : async (WtSession) -> X,
  headers~ : Array[(String, String)] = [],
) -> X {
  let (p, q) = @spec.split_target(path)
  let scope = @spec.WebTransportScope::new(
    path=p,
    query_string=@utf8.encode(q),
    root_path=self.root_path,
    headers=[..self.base_headers, ..headers],
    client?=self.client,
    server?=self.server,
    extensions=self.extensions.enable_webtransport(),
    state=self.state.copy(),
  )
  communicate(self.app, WebTransport(scope), timeout=self.timeout, c => {
    c.send(WebTransportConnect)
    match c.receive() {
      WebTransportAccept => {
        let session : WtSession = { comm: c, closed: false, }
        let x = body(session)
        if !session.closed {
          session.close()
        }
        ignore(c.drain())
        x
      }
      WebTransportReject(status~, headers~) =>
        raise Denied(
          @client.reassemble([
            HttpResponseStart(status~, headers~, trailers=false),
            HttpResponseBody(body=b"", more_body=false),
          ]),
        )
      WebTransportClose(code~, reason~) =>
        raise Closed(status=code.to_int(), reason~)
      e => raise Unexpected(e)
    }
  })
}
