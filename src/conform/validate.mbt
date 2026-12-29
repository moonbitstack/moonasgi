///|
/// Whether a response header list carries something the spec forbids there: an HTTP/2
/// pseudo-header, which a server synthesises from the response itself and an
/// application must never set.
fn has_pseudo_header(headers : Array[(String, String)]) -> Bool {
  for kv in headers {
    if kv.0.length() > 0 && kv.0[0] == ':' {
      return true
    }
  }
  false
}

///|
/// Validate the outbound event stream an application emits for an http request,
/// against ASGI's http response ordering: at most one `HttpResponseStart`, no
/// body or pathsend/zerocopysend before it, early hints only ahead of it, a body
/// stream that terminates once (`more_body: false`), trailers only when the start
/// promised them and only after the body completes, and nothing after the
/// response is fully sent. `HttpResponseDebug` must come once and before the start;
/// `HttpResponsePush` only after it; `HttpResponsePathSend` cannot be mixed with a
/// body. Returns the first violation, or `None` for a well-formed complete response.
pub fn validate_http_response(events : Array[@spec.Event]) -> EventOrderError? {
  let mut started = false
  let mut complete = false
  let mut trailers_promised = false
  let mut trailers_done = false
  let mut debug_sent = false
  let mut body_seen = false
  for ev in events {
    let finished = complete && (!trailers_promised || trailers_done)
    match ev {
      HttpResponseDebug(..) => {
        if started {
          return Some(DebugAfterStart)
        }
        if debug_sent {
          return Some(DuplicateDebug)
        }
        debug_sent = true
      }
      HttpResponseEarlyHint(..) =>
        if started {
          return Some(EarlyHintAfterStart)
        }
      HttpResponseInformational(status~, headers~) => {
        if started {
          return Some(InformationalAfterStart)
        }
        if status < 100 || status > 199 {
          return Some(InvalidInformationalStatus)
        }
        if has_pseudo_header(headers) {
          return Some(IllegalResponseHeader)
        }
      }
      HttpResponseStart(trailers~, headers~, ..) => {
        if started {
          return Some(DuplicateResponseStart)
        }
        if has_pseudo_header(headers) {
          return Some(IllegalResponseHeader)
        }
        started = true
        trailers_promised = trailers
      }
      HttpResponseBody(more_body~, ..) => {
        if !started {
          return Some(BodyBeforeStart)
        }
        if complete {
          return Some(BodyAfterComplete)
        }
        body_seen = true
        if !more_body {
          complete = true
        }
      }
      HttpResponseZeroCopySend(more_body~, ..) => {
        if !started {
          return Some(BodyBeforeStart)
        }
        if complete {
          return Some(BodyAfterComplete)
        }
        if !more_body {
          complete = true
        }
      }
      HttpResponsePathSend(..) => {
        if !started {
          return Some(BodyBeforeStart)
        }
        if complete {
          return Some(BodyAfterComplete)
        }
        if body_seen {
          return Some(PathSendMixedWithBody)
        }
        complete = true
      }
      HttpResponsePush(headers~, ..) => {
        if !started {
          return Some(PushBeforeStart)
        }
        if has_pseudo_header(headers) {
          return Some(IllegalResponseHeader)
        }
        if finished {
          return Some(EventAfterComplete)
        }
      }
      HttpResponseTrailers(more_trailers~, ..) => {
        if !trailers_promised {
          return Some(UnexpectedTrailers)
        }
        if !complete {
          return Some(TrailersBeforeBody)
        }
        if trailers_done {
          return Some(EventAfterComplete)
        }
        if !more_trailers {
          trailers_done = true
        }
      }
      // A message type the two ends agreed on privately; the spec's ordering
      // rules say nothing about it, so it neither breaks nor advances the stream.
      Other(..) => ()
      _ => return Some(NonResponseEvent)
    }
  }
  if !started {
    return Some(MissingResponseStart)
  }
  if !complete {
    return Some(IncompleteBody)
  }
  if trailers_promised && !trailers_done {
    return Some(MissingTrailers)
  }
  None
}

///|
/// Validate the outbound event stream an application emits for a websocket
/// connection, against ASGI's handshake ordering: the connect must be answered
/// with an `WebSocketAccept`, a `WebSocketClose`, or a denial
/// (`WebSocketHttpResponseStart` + body); frames are only legal once accepted;
/// nothing follows a close or a completed denial; a denial cannot mix with an
/// accept. Returns the first violation, or `None` for a well-formed stream.
pub fn validate_ws_response(events : Array[@spec.Event]) -> EventOrderError? {
  let mut accepted = false
  let mut closed = false
  let mut denial_started = false
  let mut denial_complete = false
  for ev in events {
    if closed || denial_complete {
      return Some(EventAfterClose)
    }
    match ev {
      WebSocketAccept(headers~, ..) => {
        if accepted {
          return Some(DuplicateAccept)
        }
        if denial_started {
          return Some(AcceptAfterDenial)
        }
        // The chosen subprotocol travels in `subprotocol`, so setting the header
        // as well would let the two disagree.
        for kv in headers {
          if kv.0.to_lower() == "sec-websocket-protocol" ||
            has_pseudo_header([kv]) {
            return Some(IllegalResponseHeader)
          }
        }
        accepted = true
      }
      WebSocketSendText(_) | WebSocketSendBytes(_) =>
        if !accepted {
          return Some(FrameBeforeAccept)
        }
      WebSocketClose(..) => closed = true
      WebSocketHttpResponseStart(..) => {
        if accepted {
          return Some(DenialAfterAccept)
        }
        if denial_started {
          return Some(DuplicateResponseStart)
        }
        denial_started = true
      }
      WebSocketHttpResponseBody(more_body~, ..) => {
        if !denial_started {
          return Some(DenialBodyBeforeStart)
        }
        if !more_body {
          denial_complete = true
        }
      }
      // A message type the two ends agreed on privately; the spec's ordering
      // rules say nothing about it, so it neither breaks nor advances the stream.
      Other(..) => ()
      _ => return Some(NonResponseEvent)
    }
  }
  if denial_started && !denial_complete {
    return Some(IncompleteDenial)
  }
  if not_answered(accepted, closed, denial_started) {
    return Some(MissingHandshakeReply)
  }
  None
}

///|
/// Whether a websocket connect went unanswered — no accept, no close, no denial.
fn not_answered(accepted : Bool, closed : Bool, denial_started : Bool) -> Bool {
  !accepted && !closed && !denial_started
}

///|
/// Validate the outbound replies an application emits for a lifespan run: a
/// startup reply (`LifespanStartupComplete` / `LifespanStartupFailed`) before a
/// shutdown reply (`LifespanShutdownComplete` / `LifespanShutdownFailed`), each
/// phase answered at most once. Returns the first violation, or `None`.
pub fn validate_lifespan_replies(
  events : Array[@spec.Event],
) -> EventOrderError? {
  let mut startup_replied = false
  let mut shutdown_replied = false
  for ev in events {
    match ev {
      LifespanStartupComplete | LifespanStartupFailed(..) => {
        if startup_replied {
          return Some(DuplicateLifespanReply)
        }
        startup_replied = true
      }
      LifespanShutdownComplete | LifespanShutdownFailed(..) => {
        if !startup_replied {
          return Some(ShutdownBeforeStartup)
        }
        if shutdown_replied {
          return Some(DuplicateLifespanReply)
        }
        shutdown_replied = true
      }
      // A message type the two ends agreed on privately; the spec's ordering
      // rules say nothing about it, so it neither breaks nor advances the stream.
      Other(..) => ()
      _ => return Some(NonResponseEvent)
    }
  }
  None
}

///|
/// Validate the outbound event stream an application emits for a WebTransport
/// session: the connect must be answered with `WebTransportAccept`,
/// `WebTransportReject`, or `WebTransportClose`; stream and datagram frames are
/// only valid after acceptance; nothing may follow a close or rejection.
pub fn validate_wt_events(events : Array[@spec.Event]) -> EventOrderError? {
  let mut accepted = false
  let mut closed = false
  for ev in events {
    if closed {
      return Some(EventAfterClose)
    }
    match ev {
      WebTransportAccept => {
        if accepted {
          return Some(DuplicateAccept)
        }
        accepted = true
      }
      WebTransportReject(headers~, ..) => {
        if accepted {
          return Some(DenialAfterAccept)
        }
        if has_pseudo_header(headers) {
          return Some(IllegalResponseHeader)
        }
        closed = true
      }
      WebTransportStreamSend(..)
      | WebTransportStreamReset(..)
      | WebTransportDatagramSend(..) =>
        if !accepted {
          return Some(FrameBeforeAccept)
        }
      WebTransportClose(..) => closed = true
      Other(..) => ()
      _ => return Some(NonResponseEvent)
    }
  }
  if !accepted && !closed {
    return Some(MissingHandshakeReply)
  }
  None
}

///|
/// Validate an outbound event stream against the ordering rules for its scope,
/// dispatching to the http / websocket / webtransport / lifespan validator.
pub fn validate_events(
  scope : @spec.Scope,
  events : Array[@spec.Event],
) -> EventOrderError? {
  match scope {
    Http(_) => validate_http_response(events)
    WebSocket(_) => validate_ws_response(events)
    WebTransport(_) => validate_wt_events(events)
    Lifespan(_) => validate_lifespan_replies(events)
  }
}

///|
/// Check an inbound event an application is about to act on. ASGI requires exactly
/// one of `bytes` or `text` to be set on a `websocket.receive`, and a frame that sets
/// neither, or both, is a server bug the application should not have to guess about.
/// Returns `None` for a well-formed event.
pub fn validate_inbound(event : @spec.Event) -> EventOrderError? {
  match event {
    WebSocketReceive(text~, bytes~) =>
      match (text, bytes) {
        (None, None) => Some(NonResponseEvent)
        (Some(_), Some(_)) => Some(NonResponseEvent)
        _ => None
      }
    _ => None
  }
}
