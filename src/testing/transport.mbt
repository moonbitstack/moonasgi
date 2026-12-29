///|
/// One HTTP hop: build scope, attach cookies, pump events, and store response
/// cookies back into the jar.
async fn Client::forward(
  self : Client,
  http_method : String,
  path : String,
  headers~ : Array[(String, String)],
  body~ : Bytes,
  http_version~ : String,
  chunks? : Array[Bytes],
  scheme? : String,
  host? : String,
) -> @client.TestResponse {
  let host_override = host
  let (p, q) = @spec.split_target(path)
  let scheme = scheme.unwrap_or(self.scheme)
  let headers = [..self.base_headers, ..headers]
  let host = match host {
    Some(host) => host
    None =>
      match header_of(headers, "host") {
        Some(header) => header
        None => self.default_host()
      }
  }
  let now = (self.clock)()
  let all = self.with_cookies(
    headers,
    host~,
    path=p,
    now~,
    secure=scheme == "https",
  )
  let all = match host_override {
    Some(host) => put_header(all, "host", host)
    None => all
  }
  let framed = all
    .iter()
    .any(h => h.0.to_lower() is ("content-length" | "transfer-encoding"))
  let size = match chunks {
    Some(parts) => parts.fold(init=0, (n, part) => n + part.length())
    None => body.length()
  }
  if size > 0 && !framed {
    all.push(("content-length", size.to_string()))
  }
  let scope = @spec.HttpScope::new(
    http_method~,
    path=p,
    http_version~,
    scheme~,
    query_string=@utf8.encode(q),
    root_path=self.root_path,
    headers=all,
    client?=self.client,
    server?=self.server,
    extensions=self.extensions,
    state=self.state.copy(),
  )
  let response = communicate(self.app, Http(scope), timeout=self.timeout, c => {
    for event in @client.request_events(body, chunks?) {
      c.send(event)
    }
    let events = []
    let mut trailing = false
    while true {
      let event = c.receive()
      events.push(event)
      let complete = match event {
        HttpResponseStart(trailers~, ..) => {
          trailing = trailers
          false
        }
        HttpResponseBody(more_body=false, ..)
        | HttpResponseZeroCopySend(more_body=false, ..) => !trailing
        HttpResponseTrailers(more_trailers=false, ..)
        | HttpResponsePathSend(_) => true
        _ => false
      }
      if complete {
        break
      }
    }
    c.send(HttpDisconnect)
    @client.reassemble([..events, ..c.drain()])
  })
  self.remember(response, host~, path=p, now~)
  response
}

///|
fn Client::default_host(self : Client) -> String {
  match self.server {
    Some(peer) => peer.0
    None => "testserver"
  }
}

///|
fn Client::with_cookies(
  self : Client,
  headers : Array[(String, String)],
  host~ : String,
  path~ : String,
  now~ : Int64,
  secure~ : Bool,
) -> Array[(String, String)] {
  let cookies = match self.jar.header(host~, path~, now~, secure~) {
    Some(cookies) => cookies
    None => return headers.copy()
  }
  match header_of(headers, "cookie") {
    Some(existing) => put_header(headers, "cookie", existing + "; " + cookies)
    None => [..headers, ("cookie", cookies)]
  }
}

///|
fn Client::remember(
  self : Client,
  response : @client.TestResponse,
  host~ : String,
  path~ : String,
  now~ : Int64,
) -> Unit {
  let directory = directory_of(path)
  for pair in response.headers {
    if pair.0 != "set-cookie" {
      continue
    }
    let parsed = try Some(@cookie.SetCookie::parse(pair.1)) catch {
      _ => None
    } noraise {
      cookie => cookie
    }
    match parsed {
      Some(cookie) =>
        self.jar.store(cookie, host~, now~, default_path=directory)
      None => ()
    }
  }
}

///|
fn Client::resolve(
  self : Client,
  target : String,
  location : String,
  scheme? : String,
  host? : String,
) -> (String, String, String)? {
  let scheme = scheme.unwrap_or(self.scheme)
  let host = host.unwrap_or(self.default_host())
  let base = @moonurl.Url::new(scheme~, host~, path=target)
  let next = try @moonurl.Url::decode(location, base~) catch {
    _ => return None
  } noraise {
    url => url
  }
  let next_scheme = next.scheme.unwrap_or(scheme)
  let next_host = next.host.unwrap_or(host)
  let path = if next.path == "" { "/" } else { next.path }
  let target = match next.query {
    Some(query) => path + "?" + query
    None => path
  }
  Some((next_scheme, next_host, target))
}

///|
fn directory_of(path : String) -> String {
  match path.rev_find("/") {
    Some(0) => "/"
    Some(at) => path[0:at].to_owned()
    None => "/"
  }
}

///|
fn header_of(headers : Array[(String, String)], name : String) -> String? {
  for pair in headers {
    if pair.0.to_lower() == name {
      return Some(pair.1)
    }
  }
  None
}

///|
fn put_header(
  headers : Array[(String, String)],
  name : String,
  value : String,
) -> Array[(String, String)] {
  [..headers.filter(pair => pair.0.to_lower() != name), (name, value)]
}
