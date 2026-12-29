///|
test "wt echo streams and datagrams synchronously" {
  let scope = @spec.Scope::WebTransport(
    @spec.WebTransportScope::new(path="/wt"),
  )
  let out = @wt.wt_run(@wt.WebTransportHandler::echo(), scope, [
    WebTransportConnect,
    WebTransportStreamReceive(stream=0L, data=b"hello", more_body=false),
    WebTransportDatagramReceive(data=b"ping"),
    WebTransportClose(code=0L, reason="bye"),
  ])
  assert_eq(out, [
    WebTransportAccept,
    WebTransportStreamSend(stream=0L, data=b"hello", more_body=false),
    WebTransportDatagramSend(data=b"ping"),
  ])
}

///|
test "wt reject stops event delivery" {
  let scope = @spec.Scope::WebTransport(
    @spec.WebTransportScope::new(path="/wt"),
  )
  let handler = @wt.WebTransportHandler::new(on_connect=fn(_s) {
    Reject(status=403, headers=[("x-why", "nope")])
  })
  let out = @wt.wt_run(handler, scope, [
    WebTransportConnect,
    WebTransportDatagramReceive(data=b"ignored"),
  ])
  assert_eq(out, [WebTransportReject(status=403, headers=[("x-why", "nope")])])
}
