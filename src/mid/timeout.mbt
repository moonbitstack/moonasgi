///|
/// Request timeout middleware backed by an explicitly injected runner
/// (`run(timeout_ms, work) -> completed`). On timeout before response headers
/// are sent, emits a valid `504 Gateway Timeout`. If headers were already sent,
/// suppresses duplicate start frames.
pub(all) struct Timeout {
  timeout_ms : Int32
  runner : async (Int32, async () -> Unit) -> Bool
}

///|
pub fn Timeout::new(
  timeout_ms~ : Int32 = 5000,
  runner~ : async (Int32, async () -> Unit) -> Bool,
) -> Timeout {
  { timeout_ms, runner, }
}

///|
pub impl Layer for Timeout with fn wrap(self, app) {
  (scope, receive, send) => {
    guard scope is Http(_) else {
      app(scope, receive, send)
      return
    }
    let started = Ref(false)
    let completed = (self.runner)(self.timeout_ms, async fn() {
      app(scope, receive, event => {
        if event is HttpResponseStart(..) {
          started.val = true
        }
        send(event)
      })
    })
    if !completed && !started.val {
      send(
        HttpResponseStart(
          status=504,
          headers=[("content-type", "text/plain; charset=utf-8")],
          trailers=false,
        ),
      )
      send(HttpResponseBody(body=b"Gateway Timeout", more_body=false))
    }
  }
}

///|
pub extend Timeout with Layer::{wrap}
