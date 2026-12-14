///|
priv struct SharedMemoryBuckets {
  entries : Map[String, (@moonward.Tokens, Int64)]
}

///|
impl @mid.Buckets for SharedMemoryBuckets with fn load(self, key) {
  self.entries.get(key)
}

///|
impl @mid.Buckets for SharedMemoryBuckets with fn store(
  self,
  key,
  tokens,
  expected_version~,
) {
  let current = match self.entries.get(key) {
    Some((_, v)) => v
    None => 0L
  }
  if current != expected_version {
    return false
  }
  self.entries[key] = (tokens, current + 1L)
  true
}

///|
#coverage.skip
async fn main {
  let store : SharedMemoryBuckets = { entries: Map([]), }
  let now = Ref(0L)
  let base : @spec.AsgiApp = async fn(_scope, receive, send) {
    ignore(receive())
    send(HttpResponseStart(status=200, headers=[], trailers=false))
    send(HttpResponseBody(body=@utf8.encode("ok"), more_body=false))
  }
  let custom_header : @mid.Wrap = @mid.Wrap(app => {
    (scope, receive, send) => {
      app(scope, receive, ev => {
        match ev {
          HttpResponseStart(status~, headers~, trailers~) =>
            send(
              HttpResponseStart(
                status~,
                headers=[..headers, ("x-custom-layer", "1")],
                trailers~,
              ),
            )
          other => send(other)
        }
      })
    }
  })
  let app = @mid.stack(
    [
      custom_header,
      @mid.RateLimit::new(
        rate=1.0,
        burst=2.0,
        headers=true,
        clock=() => now.val,
        buckets=store,
      ),
    ],
    base,
  )
  let client = @testing.Client::new(app)
  let r1 = client.get("/")
  let r2 = client.get("/")
  let r3 = client.get("/")
  println(
    "moonasgi 22-custom-buckets: statuses=[\{r1.status}, \{r2.status}, \{r3.status}]",
  )
}
