// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Negotiated streaming response compression (`zstd`, `gzip`, `deflate`)
/// backed by `@moonzip`'s streaming writers.
#derive(Eq, Debug)
pub(all) struct Compress {
  minimum : Int32
  level : Int32
  zstd : Bool
  gzip : Bool
  deflate : Bool
}

///|
pub extend Compress with Eq::{equal, not_equal}

///|
pub extend Compress with Debug::{to_repr}

///|
pub let compress : Compress = {
  minimum: 500,
  level: 6,
  zstd: true,
  gzip: true,
  deflate: true,
}

///|
pub fn Compress::new(
  minimum~ : Int32 = compress.minimum,
  level~ : Int32 = compress.level,
  zstd~ : Bool = true,
  gzip~ : Bool = true,
  deflate~ : Bool = true,
) -> Compress {
  { minimum, level, zstd, gzip, deflate, }
}

///|
/// Compatibility alias for callers using `Gzip`.
#derive(Eq, Debug)
pub(all) struct Gzip {
  minimum : Int32
  level : Int32
}

///|
pub extend Gzip with Eq::{equal, not_equal}

///|
pub extend Gzip with Debug::{to_repr}

///|
pub let gzip : Gzip = { minimum: 500, level: 9, }

///|
pub fn Gzip::new(
  minimum~ : Int32 = gzip.minimum,
  level~ : Int32 = gzip.level,
) -> Gzip {
  { minimum, level, }
}

///|
fn parse_q(entry : StringView) -> Double {
  for part in entry.split(";") {
    let trimmed = part.trim(chars=" ").to_lower()
    if trimmed.has_prefix("q=") {
      let raw = trimmed.exact_view(start=2).trim(chars=" ")
      let q = try Some(@string.parse_double(raw)) catch {
        _ => None
      } noraise {
        v => v
      }
      return q.unwrap_or(0.0)
    }
  }
  1.0
}

///|
fn Compress::negotiate(
  self : Compress,
  headers : Array[(String, String)],
) -> String? {
  guard header(headers, "accept-encoding") is Some(raw) else { return None }
  let mut best_name : String? = None
  let mut best_q = 0.0
  let mut best_rank = 0
  for item in raw.split(",") {
    let semi = match item.find(";") {
      Some(idx) => item.exact_view(end=idx)
      None => item
    }
    let enc = semi.trim(chars=" ").to_lower().to_owned()
    let q = parse_q(item)
    if q <= 0.0 {
      continue
    }
    let rank = match enc {
      "zstd" if self.zstd => 3
      "gzip" if self.gzip => 2
      "deflate" if self.deflate => 1
      _ => 0
    }
    if rank > 0 && (q > best_q || (q == best_q && rank > best_rank)) {
      best_q = q
      best_rank = rank
      best_name = Some(enc)
    }
  }
  best_name
}

///|
fn bypass_headers(headers : Array[(String, String)]) -> Bool {
  if header(headers, "content-encoding") is Some(_) {
    return true
  }
  if header(headers, "content-type") is Some(t) &&
    t.to_lower().has_prefix("text/event-stream") {
    return true
  }
  if header(headers, "cache-control") is Some(cc) &&
    cc.to_lower().contains("no-transform") {
    return true
  }
  false
}

///|
priv enum ActiveWriter {
  Zstd(@zstd.Writer)
  Gzip(@gzip.Writer)
  Deflate(@deflate.Writer)
}

///|
fn open_writer(encoding : String, level : Int32) -> ActiveWriter {
  match encoding {
    "zstd" => Zstd(@zstd.Writer::new(level~))
    "deflate" => Deflate(@deflate.Writer::new(level~))
    _ => Gzip(@gzip.Writer::new(level~))
  }
}

///|
fn ActiveWriter::push_chunk(self : ActiveWriter, chunk : BytesView) -> Bytes {
  match self {
    Zstd(w) => w.push(chunk)
    Gzip(w) => w.push(chunk) catch { _ => b"" }
    Deflate(w) => w.push(chunk) catch { _ => b"" }
  }
}

///|
fn ActiveWriter::finish_stream(self : ActiveWriter) -> Bytes {
  match self {
    Zstd(w) => w.finish()
    Gzip(w) => w.finish() catch { _ => b"" }
    Deflate(w) => w.finish() catch { _ => b"" }
  }
}

///|
pub impl Layer for Compress with fn wrap(self, app) {
  (scope, receive, send) => {
    guard scope is Http(h) && self.negotiate(h.headers) is Some(encoding) else {
      app(scope, receive, send)
      return
    }
    let held : Ref[@spec.Event?] = Ref(None)
    let decided = Ref(false)
    let writer : Ref[ActiveWriter?] = Ref(None)
    app(scope, receive, event => {
      if decided.val {
        match (event, writer.val) {
          (HttpResponseBody(body~, more_body~), Some(w)) => {
            let out = w.push_chunk(body[:])
            if more_body {
              if out.length() > 0 {
                send(HttpResponseBody(body=out, more_body=true))
              }
            } else {
              let tail = w.finish_stream()
              writer.val = None
              if out.length() > 0 {
                send(HttpResponseBody(body=out, more_body=true))
              }
              send(HttpResponseBody(body=tail, more_body=false))
            }
          }
          (other, _) => send(other)
        }
        return
      }
      match (event, held.val) {
        (HttpResponseStart(..), _) => held.val = Some(event)
        (
          HttpResponseBody(body~, more_body~),
          Some(HttpResponseStart(status~, headers~, trailers~)),
        ) => {
          decided.val = true
          held.val = None
          let skip = bypass_headers(headers) ||
            (!more_body && body.length() < self.minimum)
          if skip {
            send(HttpResponseStart(status~, headers~, trailers~))
            send(event)
          } else if !more_body {
            let w = open_writer(encoding, self.level)
            let p1 = w.push_chunk(body[:])
            let p2 = w.finish_stream()
            let packed = p1 + p2
            let headers = put(headers, "content-encoding", encoding)
              |> put("content-length", packed.length().to_string())
              |> vary("Accept-Encoding")
            send(HttpResponseStart(status~, headers~, trailers~))
            send(HttpResponseBody(body=packed, more_body=false))
          } else {
            let w = open_writer(encoding, self.level)
            writer.val = Some(w)
            let out = w.push_chunk(body[:])
            let headers = drop_header(headers, "content-length")
              |> put("content-encoding", encoding)
              |> vary("Accept-Encoding")
            send(HttpResponseStart(status~, headers~, trailers~))
            if out.length() > 0 {
              send(HttpResponseBody(body=out, more_body=true))
            }
          }
        }
        (other, Some(start)) => {
          decided.val = true
          held.val = None
          send(start)
          send(other)
        }
        (other, None) => send(other)
      }
    })
    if held.val is Some(start) {
      send(start)
    }
  }
}

///|
fn drop_header(
  headers : Array[(String, String)],
  name : String,
) -> Array[(String, String)] {
  let needle = name.to_lower()
  headers.filter(pair => pair.0.to_lower() != needle)
}

///|
pub impl Layer for Gzip with fn wrap(self, app) {
  let c : Compress = {
    minimum: self.minimum,
    level: self.level,
    zstd: false,
    gzip: true,
    deflate: false,
  }
  c.wrap(app)
}

///|
pub extend Compress with Layer::{wrap}

///|
pub extend Gzip with Layer::{wrap}
