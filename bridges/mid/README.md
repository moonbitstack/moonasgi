# moonasgi-mid

Application-level middleware (`Layer`, `Cors`, `Gzip`, `RateLimit`, `Quota`, `Session`, `Auth`) for [`moonbitstack/moonasgi`](https://github.com/moonbitstack/moonasgi).

The stack is a list, first element outermost, and it drives a whole request:

```moonbit
let app : @moonasgi.AsgiApp = async fn(_scope, receive, send) {
  ignore(receive())
  send(@moonasgi.Event::HttpResponseStart(status=200, headers=[], trailers=false))
  send(@moonasgi.Event::HttpResponseBody(body=b"ok", more_body=false))
}

let stacked = @mid.stack(
  [
    @mid.server_errors,
    @mid.TrustedHosts::new(hosts=["example.com"]),
    @mid.cors,
    @mid.gzip,
  ],
  app,
)

let statuses : Array[Int32] = []
for host in ["example.com", "evil.example"] {
  stacked(
    @moonasgi.Scope::Http(
      @moonasgi.HttpScope::new(
        http_method="GET",
        path="/",
        headers=[("host", host)],
      ),
    ),
    async fn() { @moonasgi.Event::HttpRequest(body=b"", more_body=false) },
    async fn(event) {
      if event is @moonasgi.Event::HttpResponseStart(status~, ..) {
        statuses.push(status)
      }
    },
  )
}

assert_eq(statuses, [200, 400])
```

Each middleware is a record, so a preset can be adjusted in place — `{ ..@mid.gzip, level: 1 }` says the same as `Gzip::new(level=1)`.

### Rate limit headers

```moonbit
let limited = @mid.RateLimit::new(rate=2.0, burst=8.0, headers=true)

let announced : Array[(String, String)] = []
limited.wrap(app)(
  @moonasgi.Scope::Http(
    @moonasgi.HttpScope::new(
      http_method="GET",
      path="/",
      client=("203.0.113.7", 50000),
    ),
  ),
  async fn() { @moonasgi.Event::HttpRequest(body=b"", more_body=false) },
  async fn(event) {
    if event is @moonasgi.Event::HttpResponseStart(headers~, ..) {
      for header in headers {
        if header.0.has_prefix("ratelimit") {
          announced.push(header)
        }
      }
    }
  },
)

assert_eq(announced, [
  ("ratelimit-policy", "\"default\";q=8;w=4"),
  ("ratelimit", "\"default\";r=7;t=1"),
])
```

`RateLimitPolicy` and `ServiceLimit` encode the quota header items directly:

```moonbit
let quota : @mid.RateLimitPolicy = {
  name: "peruser",
  quota: 100,
  window: Some(60),
  unit: None,
  key: None,
  extra: [],
}
let left : @mid.ServiceLimit = {
  name: "peruser",
  remaining: 60,
  window: Some(58),
  key: None,
  extra: [],
}

assert_eq(quota.encode(), "\"peruser\";q=100;w=60")
assert_eq(left.encode(), "\"peruser\";r=60;t=58")
```

### Sessions and identity

```moonbit
let sessions : @mid.Sessions = @mid.Sessions::new(
  secret=@utf8.encode("a secret only the server knows"),
)

let login : @moonasgi.AsgiApp = async fn(scope, receive, send) {
  ignore(receive())
  @mid.session(scope)["user"] = Json::string("ada")
  send(
    @moonasgi.Event::HttpResponseStart(
      status=303,
      headers=[("location", "/me")],
      trailers=false,
    ),
  )
  send(@moonasgi.Event::HttpResponseBody(body=b"", more_body=false))
}
```

Identity is resolved by a `Backend`:

```moonbit
let backend : &@mid.Backend = @mid.BackendFn(fn(scope) {
  match @mid.session(scope).get("user") {
    Some(name) => @mid.Identity::of(Json::object(Map([("name", name)])))
    None => @mid.Identity::anonymous()
  }
})

let guarded = sessions.wrap(@mid.Auth::new(backend).wrap(login))
```
