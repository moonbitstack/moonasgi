///|
/// A server-side push promise captured by the `TestClient`.
#derive(Eq, Debug)
pub(all) struct PushPromise {
  path : String
  headers : Array[(String, String)]
}

///|
/// First push-request header matching `name`.
pub fn PushPromise::header(self : PushPromise, name : String) -> String? {
  for pair in self.headers {
    if pair.0 == name {
      return Some(pair.1)
    }
  }
  None
}

///|
/// A `http.response.zerocopysend` message captured by the `TestClient` with
/// 64-bit `offset` / `count` to support files larger than 2 GiB.
#derive(Eq, Debug)
pub(all) struct ZeroCopySend {
  fd : Int32
  offset : Int64?
  count : Int64?
}

///|
/// The materialised result of driving an HTTP application in-process.
#derive(Eq, Debug)
pub(all) struct TestResponse {
  status : Int32
  headers : Array[(String, String)]
  body : Bytes
  trailers : Array[(String, String)]
  pushes : Array[PushPromise]
  pathsend : String?
  zerocopysend : ZeroCopySend?
  debug : Array[Json]
  early_hints : Array[Array[String]]
  informational : Array[(Int32, Array[(String, String)])]
}

///|
/// First response header matching `name` (case-insensitive).
pub fn TestResponse::header(self : TestResponse, name : String) -> String? {
  let needle = name.to_lower()
  for pair in self.headers {
    if pair.0.to_lower() == needle {
      return Some(pair.1)
    }
  }
  None
}

///|
/// First trailing header matching `name`.
pub fn TestResponse::trailer(self : TestResponse, name : String) -> String? {
  let needle = name.to_lower()
  for pair in self.trailers {
    if pair.0.to_lower() == needle {
      return Some(pair.1)
    }
  }
  None
}

///|
/// The response body decoded as UTF-8 (lossy).
pub fn TestResponse::text(self : TestResponse) -> String {
  @utf8.decode_lossy(self.body[:])
}

///|
/// The response body parsed strictly as JSON.
pub fn TestResponse::json(self : TestResponse) -> Json raise {
  @moonjson.loads(@utf8.decode_lossy(self.body[:]), flavor=@moonjson.strict)
}

///|
/// Fold an outbound event stream into a `TestResponse`.
pub fn reassemble(events : Array[@spec.Event]) -> TestResponse {
  let mut status = 0
  let mut headers : Array[(String, String)] = []
  let buf = Buffer()
  let trailers : Array[(String, String)] = []
  let pushes : Array[PushPromise] = []
  let mut pathsend : String? = None
  let mut zerocopysend : ZeroCopySend? = None
  let debug : Array[Json] = []
  let early_hints : Array[Array[String]] = []
  let informational : Array[(Int32, Array[(String, String)])] = []
  for ev in events {
    match ev {
      HttpResponseStart(status=s, headers=h, trailers=_) => {
        status = s
        headers = h
      }
      HttpResponseBody(body=b, more_body=_) => buf.write_bytesview(b[:])
      HttpResponseInformational(status=s, headers=h) =>
        informational.push((s, h))
      HttpResponseTrailers(headers=h, more_trailers=_) =>
        for pair in h {
          trailers.push(pair)
        }
      HttpResponsePush(path=p, headers=h) =>
        pushes.push({ path: p, headers: h, })
      HttpResponsePathSend(path=p) => pathsend = Some(p)
      HttpResponseZeroCopySend(fd~, offset~, count~, more_body=_) =>
        zerocopysend = Some({ fd, offset, count, })
      HttpResponseDebug(info~) => debug.push(info)
      HttpResponseEarlyHint(links=l) => early_hints.push(l)
      _ => ()
    }
  }
  {
    status,
    headers,
    body: buf.to_bytes(),
    trailers,
    pushes,
    pathsend,
    zerocopysend,
    debug,
    early_hints,
    informational,
  }
}

///|
pub extend PushPromise with Eq::{not_equal, equal}

///|
pub extend PushPromise with Debug::{to_repr}

///|
pub extend ZeroCopySend with Eq::{not_equal, equal}

///|
pub extend ZeroCopySend with Debug::{to_repr}

///|
pub extend TestResponse with Eq::{not_equal, equal}

///|
pub extend TestResponse with Debug::{to_repr}
