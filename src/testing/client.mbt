///|
/// An in-process client for a real `AsgiApp`.
pub(all) struct Client {
  app : @spec.AsgiApp
  root_path : String
  base_headers : Array[(String, String)]
  client : (String, Int32)?
  server : (String, Int32?)?
  extensions : @spec.Extensions
  state : Map[String, Json]
  timeout : Int32
  scheme : String
  jar : @cookie.Jar
  follow_redirects : Bool
  max_redirects : Int32
  clock : () -> Int64
}

///|
/// Build a `Client` for `app`.
pub fn Client::new(
  app : @spec.AsgiApp,
  root_path~ : String = "",
  base_headers~ : Array[(String, String)] = [],
  client~ : (String, Int32)? = Some(("testclient", 50000)),
  server~ : (String, Int32?)? = Some(("testserver", Some(80))),
  extensions~ : @spec.Extensions = @spec.Extensions::none(),
  state~ : Map[String, Json] = {},
  timeout~ : Int32 = timeout,
  scheme~ : String = "http",
  jar? : @cookie.Jar,
  follow_redirects~ : Bool = false,
  max_redirects~ : Int32 = 20,
  clock? : () -> Int64,
) -> Client {
  {
    app,
    root_path,
    base_headers,
    client,
    server,
    extensions,
    state,
    timeout,
    scheme,
    jar: jar.unwrap_or(@cookie.Jar::new()),
    follow_redirects,
    max_redirects,
    clock: clock.unwrap_or(fn() { (@env.now() / 1000UL).reinterpret_as_int64() }),
  }
}

///|
/// Build a `Client` configured with a `@moonknob` `ClientConfig` preset/override.
pub fn Client::with_limits(
  app : @spec.AsgiApp,
  timeout~ : Int32 = timeout,
  follow_redirects~ : Bool = false,
  max_redirects~ : Int32 = 20,
  scheme~ : String = "http",
  clock? : () -> Int64,
) -> Client {
  Client::new(app, timeout~, follow_redirects~, max_redirects~, scheme~, clock?)
}

///|
pub async fn Client::request(
  self : Client,
  http_method~ : String,
  path~ : String,
  headers~ : Array[(String, String)] = [],
  body~ : Bytes = b"",
  http_version~ : String = "1.1",
  chunks? : Array[Bytes],
) -> @client.TestResponse {
  let mut verb = http_method
  let mut target = path
  let mut body = body
  let mut chunks = chunks
  let mut scheme : String? = None
  let mut host : String? = None
  let mut hops = 0
  let mut response = self.forward(
    verb,
    target,
    headers~,
    body~,
    http_version~,
    chunks?,
    scheme?,
    host?,
  )
  guard self.follow_redirects else { return response }
  while hops < self.max_redirects {
    guard response.header("location") is Some(location) else { break }
    let status = response.status
    guard status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308 else {
      break
    }
    guard self.resolve(target, location, scheme?, host?) is Some(next) else {
      break
    }
    hops = hops + 1
    scheme = Some(next.0)
    host = Some(next.1)
    target = next.2
    if status == 303 || ((status == 301 || status == 302) && verb == "POST") {
      verb = "GET"
      body = b""
      chunks = None
    }
    response = self.forward(
      verb,
      target,
      headers~,
      body~,
      http_version~,
      chunks?,
      scheme?,
      host?,
    )
  }
  response
}

///|
pub fn Client::cookie(
  self : Client,
  name : String,
  path~ : String = "/",
) -> String? {
  self.jar.get(
    name,
    host=self.default_host(),
    path~,
    now=(self.clock)(),
    secure=self.scheme == "https",
  )
}

///|
pub fn Client::cookies(
  self : Client,
  path~ : String = "/",
) -> Array[(String, String)] {
  self.jar.pairs(
    host=self.default_host(),
    path~,
    now=(self.clock)(),
    secure=self.scheme == "https",
  )
}

///|
pub async fn Client::get(
  self : Client,
  path : String,
  headers~ : Array[(String, String)] = [],
) -> @client.TestResponse {
  self.request(http_method="GET", path~, headers~)
}

///|
pub async fn Client::head(
  self : Client,
  path : String,
  headers~ : Array[(String, String)] = [],
) -> @client.TestResponse {
  self.request(http_method="HEAD", path~, headers~)
}

///|
pub async fn Client::delete(
  self : Client,
  path : String,
  headers~ : Array[(String, String)] = [],
) -> @client.TestResponse {
  self.request(http_method="DELETE", path~, headers~)
}

///|
pub async fn Client::post(
  self : Client,
  path : String,
  body~ : Bytes = b"",
  headers~ : Array[(String, String)] = [],
) -> @client.TestResponse {
  self.request(http_method="POST", path~, headers~, body~)
}

///|
pub async fn Client::put(
  self : Client,
  path : String,
  body~ : Bytes = b"",
  headers~ : Array[(String, String)] = [],
) -> @client.TestResponse {
  self.request(http_method="PUT", path~, headers~, body~)
}

///|
pub async fn Client::patch(
  self : Client,
  path : String,
  body~ : Bytes = b"",
  headers~ : Array[(String, String)] = [],
) -> @client.TestResponse {
  self.request(http_method="PATCH", path~, headers~, body~)
}

///|
pub async fn[X] Client::websocket(
  self : Client,
  path~ : String,
  body : async (Session) -> X,
  headers~ : Array[(String, String)] = [],
  subprotocols~ : Array[String] = [],
) -> X {
  let (p, q) = @spec.split_target(path)
  let secure = self.scheme == "https"
  let headers = self.with_cookies(
    [..self.base_headers, ..headers],
    host=self.default_host(),
    path=p,
    now=(self.clock)(),
    secure~,
  )
  let scope = @spec.WebSocketScope::new(
    path=p,
    scheme=if secure { "wss" } else { "ws" },
    query_string=@utf8.encode(q),
    root_path=self.root_path,
    headers~,
    client?=self.client,
    server?=self.server,
    subprotocols~,
    asgi=@spec.AsgiVersion::websocket(),
    extensions=self.extensions,
    state=self.state.copy(),
  )
  communicate(self.app, WebSocket(scope), timeout=self.timeout, c => {
    c.send(WebSocketConnect)
    match c.receive() {
      WebSocketAccept(subprotocol~, headers~) => {
        let session = { comm: c, subprotocol, headers, closed: false, }
        let x = body(session)
        if !session.closed {
          session.close()
        }
        ignore(c.drain())
        x
      }
      WebSocketClose(code~, reason~) => raise Closed(status=code, reason~)
      WebSocketHttpResponseStart(status~, headers~, trailers~) => {
        let events : Array[@spec.Event] = [
          HttpResponseStart(status~, headers~, trailers~),
        ]
        while true {
          match c.receive() {
            WebSocketHttpResponseBody(body~, more_body~) => {
              events.push(HttpResponseBody(body~, more_body~))
              if !more_body {
                break
              }
            }
            e => raise Unexpected(e)
          }
        }
        raise Denied(@client.reassemble(events))
      }
      e => raise Unexpected(e)
    }
  })
}

///|
pub async fn[X] Client::lifespan(self : Client, body : async () -> X) -> X {
  let scope = @spec.LifespanScope::new(state=self.state)
  communicate(self.app, Lifespan(scope), timeout=self.timeout, c => {
    c.send(LifespanStartup)
    match c.receive() {
      LifespanStartupComplete => ()
      LifespanStartupFailed(message~) => raise Startup(message)
      e => raise Unexpected(e)
    }
    errdefer (@async.protect_from_cancel(() => shutdown(c)) catch { _ => () })
    let x = body()
    shutdown(c)
    x
  })
}

///|
async fn shutdown(c : Communicator) -> Unit {
  c.send(LifespanShutdown)
  match c.receive() {
    LifespanShutdownComplete => ()
    LifespanShutdownFailed(message~) => raise Shutdown(message)
    e => raise Unexpected(e)
  }
}
