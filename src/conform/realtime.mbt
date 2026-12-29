///|
fn run_realtime_checks(check : (String, Bool) -> Unit) -> Unit {
  let hscope = @spec.Http(@spec.HttpScope::new(http_method="GET", path="/"))
  let wscope = @spec.WebSocket(@spec.WebSocketScope::new(path="/ws"))
  let wtscope = @spec.WebTransport(@spec.WebTransportScope::new(path="/wt"))
  let lscope = @spec.Lifespan(@spec.LifespanScope::new())

  // WebSocket round-trip through TestClient.
  let echo = @client.TestClient::new(fn(_r) { @http.Response::text("") })
  let s_echo = echo.websocket(
    path="/ws",
    handler=@ws.WebSocketHandler::echo(subprotocol="chat"),
    send=[Text("a"), Binary(b"b"), Text("c")],
  )
  check(
    "ws/echo",
    s_echo.accepted &&
    s_echo.subprotocol == Some("chat") &&
    s_echo.messages == [Text("a"), Binary(b"b"), Text("c")],
  )
  let s_deny = echo.websocket(
    path="/ws",
    handler=@ws.WebSocketHandler::new(on_connect=fn(_s) {
      DenyHttp(status=401, headers=[("x", "y")], body=b"denied")
    }),
  )
  check(
    "ws/deny-http",
    !s_deny.accepted &&
    (match s_deny.denial {
      Some(resp) => resp.status == 401 && resp.body == b"denied"
      None => false
    }),
  )

  // WebSocket ordering.
  let ws_accept = @spec.WebSocketAccept(subprotocol=None, headers=[])
  let ws_deny_start = @spec.WebSocketHttpResponseStart(
    status=403,
    headers=[],
    trailers=false,
  )
  check(
    "order/ws-valid/accept+send+close",
    validate_events(wscope, [
      ws_accept,
      WebSocketSendText("hi"),
      WebSocketClose(code=1000, reason=""),
    ]) ==
    None,
  )
  let bad_ws : Array[(String, Array[@spec.Event], EventOrderError)] = [
    ("frame-before-accept", [WebSocketSendText("x")], FrameBeforeAccept),
    ("dup-accept", [ws_accept, ws_accept], DuplicateAccept),
    (
      "event-after-close",
      [WebSocketClose(code=1000, reason=""), WebSocketSendText("x")],
      EventAfterClose,
    ),
    (
      "denial-body-before-start",
      [WebSocketHttpResponseBody(body=b"", more_body=false)],
      DenialBodyBeforeStart,
    ),
    ("deny-after-accept", [ws_accept, ws_deny_start], DenialAfterAccept),
    ("accept-after-deny", [ws_deny_start, ws_accept], AcceptAfterDenial),
    ("incomplete-denial", [ws_deny_start], IncompleteDenial),
    ("missing-reply", [], MissingHandshakeReply),
  ]
  for bc in bad_ws {
    check("order/ws-bad/" + bc.0, validate_events(wscope, bc.1) == Some(bc.2))
  }

  // WebTransport ordering.
  check(
    "order/wt-valid/accept+stream+dgram+close",
    validate_events(wtscope, [
      WebTransportAccept,
      WebTransportStreamSend(stream=0L, data=b"hi", more_body=false),
      WebTransportDatagramSend(data=b"dg"),
      WebTransportClose(code=0L, reason="bye"),
    ]) ==
    None,
  )
  check(
    "order/wt-valid/reject",
    validate_events(wtscope, [WebTransportReject(status=403, headers=[])]) ==
    None,
  )
  let bad_wt : Array[(String, Array[@spec.Event], EventOrderError)] = [
    (
      "stream-before-accept",
      [WebTransportStreamSend(stream=0L, data=b"x", more_body=false)],
      FrameBeforeAccept,
    ),
    (
      "dgram-before-accept",
      [WebTransportDatagramSend(data=b"x")],
      FrameBeforeAccept,
    ),
    ("dup-accept", [WebTransportAccept, WebTransportAccept], DuplicateAccept),
    (
      "after-close",
      [
        WebTransportClose(code=0L, reason=""),
        WebTransportDatagramSend(data=b"x"),
      ],
      EventAfterClose,
    ),
    ("missing-reply", [], MissingHandshakeReply),
    (
      "reject-pseudo-header",
      [WebTransportReject(status=403, headers=[(":status", "403")])],
      IllegalResponseHeader,
    ),
  ]
  for bc in bad_wt {
    check("order/wt-bad/" + bc.0, validate_events(wtscope, bc.1) == Some(bc.2))
  }

  // Lifespan ordering and driver.
  check(
    "order/ls-valid/startup+shutdown",
    validate_events(lscope, [LifespanStartupComplete, LifespanShutdownComplete]) ==
    None,
  )
  check(
    "order/ls-bad/shutdown-before-startup",
    validate_events(lscope, [LifespanShutdownComplete]) ==
    Some(ShutdownBeforeStartup),
  )
  check(
    "order/ls-bad/dup-startup",
    validate_events(lscope, [LifespanStartupComplete, LifespanStartupComplete]) ==
    Some(DuplicateLifespanReply),
  )
  let boot_scope = @spec.LifespanScope::new()
  let boot = @lifespan.LifespanHandler::new(on_startup=fn(s) {
    s.state["ready"] = Json(true)
    Complete
  })
  let cyc = @lifespan.run_lifespan(boot, @spec.Lifespan(boot_scope), [
    LifespanStartup,
    LifespanShutdown,
  ])
  check(
    "lifespan/full-cycle",
    cyc == [LifespanStartupComplete, LifespanShutdownComplete] &&
    boot_scope.state.get("ready") is Some(_),
  )
  check(
    "lifespan/non-lifespan-scope",
    @lifespan.run_lifespan(boot, hscope, [LifespanStartup]).length() == 0,
  )

  // Subprotocol selection and TLS extension.
  let ws_offer = @spec.WebSocketScope::new(path="/ws", subprotocols=[
    "graphql-transport-ws", "graphql-ws",
  ])
  check(
    "ws/subprotocol-picks-client-preference",
    ws_offer.select_subprotocol(["graphql-ws", "graphql-transport-ws"]) ==
    Some("graphql-transport-ws"),
  )
  let tls : @spec.TlsExtension = {
    server_cert: Some("-----BEGIN CERTIFICATE-----"),
    client_cert_chain: ["a", "b"],
    client_cert_name: Some("CN=heke1228"),
    client_cert_error: None,
    tls_version: Some(0x0304),
    cipher_suite: Some(0x1301),
  }
  check(
    "tls/round-trips",
    @spec.Extensions::none().with_tls(tls).tls == Some(tls),
  )
}
