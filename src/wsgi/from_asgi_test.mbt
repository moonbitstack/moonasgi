///|
test "from_asgi adapts streaming ASGI app to synchronous WSGI across all targets" {
  let app : @spec.AsgiApp = (scope, receive, send) => {
    match scope {
      Http(hs) => {
        let req = receive()
        let body = match req {
          HttpRequest(body~, ..) => body
          _ => b""
        }
        send(
          HttpResponseStart(
            status=201,
            headers=[("x-method", hs.http_method), ("x-path", hs.path)],
            trailers=false,
          ),
        )
        send(HttpResponseBody(body=b"echo:", more_body=true))
        send(HttpResponseBody(body~, more_body=false))
      }
      _ => ()
    }
  }
  let wsgi = @wsgi.from_asgi(app)
  let env : @wsgi.Environ = {
    request_method: "POST",
    script_name: "/api",
    path_info: "/items",
    query_string: "q=1",
    content_type: "text/plain",
    content_length: "5",
    server_name: "example.com",
    server_port: "8080",
    server_protocol: "HTTP/1.1",
    remote_addr: "127.0.0.1",
    remote_port: "5000",
    headers: [("accept", "application/json")],
    url_scheme: "https",
    input: b"hello",
  }
  let mut got_status = ""
  let mut got_headers : Array[(String, String)] = []
  let start : @wsgi.StartResponse = (status, headers) => {
    got_status = status
    got_headers = headers
    fn(_b) { () }
  }
  let chunks = wsgi(env, start).collect()
  assert_eq(got_status, "201 Created")
  assert_eq(got_headers, [("x-method", "POST"), ("x-path", "/items")])
  assert_eq(chunks, [b"echo:", b"hello"])
}

///|
test "from_asgi propagates ASGI errors and rejects missing start or reentrancy" {
  let failing : @spec.AsgiApp = (_scope, _receive, _send) => fail("boom")
  let w_fail = @wsgi.from_asgi(failing)
  let env : @wsgi.Environ = {
    request_method: "GET",
    script_name: "",
    path_info: "/",
    query_string: "",
    content_type: "",
    content_length: "",
    server_name: "localhost",
    server_port: "80",
    server_protocol: "HTTP/1.1",
    remote_addr: "",
    remote_port: "",
    headers: [],
    url_scheme: "http",
    input: b"",
  }
  let start : @wsgi.StartResponse = (_s, _h) => fn(_b) { () }
  let raised_boom = try {
    let _ = w_fail(env, start)
    false
  } catch {
    _ => true
  }
  assert_eq(raised_boom, true)

  let no_start : @spec.AsgiApp = (_scope, _receive, _send) => ()
  let raised_missing = try {
    let _ = @wsgi.from_asgi(no_start)(env, start)
    false
  } catch {
    @wsgi.BridgeError::MissingResponseStart => true
    _ => false
  }
  assert_eq(raised_missing, true)

  let reentrant : @spec.AsgiApp = (_scope, _receive, send) => {
    let inner : @spec.AsgiApp = (_s, _r, s2) => {
      s2(HttpResponseStart(status=200, headers=[], trailers=false))
      s2(HttpResponseBody(body=b"ok", more_body=false))
    }
    let _ = @wsgi.from_asgi(inner)(env, start)
    send(HttpResponseStart(status=200, headers=[], trailers=false))
    send(HttpResponseBody(body=b"outer", more_body=false))
  }
  let caught_reentrant = try {
    let _ = @wsgi.from_asgi(reentrant)(env, start)
    false
  } catch {
    @wsgi.BridgeError::ReentrantBridge => true
    _ => false
  }
  assert_eq(caught_reentrant, true)
}

///|
test "from_asgi and to_asgi round-trip preserves status, headers, and body" {
  let wsgi_orig : @wsgi.WsgiApp = (env, start) => {
    let _ = start("200 OK", [("x-env", env.request_method + env.path_info)])
    [b"round-", b"trip"][:].iter()
  }
  let bridged = @wsgi.from_asgi(@wsgi.to_asgi(wsgi_orig))
  let env : @wsgi.Environ = {
    request_method: "GET",
    script_name: "",
    path_info: "/ping",
    query_string: "",
    content_type: "",
    content_length: "",
    server_name: "localhost",
    server_port: "80",
    server_protocol: "HTTP/1.1",
    remote_addr: "",
    remote_port: "",
    headers: [],
    url_scheme: "http",
    input: b"",
  }
  let mut st = ""
  let mut hdrs : Array[(String, String)] = []
  let out = bridged(env, (s, h) => {
    st = s
    hdrs = h
    fn(_b) { () }
  }).collect()
  assert_eq(st, "200 OK")
  assert_eq(hdrs, [("x-env", "GET/ping")])
  assert_eq(out, [b"round-", b"trip"])
}
