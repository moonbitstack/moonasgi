///|
/// The `asgi` sub-dict: the protocol version and the sub-specification's.
pub impl ToJson for AsgiVersion with fn to_json(self) {
  Json::object(
    Map([
      ("version", Json::string(self.version)),
      ("spec_version", Json::string(self.spec_version)),
    ]),
  )
}

///|
/// The `extensions` sub-dict.
pub impl ToJson for Extensions with fn to_json(self) {
  let out = Map([])
  let advertise = fn(name : String) { out[name] = Json::object(Map([])) }
  if self.http_response_push {
    advertise("http.response.push")
  }
  if self.http_response_trailers {
    advertise("http.response.trailers")
  }
  if self.http_response_pathsend {
    advertise("http.response.pathsend")
  }
  if self.http_response_zerocopysend {
    advertise("http.response.zerocopysend")
  }
  if self.http_response_early_hint {
    advertise("http.response.early_hint")
  }
  if self.http_response_informational {
    advertise("http.response.informational")
  }
  if self.http_response_debug {
    advertise("http.response.debug")
  }
  if self.websocket_http_response {
    advertise("websocket.http.response")
  }
  if self.webtransport {
    advertise("webtransport")
  }
  for name, value in self.custom {
    out[name] = value
  }
  match self.tls {
    Some(tls) => out["tls"] = tls.to_json()
    None => ()
  }
  Json::object(out)
}

///|
/// The `tls` extension's data.
pub impl ToJson for TlsExtension with fn to_json(self) {
  Json::object(
    Map([
      ("server_cert", optional(self.server_cert, Json::string)),
      (
        "client_cert_chain",
        Json::array(self.client_cert_chain.map(Json::string)),
      ),
      ("client_cert_name", optional(self.client_cert_name, Json::string)),
      ("client_cert_error", optional(self.client_cert_error, Json::string)),
      ("tls_version", optional(self.tls_version, integer)),
      ("cipher_suite", optional(self.cipher_suite, integer)),
    ]),
  )
}

///|
/// The HTTP scope dict.
pub impl ToJson for HttpScope with fn to_json(self) {
  dict("http", [
    ("asgi", self.asgi.to_json()),
    ("http_version", Json::string(self.http_version)),
    ("method", Json::string(self.http_method)),
    ("scheme", Json::string(self.scheme)),
    ("path", Json::string(self.path)),
    ("raw_path", optional(self.raw_path, bytes_text)),
    ("query_string", bytes_text(self.query_string)),
    ("root_path", Json::string(self.root_path)),
    ("headers", headers_value(self.headers)),
    ("client", peer(self.client)),
    ("server", server_peer(self.server)),
    ("extensions", self.extensions.to_json()),
    ("state", Json::object(self.state)),
  ])
}

///|
/// The WebSocket scope dict.
pub impl ToJson for WebSocketScope with fn to_json(self) {
  dict("websocket", [
    ("asgi", self.asgi.to_json()),
    ("http_version", Json::string(self.http_version)),
    ("scheme", Json::string(self.scheme)),
    ("path", Json::string(self.path)),
    ("raw_path", optional(self.raw_path, bytes_text)),
    ("query_string", bytes_text(self.query_string)),
    ("root_path", Json::string(self.root_path)),
    ("headers", headers_value(self.headers)),
    ("client", peer(self.client)),
    ("server", server_peer(self.server)),
    ("subprotocols", Json::array(self.subprotocols.map(Json::string))),
    ("extensions", self.extensions.to_json()),
    ("state", Json::object(self.state)),
  ])
}

///|
/// The lifespan scope dict.
pub impl ToJson for LifespanScope with fn to_json(self) {
  dict("lifespan", [
    ("asgi", self.asgi.to_json()),
    ("state", Json::object(self.state)),
  ])
}

///|
/// The WebTransport scope dict (W3C WebTransport over HTTP/3).
pub impl ToJson for WebTransportScope with fn to_json(self) {
  dict("webtransport", [
    ("asgi", self.asgi.to_json()),
    ("http_version", Json::string(self.http_version)),
    ("scheme", Json::string(self.scheme)),
    ("path", Json::string(self.path)),
    ("raw_path", optional(self.raw_path, bytes_text)),
    ("query_string", bytes_text(self.query_string)),
    ("root_path", Json::string(self.root_path)),
    ("headers", headers_value(self.headers)),
    ("client", peer(self.client)),
    ("server", server_peer(self.server)),
    ("extensions", self.extensions.to_json()),
    ("state", Json::object(self.state)),
  ])
}

///|
/// Any scope's dict, whichever of the four it is.
pub impl ToJson for Scope with fn to_json(self) {
  match self {
    Http(scope) => scope.to_json()
    WebSocket(scope) => scope.to_json()
    Lifespan(scope) => scope.to_json()
    WebTransport(scope) => scope.to_json()
  }
}

///|
pub extend AsgiVersion with ToJson::{to_json}

///|
pub extend Extensions with ToJson::{to_json}

///|
pub extend TlsExtension with ToJson::{to_json}

///|
pub extend HttpScope with ToJson::{to_json}

///|
pub extend WebSocketScope with ToJson::{to_json}

///|
pub extend WebTransportScope with ToJson::{to_json}

///|
pub extend LifespanScope with ToJson::{to_json}

///|
pub extend Scope with ToJson::{to_json}
