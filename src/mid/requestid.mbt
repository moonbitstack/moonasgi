///|
/// Request correlation ID middleware (`X-Request-Id`): validates an incoming ID
/// or calls the injected generator, records it in `scope.state["request_id"]`,
/// and echoes it on the response header.
pub(all) struct RequestId {
  header_name : String
  state_key : String
  generate : () -> String
}

///|
pub fn RequestId::new(
  header_name~ : String = "x-request-id",
  state_key~ : String = "request_id",
  generate~ : () -> String,
) -> RequestId {
  { header_name: header_name.to_lower(), state_key, generate, }
}

///|
fn valid_request_id(raw : String) -> Bool {
  if raw.is_empty() || raw.length() > 128 {
    return false
  }
  for i in 0..<raw.length() {
    let c = raw[i].to_int()
    let ok = (c >= 48 && c <= 57) ||
      (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      c == 45 ||
      c == 46 ||
      c == 95
    if !ok {
      return false
    }
  }
  true
}

///|
pub impl Layer for RequestId with fn wrap(self, app) {
  (scope, receive, send) => {
    let headers = scope_headers(scope)
    let incoming = header(headers, self.header_name)
    let id = match incoming {
      Some(v) if valid_request_id(v) => v
      _ => (self.generate)()
    }
    let state = state_of(scope)
    state[self.state_key] = Json::string(id)
    app(scope, receive, event => {
      match event {
        HttpResponseStart(status~, headers~, trailers~) => {
          let out = put(headers, self.header_name, id)
          send(HttpResponseStart(status~, headers=out, trailers~))
        }
        WebSocketHttpResponseStart(status~, headers~, trailers~) => {
          let out = put(headers, self.header_name, id)
          send(WebSocketHttpResponseStart(status~, headers=out, trailers~))
        }
        other => send(other)
      }
    })
  }
}

///|
pub extend RequestId with Layer::{wrap}
