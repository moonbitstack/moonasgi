///|
#coverage.skip
async fn main {
  let app : @spec.AsgiApp = async fn(scope, receive, send) {
    guard scope is Http(_) else { return }
    ignore(receive())
    @sse.respond(send, [
      @http_sse.Event::new(data="hello", kind="greeting", id="1"),
      @http_sse.Event::new(data="done", kind="end", id="2"),
    ])
  }
  let res = @testing.Client::new(app).get("/events")
  let parsed = @sse.parse_body(res.body)
  println("moonasgi 21-sse: status=\{res.status} events=\{parsed.length()}")
}
