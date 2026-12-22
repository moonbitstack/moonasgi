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
