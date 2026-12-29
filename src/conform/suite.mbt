///|
/// The outcome of the ASGI 3.0 conformance harness.
#derive(Eq)
pub(all) struct ConformanceReport {
  total : Int32
  passed : Int32
  failures : Array[String]
}

///|
/// Whether every conformance check passed (no failures recorded).
pub fn ConformanceReport::ok(self : ConformanceReport) -> Bool {
  self.failures.length() == 0
}

///|
/// One of each `@spec.Event` variant, distinct payloads.
fn all_event_variants() -> Array[@spec.Event] {
  [
    HttpRequest(body=b"body", more_body=true),
    HttpDisconnect,
    @spec.HttpResponseStart(status=200, headers=[("a", "b")], trailers=false),
    @spec.HttpResponseBody(body=b"x", more_body=false),
    @spec.HttpResponseInformational(status=103, headers=[("link", "</a>")]),
    @spec.HttpResponseTrailers(headers=[("t", "v")], more_trailers=false),
    HttpResponsePush(path="/p", headers=[]),
    HttpResponsePathSend(path="/f"),
    HttpResponseZeroCopySend(
      fd=7,
      offset=Some(5_000_000_000L),
      count=Some(16L),
      more_body=false,
    ),
    HttpResponseDebug(info=Json({ "trace": "abc" })),
    HttpResponseEarlyHint(links=["</a>; rel=preload"]),
    WebSocketConnect,
    WebSocketReceive(text=Some("hi"), bytes=None),
    WebSocketDisconnect(code=1000, reason=Some("bye")),
    @spec.WebSocketAccept(subprotocol=Some("chat"), headers=[]),
    WebSocketSendText("hi"),
    WebSocketSendBytes(b"hi"),
    WebSocketClose(code=1001, reason="bye"),
    @spec.WebSocketHttpResponseStart(status=403, headers=[], trailers=false),
    WebSocketHttpResponseBody(body=b"no", more_body=false),
    WebTransportConnect,
    WebTransportAccept,
    WebTransportReject(status=403, headers=[]),
    WebTransportStreamReceive(stream=0L, data=b"in", more_body=false),
    WebTransportStreamSend(stream=0L, data=b"out", more_body=false),
    WebTransportStreamReset(stream=0L, code=1L),
    WebTransportDatagramReceive(data=b"d-in"),
    WebTransportDatagramSend(data=b"d-out"),
    WebTransportClose(code=0L, reason="ok"),
    LifespanStartup,
    LifespanShutdown,
    LifespanStartupComplete,
    LifespanStartupFailed(message="boom"),
    LifespanShutdownComplete,
    LifespanShutdownFailed(message="boom"),
  ]
}

///|
/// Run the full ASGI 3.0 + WebTransport conformance harness.
pub fn run_conformance() -> ConformanceReport {
  let results : Array[(String, Bool)] = []
  let check = fn(name : String, cond : Bool) -> Unit {
    results.push((name, cond))
  }
  let evs = all_event_variants()
  check("event/count", evs.length() == 35)
  for i in 0..<evs.length() {
    check("event/self-eq[" + i.to_string() + "]", evs[i] == evs[i])
    for j in (i + 1)..<evs.length() {
      check(
        "event/distinct[" + i.to_string() + "," + j.to_string() + "]",
        evs[i] != evs[j],
      )
    }
  }
  run_http_checks(check)
  run_realtime_checks(check)
  let failures : Array[String] = []
  for r in results {
    if !r.1 {
      failures.push(r.0)
    }
  }
  {
    total: results.length(),
    passed: results.length() - failures.length(),
    failures,
  }
}

///|
pub extend ConformanceReport with Eq::{not_equal, equal}
