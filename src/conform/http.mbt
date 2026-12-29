///|
fn run_http_checks(check : (String, Bool) -> Unit) -> Unit {
  // B. http response round-trip through TestClient.
  let http_cases : Array[(Int32, Array[(String, String)], Bytes)] = [
    (200, [("content-type", "text/plain")], b"ok"),
    (404, [], b""),
    (201, [("x-a", "1"), ("x-b", "2")], b"created"),
    (500, [("x-err", "boom")], b"\x00\x01\x02"),
  ]
  for c in http_cases {
    let (status, headers, body) = c
    let client = @client.TestClient::new(fn(_req) {
      @http.Response::new(status, headers, body)
    })
    let r = client.get("/")
    check(
      "http/roundtrip[" + status.to_string() + "]",
      r.status == status && r.headers == headers && r.body == body,
    )
  }

  // C. request-line fields, query split, streamed body.
  let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD"]
  for m in methods {
    let seen : Array[String] = []
    let client = @client.TestClient::new(fn(req) {
      seen.push(req.http_method)
      @http.Response::text("ok")
    })
    let _ = client.request(http_method=m, path="/x")
    check("http/method[" + m + "]", seen.length() == 1 && seen[0] == m)
  }
  let qseen : Array[(String, Bytes)] = []
  let qclient = @client.TestClient::new(fn(req) {
    qseen.push((req.path, req.query_string))
    @http.Response::text("ok")
  })
  let _ = qclient.get("/search?q=moonbit&n=3")
  check(
    "http/query-split",
    qseen.length() == 1 &&
    qseen[0].0 == "/search" &&
    qseen[0].1 == b"q=moonbit&n=3",
  )
  let bseen : Array[Bytes] = []
  let bclient = @client.TestClient::new(fn(req) {
    bseen.push(req.body)
    @http.Response::text("ok")
  })
  let _ = bclient.request(http_method="POST", path="/u", chunks=[
    b"chunk-1;", b"chunk-2",
  ])
  check(
    "http/streamed-body",
    bseen.length() == 1 && bseen[0] == b"chunk-1;chunk-2",
  )

  // D. HttpScope fields and unix-domain server address.
  let hs = @spec.HttpScope::new(
    http_method="POST",
    path="/deep",
    http_version="2",
    scheme="https",
    raw_path=b"/deep",
    query_string=b"k=v",
    root_path="/api",
    headers=[("host", "h")],
    client=("1.2.3.4", 5),
    server=("9.8.7.6", Some(4)),
    extensions=@spec.Extensions::none().enable_push(),
    state=Map([("k", Json::string("v"))]),
  )
  check(
    "scope/http-fields",
    hs.http_method == "POST" &&
    hs.path == "/deep" &&
    hs.http_version == "2" &&
    hs.scheme == "https" &&
    hs.raw_path == Some(b"/deep") &&
    hs.query_string == b"k=v" &&
    hs.root_path == "/api" &&
    hs.headers == [("host", "h")] &&
    hs.client == Some(("1.2.3.4", 5)) &&
    hs.server == Some(("9.8.7.6", Some(4))) &&
    hs.extensions.http_response_push &&
    hs.asgi.spec_version == "2.5",
  )
  let unix = @spec.HttpScope::new(
    http_method="GET",
    path="/",
    server=("/run/app.sock", None),
  )
  check("scope/unix-server", unix.server == Some(("/run/app.sock", None)))

  // F. extension flags, early hints, 1xx informational, 64-bit zerocopysend.
  let ext = @spec.Extensions::none()
    .enable_push()
    .enable_trailers()
    .enable_pathsend()
    .enable_zerocopysend()
    .enable_early_hint()
    .enable_informational()
    .enable_debug()
    .enable_websocket_http_response()
    .enable_webtransport()
  check(
    "ext/flags",
    ext.http_response_push &&
    ext.http_response_trailers &&
    ext.http_response_pathsend &&
    ext.http_response_zerocopysend &&
    ext.http_response_early_hint &&
    ext.http_response_informational &&
    ext.http_response_debug &&
    ext.websocket_http_response &&
    ext.webtransport,
  )
  let eh_client = @client.TestClient::from_app(fn(_req) {
    [
      HttpResponseInformational(status=102, headers=[("x-prog", "50%")]),
      HttpResponseEarlyHint(links=["</a.css>; rel=preload"]),
      @spec.HttpResponseStart(status=200, headers=[], trailers=false),
      HttpResponseZeroCopySend(
        fd=9,
        offset=Some(5_000_000_000L),
        count=Some(1_024L),
        more_body=false,
      ),
    ]
  })
  let eh = eh_client.get("/")
  check(
    "ext/informational-and-zc64",
    eh.informational == [(102, [("x-prog", "50%")])] &&
    eh.early_hints == [["</a.css>; rel=preload"]] &&
    eh.zerocopysend ==
    Some({ fd: 9, offset: Some(5_000_000_000L), count: Some(1_024L), }),
  )

  // G. streaming response round-trip.
  let stream = @http.StreamingResponse::new(
    status=200,
    chunks=[b"one ", b"two"],
    trailers=[("digest", "abc")],
    early_hints=[["</s.css>; rel=preload"]],
    informational=[(100, [])],
  )
  let sr = @client.TestClient::from_stream(fn(_r) { stream }).get("/")
  check(
    "stream/roundtrip",
    sr.body == b"one two" &&
    sr.trailer("digest") == Some("abc") &&
    sr.early_hints == [["</s.css>; rel=preload"]] &&
    sr.informational == [(100, [])],
  )

  // H. spec_version negotiation.
  let ver_cases : Array[(String, Int32, Int32, Bool)] = [
    ("2.5", 2, 0, true),
    ("2.5", 2, 5, true),
    ("2.5", 2, 6, false),
    ("2.10", 2, 9, true),
    ("2.0", 2, 1, false),
  ]
  for vc in ver_cases {
    let v : @spec.AsgiVersion = { version: "3.0", spec_version: vc.0, }
    check(
      "spec_version/" + vc.0 + ">=" + vc.1.to_string() + "." + vc.2.to_string(),
      v.at_least(major=vc.1, minor=vc.2) == vc.3,
    )
  }

  // I. HTTP event-ordering validation (positive + negative).
  let hscope = @spec.Http(@spec.HttpScope::new(http_method="GET", path="/"))
  let ok_start = @spec.HttpResponseStart(status=200, headers=[], trailers=false)
  let ok_start_tr = @spec.HttpResponseStart(
    status=200,
    headers=[],
    trailers=true,
  )
  let ok_body = @spec.HttpResponseBody(body=b"x", more_body=false)
  let ok_trailers = @spec.HttpResponseTrailers(
    headers=[("t", "v")],
    more_trailers=false,
  )
  let valid_http : Array[(String, Array[@spec.Event])] = [
    ("start+body", [ok_start, ok_body]),
    (
      "info+hint+start+body",
      [
        HttpResponseInformational(status=102, headers=[]),
        HttpResponseEarlyHint(links=["</a>"]),
        ok_start,
        ok_body,
      ],
    ),
    ("start+body+trailers", [ok_start_tr, ok_body, ok_trailers]),
    (
      "start+zerocopy",
      [
        ok_start,
        HttpResponseZeroCopySend(fd=3, offset=None, count=None, more_body=false),
      ],
    ),
    ("start+pathsend", [ok_start, HttpResponsePathSend(path="/f")]),
    (
      "start+push+body",
      [ok_start, HttpResponsePush(path="/p", headers=[]), ok_body],
    ),
    (
      "debug+start+body",
      [HttpResponseDebug(info=Json({ "k": "v" })), ok_start, ok_body],
    ),
  ]
  for vc in valid_http {
    check("order/http-valid/" + vc.0, validate_events(hscope, vc.1) == None)
  }
  let bad_http : Array[(String, Array[@spec.Event], EventOrderError)] = [
    ("body-before-start", [ok_body], BodyBeforeStart),
    (
      "info-after-start",
      [ok_start, HttpResponseInformational(status=103, headers=[])],
      InformationalAfterStart,
    ),
    (
      "info-bad-status",
      [HttpResponseInformational(status=200, headers=[]), ok_start, ok_body],
      InvalidInformationalStatus,
    ),
    (
      "info-pseudo-header",
      [
        HttpResponseInformational(status=103, headers=[(":status", "103")]),
        ok_start,
        ok_body,
      ],
      IllegalResponseHeader,
    ),
    (
      "push-before-start",
      [HttpResponsePush(path="/p", headers=[]), ok_start, ok_body],
      PushBeforeStart,
    ),
    (
      "debug-after-start",
      [ok_start, HttpResponseDebug(info=Json({ "k": "v" })), ok_body],
      DebugAfterStart,
    ),
    (
      "debug-twice",
      [
        HttpResponseDebug(info=Json({ "k": "v" })),
        HttpResponseDebug(info=Json({ "k": "w" })),
        ok_start,
        ok_body,
      ],
      DuplicateDebug,
    ),
    (
      "pathsend-after-body",
      [
        ok_start,
        @spec.HttpResponseBody(body=b"partial", more_body=true),
        HttpResponsePathSend(path="/f"),
      ],
      PathSendMixedWithBody,
    ),
    ("dup-start", [ok_start, ok_start], DuplicateResponseStart),
    (
      "hint-after-start",
      [ok_start, HttpResponseEarlyHint(links=[])],
      EarlyHintAfterStart,
    ),
    ("body-after-complete", [ok_start, ok_body, ok_body], BodyAfterComplete),
    (
      "unexpected-trailers",
      [ok_start, ok_body, ok_trailers],
      UnexpectedTrailers,
    ),
    ("trailers-before-body", [ok_start_tr, ok_trailers], TrailersBeforeBody),
    ("missing-start", [], MissingResponseStart),
    (
      "incomplete-body",
      [ok_start, @spec.HttpResponseBody(body=b"x", more_body=true)],
      IncompleteBody,
    ),
    ("missing-trailers", [ok_start_tr, ok_body], MissingTrailers),
    (
      "event-after-complete",
      [ok_start, ok_body, HttpResponsePush(path="/p", headers=[])],
      EventAfterComplete,
    ),
    ("non-response-event", [WebSocketConnect], NonResponseEvent),
  ]
  for bc in bad_http {
    check("order/http-bad/" + bc.0, validate_events(hscope, bc.1) == Some(bc.2))
  }
  run_http_protocol_checks(check)
}

///|
fn run_http_protocol_checks(check : (String, Bool) -> Unit) -> Unit {
  let h2 = @spec.HttpScope::from_h2_headers([
    (":method", "POST"),
    (":scheme", "https"),
    (":authority", "example.test"),
    (":path", "/items?page=2&q=x"),
    ("content-type", "application/json"),
  ])
  check(
    "h2/lower",
    match h2 {
      Ok(s) =>
        s.http_method == "POST" &&
        s.path == "/items" &&
        s.query_string == b"page=2&q=x" &&
        s.headers ==
        [("host", "example.test"), ("content-type", "application/json")]
      Err(_) => false
    },
  )
  let bad_h2 : Array[(String, Array[(String, String)], @spec.Http2HeaderError)] = [
    ("missing-method", [(":scheme", "https"), (":path", "/")], MissingMethod),
    ("missing-scheme", [(":method", "GET"), (":path", "/")], MissingScheme),
    ("missing-path", [(":method", "GET"), (":scheme", "https")], MissingPath),
    (
      "empty-path",
      [(":method", "GET"), (":scheme", "https"), (":path", "")],
      EmptyPath,
    ),
    (
      "dup-method",
      [
        (":method", "GET"),
        (":method", "POST"),
        (":scheme", "h"),
        (":path", "/"),
      ],
      DuplicatePseudoHeader(":method"),
    ),
    (
      "unknown-pseudo",
      [(":method", "GET"), (":scheme", "h"), (":path", "/"), (":x", "y")],
      UnknownPseudoHeader(":x"),
    ),
    (
      "pseudo-after-regular",
      [(":method", "GET"), ("a", "b"), (":scheme", "h"), (":path", "/")],
      PseudoHeaderAfterRegular(":scheme"),
    ),
  ]
  for bc in bad_h2 {
    check(
      "h2/bad/" + bc.0,
      match @spec.HttpScope::from_h2_headers(bc.1) {
        Err(e) => e == bc.2
        Ok(_) => false
      },
    )
  }
  let all_bytes = Buffer()
  for b = 0; b < 256; b = b + 1 {
    all_bytes.write_byte(b.to_byte())
  }
  let wire_in : Array[(Bytes, Bytes)] = [
    (b"x-raw", all_bytes.to_bytes()),
    (b"content-type", b"application/json"),
  ]
  check(
    "header/latin1-roundtrip",
    @spec.headers_to_wire(@spec.headers_from_wire(wire_in)) == wire_in,
  )
  let trace : Array[String] = []
  let outer : @http.Middleware = next => {
    req => {
      trace.push("outer-in")
      let resp = next(req)
      trace.push("outer-out")
      resp
    }
  }
  let inner : @http.Middleware = next => {
    req => {
      trace.push("inner-in")
      next(req)
    }
  }
  let composed = @http.compose([outer, inner], fn(_r) {
    @http.Response::text("body")
  })
  let out = composed({
    http_method: "GET",
    path: "/c",
    query_string: b"",
    headers: [],
    body: b"",
  })
  check(
    "middleware/order",
    trace == ["outer-in", "inner-in", "outer-out"] && out.status == 200,
  )
}
