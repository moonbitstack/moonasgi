///|
/// The materialised result of driving a WebSocket connection in-process.
#derive(Eq, Debug)
pub(all) struct WsTestSession {
  accepted : Bool
  subprotocol : String?
  accept_headers : Array[(String, String)]
  messages : Array[@ws.WsMessage]
  closed : Bool
  close_code : Int32?
  close_reason : String?
  denial : TestResponse?
}

///|
/// First accept-response header matching `name`.
pub fn WsTestSession::header(self : WsTestSession, name : String) -> String? {
  for pair in self.accept_headers {
    if pair.0 == name {
      return Some(pair.1)
    }
  }
  None
}

///|
/// The server→client messages that were text frames.
pub fn WsTestSession::texts(self : WsTestSession) -> Array[String] {
  let out : Array[String] = []
  for m in self.messages {
    match m {
      Text(t) => out.push(t)
      Binary(_) => ()
    }
  }
  out
}

///|
fn reassemble_ws(events : Array[@spec.Event]) -> WsTestSession {
  let mut accepted = false
  let mut subprotocol : String? = None
  let mut accept_headers : Array[(String, String)] = []
  let messages : Array[@ws.WsMessage] = []
  let mut closed = false
  let mut close_code : Int32? = None
  let mut close_reason : String? = None
  let mut had_denial = false
  let mut denial_status = 0
  let mut denial_headers : Array[(String, String)] = []
  let denial_body = Buffer()
  for ev in events {
    match ev {
      WebSocketAccept(subprotocol=sp, headers=h) => {
        accepted = true
        subprotocol = sp
        accept_headers = h
      }
      WebSocketSendText(t) => messages.push(Text(t))
      WebSocketSendBytes(b) => messages.push(Binary(b))
      WebSocketClose(code~, reason~) => {
        closed = true
        close_code = Some(code)
        close_reason = Some(reason)
      }
      WebSocketHttpResponseStart(status~, headers~, ..) => {
        had_denial = true
        denial_status = status
        denial_headers = headers
      }
      WebSocketHttpResponseBody(body~, more_body=_) =>
        denial_body.write_bytesview(body[:])
      _ => ()
    }
  }
  let denial : TestResponse? = if had_denial {
    Some({
      status: denial_status,
      headers: denial_headers,
      body: denial_body.to_bytes(),
      trailers: [],
      pushes: [],
      pathsend: None,
      zerocopysend: None,
      debug: [],
      early_hints: [],
      informational: [],
    })
  } else {
    None
  }
  {
    accepted,
    subprotocol,
    accept_headers,
    messages,
    closed,
    close_code,
    close_reason,
    denial,
  }
}

///|
fn ws_inbound(
  messages : Array[@ws.WsMessage],
  disconnect : Int32?,
) -> Array[@spec.Event] {
  let out : Array[@spec.Event] = [WebSocketConnect]
  for m in messages {
    match m {
      Text(t) => out.push(WebSocketReceive(text=Some(t), bytes=None))
      Binary(b) => out.push(WebSocketReceive(text=None, bytes=Some(b)))
    }
  }
  match disconnect {
    Some(c) => out.push(WebSocketDisconnect(code=c, reason=None))
    None => ()
  }
  out
}

///|
/// The materialised result of driving a WebTransport session in-process.
#derive(Eq, Debug)
pub(all) struct WtTestSession {
  accepted : Bool
  rejected_status : Int32?
  rejected_headers : Array[(String, String)]
  streams : Array[(Int64, Bytes, Bool)]
  resets : Array[(Int64, Int64)]
  datagrams : Array[Bytes]
  closed : Bool
  close_code : Int64?
  close_reason : String?
}

///|
fn reassemble_wt(events : Array[@spec.Event]) -> WtTestSession {
  let mut accepted = false
  let mut rejected_status : Int32? = None
  let mut rejected_headers : Array[(String, String)] = []
  let streams : Array[(Int64, Bytes, Bool)] = []
  let resets : Array[(Int64, Int64)] = []
  let datagrams : Array[Bytes] = []
  let mut closed = false
  let mut close_code : Int64? = None
  let mut close_reason : String? = None
  for ev in events {
    match ev {
      WebTransportAccept => accepted = true
      WebTransportReject(status~, headers~) => {
        rejected_status = Some(status)
        rejected_headers = headers
        closed = true
      }
      WebTransportStreamSend(stream~, data~, more_body~) =>
        streams.push((stream, data, more_body))
      WebTransportStreamReset(stream~, code~) => resets.push((stream, code))
      WebTransportDatagramSend(data~) => datagrams.push(data)
      WebTransportClose(code~, reason~) => {
        closed = true
        close_code = Some(code)
        close_reason = Some(reason)
      }
      _ => ()
    }
  }
  {
    accepted,
    rejected_status,
    rejected_headers,
    streams,
    resets,
    datagrams,
    closed,
    close_code,
    close_reason,
  }
}

///|
fn wt_inbound(
  events : Array[@wt.WtStreamEvent],
  close : (Int64, String)?,
) -> Array[@spec.Event] {
  let out : Array[@spec.Event] = [WebTransportConnect]
  for ev in events {
    match ev {
      Stream(stream~, data~, more_body~) =>
        out.push(WebTransportStreamReceive(stream~, data~, more_body~))
      Datagram(data~) => out.push(WebTransportDatagramReceive(data~))
    }
  }
  match close {
    Some((code, reason)) => out.push(WebTransportClose(code~, reason~))
    None => ()
  }
  out
}

///|
pub extend WsTestSession with Eq::{not_equal, equal}

///|
pub extend WsTestSession with Debug::{to_repr}

///|
pub extend WtTestSession with Eq::{not_equal, equal}

///|
pub extend WtTestSession with Debug::{to_repr}
