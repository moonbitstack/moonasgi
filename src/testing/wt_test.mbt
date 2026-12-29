///|
async test "client webtransport interactive session echoes stream and datagram" {
  let app : @spec.AsgiApp = async fn(scope, receive, send) {
    guard scope is WebTransport(_) else { return }
    while true {
      match receive() {
        WebTransportConnect => send(WebTransportAccept)
        WebTransportStreamReceive(stream~, data~, more_body~) =>
          send(WebTransportStreamSend(stream~, data~, more_body~))
        WebTransportDatagramReceive(data~) =>
          send(WebTransportDatagramSend(data~))
        WebTransportClose(..) => return
        _ => return
      }
    }
  }
  let client = @testing.Client::new(app)
  client.webtransport(path="/wt", async fn(sess) {
    sess.send_stream(stream=0L, b"hi")
    assert_eq(
      sess.receive(),
      WebTransportStreamSend(stream=0L, data=b"hi", more_body=false),
    )
    sess.send_datagram(b"dg")
    assert_eq(sess.receive(), WebTransportDatagramSend(data=b"dg"))
    sess.close()
  })
}
