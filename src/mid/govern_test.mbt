///|
async test "proxy cidr blocks leftmost spoofing" {
  let layer = @mid.ProxyHeaders::new(trusted=["10.0.0.0/8", "127.0.0.0/8"])
  let scope = @spec.Scope::Http(
    @spec.HttpScope::new(
      http_method="GET",
      path="/",
      client=("10.1.2.3", 1234),
      headers=[
        ("x-forwarded-for", "1.1.1.1, 203.0.113.9, 10.9.8.7"),
        ("x-forwarded-proto", "https"),
      ],
    ),
  )
  let out = drive(layer.wrap(reporting()), scope)
  assert_eq(@utf8.decode_lossy(body(out)[:]), "203.0.113.9 https")
}

///|
async test "compress negotiates zstd over gzip and respects no-transform" {
  let layer = @mid.Compress::new(minimum=1)
  let zstd_ev = drive(
    layer.wrap(answering([big])),
    http("GET", "/", [("accept-encoding", "gzip;q=0.5, zstd;q=1.0")]),
  )
  assert_eq(value(start(zstd_ev).1, "content-encoding"), Some("zstd"))
  assert_true(body(zstd_ev).length() < big.length())

  let bypass_ev = drive(
    layer.wrap(answering([big], headers=[("cache-control", "no-transform")])),
    http("GET", "/", [("accept-encoding", "zstd, gzip")]),
  )
  assert_eq(value(start(bypass_ev).1, "content-encoding"), None)
}

///|
async test "requestid preserves valid incoming id and replaces invalid id" {
  let layer = @mid.RequestId::new(generate=fn() { "gen-42" })
  let ok_ev = drive(
    layer.wrap(answering([b"ok"])),
    http("GET", "/", [("x-request-id", "abc-123.ok")]),
  )
  assert_eq(value(start(ok_ev).1, "x-request-id"), Some("abc-123.ok"))

  let bad_ev = drive(
    layer.wrap(answering([b"ok"])),
    http("GET", "/", [("x-request-id", "bad id with spaces!")]),
  )
  assert_eq(value(start(bad_ev).1, "x-request-id"), Some("gen-42"))
}

///|
async test "timeout returns 504 before headers and avoids duplicate start after headers" {
  let slow = @mid.Timeout::new(timeout_ms=10, runner=async fn(_ms, _work) {
    @async.pause()
    false
  })
  let r1 = drive(slow.wrap(answering([b"never"])), http("GET", "/", []))
  assert_eq(start(r1).0, 504)
  assert_eq(@utf8.decode_lossy(body(r1)[:]), "Gateway Timeout")

  let partial = @mid.Timeout::new(timeout_ms=10, runner=async fn(_ms, work) {
    work()
    false
  })
  let r2 = drive(partial.wrap(answering([b"already"])), http("GET", "/", []))
  let starts = r2.filter(e => e is HttpResponseStart(..))
  assert_eq(starts.length(), 1)
  assert_eq(start(r2).0, 200)
}

///|
async test "sessions support zero-downtime key rotation" {
  let old_secret = b"old-secret"
  let new_secret = b"new-secret"
  let old_layer = @mid.Sessions::new(secret=old_secret, clock=fn() { 1000L })
  let write_app : @spec.AsgiApp = async fn(scope, receive, send) {
    ignore(receive())
    @mid.session(scope)["user"] = Json::string("ada")
    send(HttpResponseStart(status=200, headers=[], trailers=false))
    send(HttpResponseBody(body=b"ok", more_body=false))
  }
  let res = drive(old_layer.wrap(write_app), http("GET", "/", []))
  let set_cookie = value(start(res).1, "set-cookie").unwrap()
  let pair = set_cookie.split(";").collect()[0].to_owned()

  let rotated = @mid.Sessions::new(secret=new_secret, secrets=[old_secret], clock=fn() {
    1005L
  })
  let seen : Array[String] = []
  let read_app : @spec.AsgiApp = async fn(scope, receive, send) {
    ignore(receive())
    match @mid.session(scope).get("user") {
      Some(Json::String(u)) => seen.push(u)
      _ => ()
    }
    send(HttpResponseStart(status=200, headers=[], trailers=false))
    send(HttpResponseBody(body=b"ok", more_body=false))
  }
  ignore(drive(rotated.wrap(read_app), http("GET", "/", [("cookie", pair)])))
  assert_eq(seen, ["ada"])
}
