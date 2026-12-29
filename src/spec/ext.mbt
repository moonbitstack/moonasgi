///|
/// The `tls` extension's per-connection data (ASGI TLS extension).
#derive(Eq)
pub(all) struct TlsExtension {
  server_cert : String?
  client_cert_chain : Array[String]
  client_cert_name : String?
  client_cert_error : String?
  tls_version : Int32?
  cipher_suite : Int32?
}

///|
/// The scope's `extensions` map, modelled as typed capability flags plus `tls`
/// and an open `custom` map for forward-compatible extension names.
#derive(Eq)
pub(all) struct Extensions {
  tls : TlsExtension?
  http_response_push : Bool
  http_response_trailers : Bool
  http_response_pathsend : Bool
  http_response_zerocopysend : Bool
  http_response_early_hint : Bool
  http_response_informational : Bool
  http_response_debug : Bool
  websocket_http_response : Bool
  webtransport : Bool
  custom : Map[String, Json]
}

///|
pub fn Extensions::none() -> Extensions {
  {
    tls: None,
    http_response_push: false,
    http_response_trailers: false,
    http_response_pathsend: false,
    http_response_zerocopysend: false,
    http_response_early_hint: false,
    http_response_informational: false,
    http_response_debug: false,
    websocket_http_response: false,
    webtransport: false,
    custom: Map([]),
  }
}

///|
/// Advertise an extension this seam does not name.
pub fn Extensions::enable(
  self : Extensions,
  name : String,
  value~ : Json = Json::object(Map([])),
) -> Extensions {
  let custom = Map([])
  for k, v in self.custom {
    custom[k] = v
  }
  custom[name] = value
  { ..self, custom, }
}

///|
pub fn Extensions::get(self : Extensions, name : String) -> Json? {
  self.custom.get(name)
}

///|
pub fn Extensions::enable_push(self : Extensions) -> Extensions {
  { ..self, http_response_push: true, }
}

///|
pub fn Extensions::enable_trailers(self : Extensions) -> Extensions {
  { ..self, http_response_trailers: true, }
}

///|
pub fn Extensions::enable_pathsend(self : Extensions) -> Extensions {
  { ..self, http_response_pathsend: true, }
}

///|
pub fn Extensions::enable_zerocopysend(self : Extensions) -> Extensions {
  { ..self, http_response_zerocopysend: true, }
}

///|
pub fn Extensions::enable_debug(self : Extensions) -> Extensions {
  { ..self, http_response_debug: true, }
}

///|
pub fn Extensions::enable_early_hint(self : Extensions) -> Extensions {
  { ..self, http_response_early_hint: true, }
}

///|
pub fn Extensions::enable_informational(self : Extensions) -> Extensions {
  { ..self, http_response_informational: true, }
}

///|
pub fn Extensions::enable_websocket_http_response(
  self : Extensions,
) -> Extensions {
  { ..self, websocket_http_response: true, }
}

///|
pub fn Extensions::enable_webtransport(self : Extensions) -> Extensions {
  { ..self, webtransport: true, }
}

///|
pub fn Extensions::with_tls(
  self : Extensions,
  tls : TlsExtension,
) -> Extensions {
  { ..self, tls: Some(tls), }
}

///|
pub extend TlsExtension with Eq::{not_equal, equal}

///|
pub extend Extensions with Eq::{not_equal, equal}
