///|
/// The connection scope: one value per HTTP request, WebSocket connection,
/// Lifespan run, or WebTransport session.
pub(all) enum Scope {
  Http(HttpScope)
  WebSocket(WebSocketScope)
  Lifespan(LifespanScope)
  WebTransport(WebTransportScope)
}

///|
/// The `asgi` sub-dict every scope carries: protocol `version` (`"3.0"`) and
/// the sub-spec `spec_version`.
#derive(Eq)
pub(all) struct AsgiVersion {
  version : String
  spec_version : String
}

///|
pub fn AsgiVersion::default() -> AsgiVersion {
  AsgiVersion::http()
}

///|
pub fn AsgiVersion::http() -> AsgiVersion {
  { version: "3.0", spec_version: "2.5", }
}

///|
pub fn AsgiVersion::websocket() -> AsgiVersion {
  { version: "3.0", spec_version: "2.5", }
}

///|
pub fn AsgiVersion::lifespan() -> AsgiVersion {
  { version: "3.0", spec_version: "2.0", }
}

///|
pub fn AsgiVersion::webtransport() -> AsgiVersion {
  { version: "3.0", spec_version: "1.0", }
}

///|
/// Strict `spec_version` negotiation: is this scope's sub-spec at least
/// `major.minor`?
pub fn AsgiVersion::at_least(
  self : AsgiVersion,
  major~ : Int32,
  minor~ : Int32,
) -> Bool {
  let mut maj = 0
  let mut min = 0
  let mut after_dot = false
  for i in 0..<self.spec_version.length() {
    let c = self.spec_version[i].to_int()
    if c == 46 {
      after_dot = true
    } else if c >= 48 && c <= 57 {
      if after_dot {
        min = min * 10 + (c - 48)
      } else {
        maj = maj * 10 + (c - 48)
      }
    }
  }
  maj > major || (maj == major && min >= minor)
}

///|
/// HTTP connection scope (ASGI `type == "http"`).
pub(all) struct HttpScope {
  http_version : String
  http_method : String
  scheme : String
  path : String
  raw_path : Bytes?
  query_string : Bytes
  root_path : String
  headers : Array[(String, String)]
  client : (String, Int32)?
  server : (String, Int32?)?
  asgi : AsgiVersion
  extensions : Extensions
  state : Map[String, Json]
}

///|
pub fn HttpScope::new(
  http_method~ : String,
  path~ : String,
  http_version~ : String = "1.1",
  scheme~ : String = "http",
  raw_path? : Bytes,
  query_string~ : Bytes = b"",
  root_path~ : String = "",
  headers~ : Array[(String, String)] = [],
  client? : (String, Int32),
  server? : (String, Int32?),
  asgi~ : AsgiVersion = AsgiVersion::default(),
  extensions~ : Extensions = Extensions::none(),
  state~ : Map[String, Json] = Map([]),
) -> HttpScope {
  {
    http_version,
    http_method,
    scheme,
    path,
    raw_path,
    query_string,
    root_path,
    headers,
    client,
    server,
    asgi,
    extensions,
    state,
  }
}

///|
/// Case-insensitive header lookup on `HttpScope`.
#alias("_[_]")
pub fn HttpScope::get_header(self : HttpScope, name : String) -> String? {
  lookup_header(self.headers, name)
}

///|
/// WebSocket connection scope (ASGI `type == "websocket"`).
pub(all) struct WebSocketScope {
  http_version : String
  scheme : String
  path : String
  raw_path : Bytes?
  query_string : Bytes
  root_path : String
  headers : Array[(String, String)]
  client : (String, Int32)?
  server : (String, Int32?)?
  subprotocols : Array[String]
  asgi : AsgiVersion
  extensions : Extensions
  state : Map[String, Json]
}

///|
pub fn WebSocketScope::new(
  path~ : String,
  http_version~ : String = "1.1",
  scheme~ : String = "ws",
  raw_path? : Bytes,
  query_string~ : Bytes = b"",
  root_path~ : String = "",
  headers~ : Array[(String, String)] = [],
  client? : (String, Int32),
  server? : (String, Int32?),
  subprotocols~ : Array[String] = [],
  asgi~ : AsgiVersion = AsgiVersion::default(),
  extensions~ : Extensions = Extensions::none(),
  state~ : Map[String, Json] = Map([]),
) -> WebSocketScope {
  {
    http_version,
    scheme,
    path,
    raw_path,
    query_string,
    root_path,
    headers,
    client,
    server,
    subprotocols,
    asgi,
    extensions,
    state,
  }
}

///|
/// Case-insensitive header lookup on `WebSocketScope`.
#alias("_[_]")
pub fn WebSocketScope::get_header(
  self : WebSocketScope,
  name : String,
) -> String? {
  lookup_header(self.headers, name)
}

///|
/// Choose the subprotocol to accept from those the client offered (RFC 6455 §4.1).
pub fn WebSocketScope::select_subprotocol(
  self : WebSocketScope,
  supported : Array[String],
) -> String? {
  for offered in self.subprotocols {
    if supported.contains(offered) {
      return Some(offered)
    }
  }
  None
}

///|
/// WebTransport over HTTP/3 connection scope (W3C WebTransport / RFC 9297).
pub(all) struct WebTransportScope {
  http_version : String
  scheme : String
  path : String
  raw_path : Bytes?
  query_string : Bytes
  root_path : String
  headers : Array[(String, String)]
  client : (String, Int32)?
  server : (String, Int32?)?
  asgi : AsgiVersion
  extensions : Extensions
  state : Map[String, Json]
}

///|
pub fn WebTransportScope::new(
  path~ : String,
  http_version~ : String = "3",
  scheme~ : String = "https",
  raw_path? : Bytes,
  query_string~ : Bytes = b"",
  root_path~ : String = "",
  headers~ : Array[(String, String)] = [],
  client? : (String, Int32),
  server? : (String, Int32?),
  asgi~ : AsgiVersion = AsgiVersion::webtransport(),
  extensions~ : Extensions = Extensions::none().enable_webtransport(),
  state~ : Map[String, Json] = Map([]),
) -> WebTransportScope {
  {
    http_version,
    scheme,
    path,
    raw_path,
    query_string,
    root_path,
    headers,
    client,
    server,
    asgi,
    extensions,
    state,
  }
}

///|
/// Case-insensitive header lookup on `WebTransportScope`.
#alias("_[_]")
pub fn WebTransportScope::get_header(
  self : WebTransportScope,
  name : String,
) -> String? {
  lookup_header(self.headers, name)
}

///|
/// Lifespan scope (ASGI `type == "lifespan"`).
pub(all) struct LifespanScope {
  asgi : AsgiVersion
  state : Map[String, Json]
}

///|
pub fn LifespanScope::new(
  asgi~ : AsgiVersion = AsgiVersion::lifespan(),
  state~ : Map[String, Json] = Map([]),
) -> LifespanScope {
  { asgi, state, }
}

///|
fn lookup_header(headers : Array[(String, String)], name : String) -> String? {
  let needle = name.to_lower()
  for pair in headers {
    if pair.0.to_lower() == needle {
      return Some(pair.1)
    }
  }
  None
}

///|
pub extend AsgiVersion with Eq::{not_equal, equal}
