///|
/// Handshake decision for a WebTransport session connect event.
#derive(Eq, Debug)
pub(all) enum WtAccept {
  Accept
  Reject(status~ : Int32, headers~ : Array[(String, String)])
  Close(code~ : Int64, reason~ : String)
}

///|
/// Inbound WebTransport data unit delivered after handshake acceptance.
#derive(Eq, Debug)
pub(all) enum WtStreamEvent {
  Stream(stream~ : Int64, data~ : Bytes, more_body~ : Bool)
  Datagram(data~ : Bytes)
}

///|
/// Outbound WebTransport frame emitted by a handler.
#derive(Eq, Debug)
pub(all) enum WtSend {
  SendStream(stream~ : Int64, data~ : Bytes, more_body~ : Bool)
  ResetStream(stream~ : Int64, code~ : Int64)
  SendDatagram(data~ : Bytes)
  Close(code~ : Int64, reason~ : String)
}

///|
/// Convert a `WtSend` into its wire `@spec.Event`.
pub fn WtSend::to_event(self : WtSend) -> @spec.Event {
  match self {
    SendStream(stream~, data~, more_body~) =>
      WebTransportStreamSend(stream~, data~, more_body~)
    ResetStream(stream~, code~) => WebTransportStreamReset(stream~, code~)
    SendDatagram(data~) => WebTransportDatagramSend(data~)
    Close(code~, reason~) => WebTransportClose(code~, reason~)
  }
}

///|
/// Pure handler for a W3C WebTransport session (HTTP/3 streams + datagrams).
pub(all) struct WebTransportHandler {
  on_connect : (@spec.WebTransportScope) -> WtAccept
  on_event : (WtStreamEvent) -> Array[WtSend]
  on_close : (Int64, String) -> Unit
}

///|
/// Build a `WebTransportHandler` with optional event and close callbacks.
pub fn WebTransportHandler::new(
  on_connect~ : (@spec.WebTransportScope) -> WtAccept,
  on_event~ : (WtStreamEvent) -> Array[WtSend] = fn(_ev) { [] },
  on_close~ : (Int64, String) -> Unit = fn(_code, _reason) { () },
) -> WebTransportHandler {
  { on_connect, on_event, on_close, }
}

///|
/// An echo handler that accepts every session and echoes streams and datagrams.
pub fn WebTransportHandler::echo() -> WebTransportHandler {
  WebTransportHandler::new(on_connect=fn(_scope) { Accept }, on_event=fn(ev) {
    match ev {
      Stream(stream~, data~, more_body~) =>
        [SendStream(stream~, data~, more_body~)]
      Datagram(data~) => [SendDatagram(data~)]
    }
  })
}

///|
/// Drive a `WebTransportHandler` synchronously over materialized inbound events.
pub fn wt_run(
  handler : WebTransportHandler,
  scope : @spec.Scope,
  inbound : Array[@spec.Event],
) -> Array[@spec.Event] {
  let wt = match scope {
    WebTransport(s) => s
    _ => return []
  }
  let out : Array[@spec.Event] = []
  let mut accepted = false
  let mut closed = false
  for ev in inbound {
    if closed {
      break
    }
    match ev {
      WebTransportConnect =>
        match (handler.on_connect)(wt) {
          Accept => {
            accepted = true
            out.push(WebTransportAccept)
          }
          Reject(status~, headers~) => {
            out.push(WebTransportReject(status~, headers~))
            closed = true
          }
          Close(code~, reason~) => {
            out.push(WebTransportClose(code~, reason~))
            closed = true
          }
        }
      WebTransportStreamReceive(stream~, data~, more_body~) =>
        if accepted {
          for reply in (handler.on_event)(Stream(stream~, data~, more_body~)) {
            out.push(reply.to_event())
            if reply is Close(..) {
              closed = true
              break
            }
          }
        }
      WebTransportDatagramReceive(data~) =>
        if accepted {
          for reply in (handler.on_event)(Datagram(data~)) {
            out.push(reply.to_event())
            if reply is Close(..) {
              closed = true
              break
            }
          }
        }
      WebTransportClose(code~, reason~) => {
        (handler.on_close)(code, reason)
        closed = true
      }
      _ => ()
    }
  }
  out
}

///|
/// Lift a `WebTransportHandler` onto an async `@spec.AsgiApp`.
pub fn wt_run_app(handler : WebTransportHandler) -> @spec.AsgiApp {
  (scope, receive, send) => {
    let wt = match scope {
      WebTransport(s) => s
      _ => return
    }
    let mut accepted = false
    while true {
      match receive() {
        WebTransportConnect =>
          match (handler.on_connect)(wt) {
            Accept => {
              accepted = true
              send(WebTransportAccept)
            }
            Reject(status~, headers~) => {
              send(WebTransportReject(status~, headers~))
              return
            }
            Close(code~, reason~) => {
              send(WebTransportClose(code~, reason~))
              return
            }
          }
        WebTransportStreamReceive(stream~, data~, more_body~) =>
          if accepted {
            for reply in (handler.on_event)(Stream(stream~, data~, more_body~)) {
              send(reply.to_event())
              if reply is Close(..) {
                return
              }
            }
          }
        WebTransportDatagramReceive(data~) =>
          if accepted {
            for reply in (handler.on_event)(Datagram(data~)) {
              send(reply.to_event())
              if reply is Close(..) {
                return
              }
            }
          }
        WebTransportClose(code~, reason~) => {
          (handler.on_close)(code, reason)
          return
        }
        _ => return
      }
    }
  }
}

///|
pub extend WtAccept with Eq::{not_equal, equal}

///|
pub extend WtAccept with Debug::{to_repr}

///|
pub extend WtStreamEvent with Eq::{not_equal, equal}

///|
pub extend WtStreamEvent with Debug::{to_repr}

///|
pub extend WtSend with Eq::{not_equal, equal}

///|
pub extend WtSend with Debug::{to_repr}
