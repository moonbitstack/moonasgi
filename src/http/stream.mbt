///|
/// A streamed outbound response with optional `103 Early Hints`, general `1xx`
/// informational responses, chunked body frames, and trailing headers.
#derive(Eq)
pub(all) struct StreamingResponse {
  status : Int32
  headers : Array[(String, String)]
  chunks : Array[Bytes]
  trailers : Array[(String, String)]
  early_hints : Array[Array[String]]
  informational : Array[(Int32, Array[(String, String)])]
}

///|
pub fn StreamingResponse::new(
  chunks~ : Array[Bytes],
  status~ : Int32 = 200,
  headers~ : Array[(String, String)] = [],
  trailers~ : Array[(String, String)] = [],
  early_hints~ : Array[Array[String]] = [],
  informational~ : Array[(Int32, Array[(String, String)])] = [],
) -> StreamingResponse {
  { status, headers, chunks, trailers, early_hints, informational, }
}

///|
/// Lower a `StreamingResponse` into its ASGI outbound event sequence.
pub fn StreamingResponse::events(
  self : StreamingResponse,
) -> Array[@spec.Event] {
  let has_trailers = self.trailers.length() > 0
  let out : Array[@spec.Event] = []
  for info in self.informational {
    out.push(HttpResponseInformational(status=info.0, headers=info.1))
  }
  for links in self.early_hints {
    out.push(HttpResponseEarlyHint(links~))
  }
  out.push(
    HttpResponseStart(
      status=self.status,
      headers=self.headers,
      trailers=has_trailers,
    ),
  )
  if self.chunks.length() == 0 {
    out.push(HttpResponseBody(body=b"", more_body=false))
  } else {
    for i = 0; i < self.chunks.length(); i = i + 1 {
      let last = i == self.chunks.length() - 1
      out.push(HttpResponseBody(body=self.chunks[i], more_body=!last))
    }
  }
  if has_trailers {
    out.push(HttpResponseTrailers(headers=self.trailers, more_trailers=false))
  }
  out
}

///|
/// An async streaming response producer that emits `1xx` informational
/// responses, body chunks, and optional trailers directly onto `send`.
pub(all) struct AsyncStreamingResponse {
  status : Int32
  headers : Array[(String, String)]
  informational : Array[(Int32, Array[(String, String)])]
  early_hints : Array[Array[String]]
  produce : async (async (Bytes) -> Unit) -> Unit
  trailers : Array[(String, String)]
}

///|
pub fn AsyncStreamingResponse::new(
  produce~ : async (async (Bytes) -> Unit) -> Unit,
  status~ : Int32 = 200,
  headers~ : Array[(String, String)] = [],
  informational~ : Array[(Int32, Array[(String, String)])] = [],
  early_hints~ : Array[Array[String]] = [],
  trailers~ : Array[(String, String)] = [],
) -> AsyncStreamingResponse {
  { status, headers, informational, early_hints, produce, trailers, }
}

///|
/// Stream this response to an ASGI `Send` callback.
pub async fn AsyncStreamingResponse::send_to(
  self : AsyncStreamingResponse,
  send : @spec.Send,
) -> Unit {
  let has_trailers = self.trailers.length() > 0
  for info in self.informational {
    send(HttpResponseInformational(status=info.0, headers=info.1))
  }
  for links in self.early_hints {
    send(HttpResponseEarlyHint(links~))
  }
  send(
    HttpResponseStart(
      status=self.status,
      headers=self.headers,
      trailers=has_trailers,
    ),
  )
  let wrote = Ref(false)
  (self.produce)(async fn(chunk) {
    wrote.val = true
    send(HttpResponseBody(body=chunk, more_body=true))
  })
  send(HttpResponseBody(body=b"", more_body=false))
  if has_trailers {
    send(HttpResponseTrailers(headers=self.trailers, more_trailers=false))
  }
  ignore(wrote.val)
}

///|
pub extend StreamingResponse with Eq::{not_equal, equal}
