///|
pub fn clamp_status(
  code : Int32,
) -> Int32 where {
  proof_ensure: r => valid_http_status(r),
} {
  if code < 100 {
    100
  } else if code > 599 {
    599
  } else {
    code
  }
}

///|
#proof_pure
pub fn is_redirect(code : Int32) -> Bool {
  code >= 300 && code <= 399
}

///|
pub fn remaining_body_budget(
  limit : Int32,
  received : Int32,
) -> Int32 where {
  proof_require: limit >= 0 && received >= 0,
  proof_ensure: r => r >= 0 && r <= limit,
} {
  if received >= limit {
    0
  } else {
    limit - received
  }
}

///|
pub fn status_in_valid_range(
  code : Int32,
) -> Bool where {
  proof_require: valid_http_status(code),
  proof_ensure: r => r,
} {
  code >= 100 && code <= 599
}

///|
/// Monotone HTTP response phase transition:
/// 0 = Init, 1 = Informational/EarlyHint, 2 = Started, 3 = BodyDone, 4 = Done.
/// Any transition always moves to a phase >= current and stays within 0..4.
pub fn law_asgi_http_phase_monotone(
  current : Int32,
  target : Int32,
) -> Int32 where {
  proof_require: valid_http_phase(current) && valid_http_phase(target),
  proof_ensure: r => r >= current && valid_http_phase(r),
} {
  if target >= current {
    target
  } else {
    current
  }
}

///|
/// Prefix mount length conservation: stripping `prefix_len` bytes from `path_len`
/// and adding it to `root_len` preserves the combined logical length.
pub fn law_mount_prefix_roundtrip(
  root_len : Int32,
  path_len : Int32,
  prefix_len : Int32,
) -> Bool where {
  proof_require: root_len >= 0 &&
  prefix_len >= 0 &&
  path_len >= prefix_len &&
  root_len <= 1_000_000 &&
  path_len <= 1_000_000,
  proof_ensure: r => r,
} {
  let new_root = root_len + prefix_len
  let new_path = path_len - prefix_len
  new_root + new_path == root_len + path_len
}

///|
/// Zero-copy send span non-overflow: when `offset >= 0`, `count >= 0`, and
/// `count <= file_len - offset`, the end offset stays within `[offset, file_len]`.
pub fn law_zerocopy_span_no_overflow(
  file_len : Int64,
  offset : Int64,
  count : Int64,
) -> Bool where {
  proof_require: file_len >= 0 &&
  offset >= 0 &&
  offset <= file_len &&
  count >= 0 &&
  count <= file_len - offset,
  proof_ensure: r => r,
} {
  let stop = offset + count
  stop >= offset && stop <= file_len
}

///|
/// RFC 9000 / WebTransport stream ID directionality: low 2 bits encode
/// initiator (bit 0: 0=client, 1=server) and direction (bit 1: 0=bidi, 1=uni).
pub fn law_wt_stream_id_direction(
  stream_id : Int32,
) -> Bool where {
  proof_require: stream_id >= 0,
  proof_ensure: r => r,
} {
  let kind = stream_id % 4
  kind >= 0 && kind <= 3
}

///|
/// Lifespan 2.0 monotone lifecycle transition:
/// 0 = Init, 1 = Starting, 2 = Running, 3 = ShuttingDown, 4 = Stopped, 5 = Failed.
/// Transitions never move backwards and terminal states (4, 5) remain absorbing.
pub fn law_asgi_lifespan_phase_monotone(
  current : Int32,
  target : Int32,
) -> Int32 where {
  proof_require: valid_lifespan_phase(current) && valid_lifespan_phase(target),
  proof_ensure: r => {
    r >= current &&
    valid_lifespan_phase(r) &&
    ((current != 4 && current != 5) || r == current)
  },
} {
  if current == 4 || current == 5 {
    current
  } else if target >= current {
    target
  } else {
    current
  }
}

///|
/// HTTP `http.response.trailers` emission invariant: trailers may be emitted only
/// when promised by `HttpResponseStart`, after the body terminates, and before
/// a prior terminal trailers frame closes the trailer section.
pub fn law_asgi_trailers_after_body(
  trailers_promised : Bool,
  body_done : Bool,
  trailers_done : Bool,
) -> Bool where {
  proof_ensure: r => !r || (trailers_promised && body_done && !trailers_done),
} {
  trailers_promised && body_done && !trailers_done
}

///|
/// WebSocket / WebTransport session frame gating:
/// 0 = Connecting, 1 = Open, 2 = Closed, 3 = Rejected.
/// Data frames are permitted exclusively in the Open state.
pub fn law_asgi_session_frame_only_when_open(
  phase : Int32,
) -> Bool where {
  proof_require: valid_session_phase(phase),
  proof_ensure: r => (r && phase == 1) || (!r && phase != 1),
} {
  phase == 1
}
