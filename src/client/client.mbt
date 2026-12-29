///|
/// An in-process synchronous application driver — zero async, runs on all four
/// backends.
pub(all) struct TestClient {
  app : (@http.Request) -> Array[@spec.Event]
  root_path : String
  base_headers : Array[(String, String)]
  client : (String, Int32)?
  server : (String, Int32?)?
  extensions : @spec.Extensions
}

///|
pub fn TestClient::from_app(
  app : (@http.Request) -> Array[@spec.Event],
  root_path~ : String = "",
  base_headers~ : Array[(String, String)] = [],
  client~ : (String, Int32)? = Some(("testclient", 50000)),
  server~ : (String, Int32?)? = Some(("testserver", Some(80))),
  extensions~ : @spec.Extensions = @spec.Extensions::none(),
) -> TestClient {
  { app, root_path, base_headers, client, server, extensions, }
}

///|
pub fn TestClient::new(
  handler : @http.Handler,
  root_path~ : String = "",
  base_headers~ : Array[(String, String)] = [],
  client~ : (String, Int32)? = Some(("testclient", 50000)),
  server~ : (String, Int32?)? = Some(("testserver", Some(80))),
  extensions~ : @spec.Extensions = @spec.Extensions::none(),
) -> TestClient {
  TestClient::from_app(
    fn(req) { handler(req).events() },
    root_path~,
    base_headers~,
    client~,
    server~,
    extensions~,
  )
}

///|
pub fn TestClient::from_stream(
  handler : @http.StreamHandler,
  root_path~ : String = "",
  base_headers~ : Array[(String, String)] = [],
  client~ : (String, Int32)? = Some(("testclient", 50000)),
  server~ : (String, Int32?)? = Some(("testserver", Some(80))),
  extensions~ : @spec.Extensions = @spec.Extensions::none(),
) -> TestClient {
  TestClient::from_app(
    fn(req) { handler(req).events() },
    root_path~,
    base_headers~,
    client~,
    server~,
    extensions~,
  )
}

///|
/// Materialise a request body into inbound `HttpRequest` events.
pub fn request_events(
  body : Bytes,
  chunks? : Array[Bytes],
) -> Array[@spec.Event] {
  match chunks {
    Some(cs) =>
      if cs.length() == 0 {
        [HttpRequest(body=b"", more_body=false)]
      } else {
        let out : Array[@spec.Event] = []
        for i = 0; i < cs.length(); i = i + 1 {
          out.push(HttpRequest(body=cs[i], more_body=i != cs.length() - 1))
        }
        out
      }
    None => [HttpRequest(body~, more_body=false)]
  }
}

///|
pub fn TestClient::request(
  self : TestClient,
  http_method~ : String,
  path~ : String,
  headers~ : Array[(String, String)] = [],
  body~ : Bytes = b"",
  http_version~ : String = "1.1",
  chunks? : Array[Bytes],
) -> TestResponse {
  let (p, q) = @spec.split_target(path)
  let scope = @spec.HttpScope::new(
    http_method~,
    path=p,
    http_version~,
    query_string=@utf8.encode(q),
    root_path=self.root_path,
    headers=[..self.base_headers, ..headers],
    client?=self.client,
    server?=self.server,
    extensions=self.extensions,
  )
  reassemble(
    @http.run_http_app(self.app, Http(scope), request_events(body, chunks?)),
  )
}

///|
pub fn TestClient::get(
  self : TestClient,
  path : String,
  headers~ : Array[(String, String)] = [],
) -> TestResponse {
  self.request(http_method="GET", path~, headers~)
}

///|
pub fn TestClient::head(
  self : TestClient,
  path : String,
  headers~ : Array[(String, String)] = [],
) -> TestResponse {
  self.request(http_method="HEAD", path~, headers~)
}

///|
pub fn TestClient::delete(
  self : TestClient,
  path : String,
  headers~ : Array[(String, String)] = [],
) -> TestResponse {
  self.request(http_method="DELETE", path~, headers~)
}

///|
pub fn TestClient::post(
  self : TestClient,
  path : String,
  body~ : Bytes = b"",
  headers~ : Array[(String, String)] = [],
) -> TestResponse {
  self.request(http_method="POST", path~, headers~, body~)
}

///|
pub fn TestClient::put(
  self : TestClient,
  path : String,
  body~ : Bytes = b"",
  headers~ : Array[(String, String)] = [],
) -> TestResponse {
  self.request(http_method="PUT", path~, headers~, body~)
}

///|
pub fn TestClient::patch(
  self : TestClient,
  path : String,
  body~ : Bytes = b"",
  headers~ : Array[(String, String)] = [],
) -> TestResponse {
  self.request(http_method="PATCH", path~, headers~, body~)
}

///|
fn TestClient::ws_scope(
  self : TestClient,
  path : String,
  headers : Array[(String, String)],
  subprotocols : Array[String],
) -> @spec.WebSocketScope {
  let (p, q) = @spec.split_target(path)
  @spec.WebSocketScope::new(
    path=p,
    query_string=@utf8.encode(q),
    root_path=self.root_path,
    headers=[..self.base_headers, ..headers],
    client?=self.client,
    server?=self.server,
    subprotocols~,
    asgi=@spec.AsgiVersion::websocket(),
    extensions=self.extensions,
  )
}

///|
pub fn TestClient::websocket(
  self : TestClient,
  path~ : String,
  handler~ : @ws.WebSocketHandler,
  send~ : Array[@ws.WsMessage] = [],
  headers~ : Array[(String, String)] = [],
  subprotocols~ : Array[String] = [],
  disconnect~ : Int32? = Some(1000),
) -> WsTestSession {
  let scope = self.ws_scope(path, headers, subprotocols)
  reassemble_ws(
    @ws.ws_run(handler, WebSocket(scope), ws_inbound(send, disconnect)),
  )
}

///|
pub fn TestClient::websocket_app(
  self : TestClient,
  path~ : String,
  app~ : (@spec.WebSocketScope, Array[@spec.Event]) -> Array[@spec.Event],
  send~ : Array[@ws.WsMessage] = [],
  headers~ : Array[(String, String)] = [],
  subprotocols~ : Array[String] = [],
  disconnect~ : Int32? = Some(1000),
) -> WsTestSession {
  let scope = self.ws_scope(path, headers, subprotocols)
  reassemble_ws(
    @ws.ws_run_app(app, WebSocket(scope), ws_inbound(send, disconnect)),
  )
}

///|
/// Drive a `@wt.WebTransportHandler` synchronously in-process.
pub fn TestClient::webtransport(
  self : TestClient,
  path~ : String,
  handler~ : @wt.WebTransportHandler,
  send~ : Array[@wt.WtStreamEvent] = [],
  headers~ : Array[(String, String)] = [],
  close~ : (Int64, String) = (0L, ""),
) -> WtTestSession {
  let (p, q) = @spec.split_target(path)
  let scope = @spec.WebTransportScope::new(
    path=p,
    query_string=@utf8.encode(q),
    root_path=self.root_path,
    headers=[..self.base_headers, ..headers],
    client?=self.client,
    server?=self.server,
    extensions=self.extensions.enable_webtransport(),
  )
  reassemble_wt(
    @wt.wt_run(handler, WebTransport(scope), wt_inbound(send, Some(close))),
  )
}
