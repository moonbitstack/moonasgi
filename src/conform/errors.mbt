///|
/// Why an outbound event stream is malformed.
#derive(Eq)
pub(all) enum EventOrderError {
  // HTTP response ordering.
  BodyBeforeStart
  DuplicateResponseStart
  EarlyHintAfterStart
  InformationalAfterStart
  InvalidInformationalStatus
  BodyAfterComplete
  UnexpectedTrailers
  TrailersBeforeBody
  MissingResponseStart
  IncompleteBody
  MissingTrailers
  EventAfterComplete
  DebugAfterStart
  DuplicateDebug
  PushBeforeStart
  PathSendMixedWithBody
  IllegalResponseHeader
  // WebSocket ordering.
  FrameBeforeAccept
  DuplicateAccept
  EventAfterClose
  DenialBodyBeforeStart
  DenialAfterAccept
  AcceptAfterDenial
  IncompleteDenial
  MissingHandshakeReply
  // Lifespan ordering.
  DuplicateLifespanReply
  ShutdownBeforeStartup
  // Wrong message set for this scope.
  NonResponseEvent
}

///|
/// A one-line human description of the violation.
pub fn EventOrderError::describe(self : EventOrderError) -> String {
  match self {
    BodyBeforeStart => "response body before http.response.start"
    DuplicateResponseStart => "a second http.response.start"
    EarlyHintAfterStart => "http.response.early_hint after the response started"
    InformationalAfterStart =>
      "http.response.informational after the response started"
    InvalidInformationalStatus =>
      "http.response.informational status outside 100..199"
    BodyAfterComplete => "a body message after the response was complete"
    UnexpectedTrailers =>
      "http.response.trailers when start did not promise them"
    TrailersBeforeBody => "http.response.trailers before the body was complete"
    MissingResponseStart => "stream ended with no http.response.start"
    IncompleteBody => "stream ended before a final body (more_body was true)"
    MissingTrailers => "start promised trailers but none were sent"
    EventAfterComplete => "an event after the response was fully sent"
    DebugAfterStart => "http.response.debug after http.response.start"
    DuplicateDebug => "a second http.response.debug"
    PushBeforeStart => "http.response.push before http.response.start"
    PathSendMixedWithBody =>
      "http.response.pathsend mixed with http.response.body"
    IllegalResponseHeader =>
      "a pseudo-header, or sec-websocket-protocol on an accept, in a response header list"
    FrameBeforeAccept => "a websocket frame before websocket.accept"
    DuplicateAccept => "a second websocket.accept"
    EventAfterClose => "an event after the websocket was closed"
    DenialBodyBeforeStart => "websocket.http.response.body before its start"
    DenialAfterAccept =>
      "websocket.http.response after the handshake was accepted"
    AcceptAfterDenial => "websocket.accept after a denial response started"
    IncompleteDenial => "a denial response with no final body"
    MissingHandshakeReply =>
      "the connect was never answered (accept/close/deny)"
    DuplicateLifespanReply => "a second reply to the same lifespan phase"
    ShutdownBeforeStartup => "a shutdown reply before the startup reply"
    NonResponseEvent => "an event from the wrong message set for this scope"
  }
}

///|
pub extend EventOrderError with Eq::{not_equal, equal}
