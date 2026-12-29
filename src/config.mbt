///|
/// Shared protocol limits configured via `@moonknob` three-layer resolution
/// (`Preset < Config < Flat`).
#derive(Eq, Debug)
pub(all) struct Limits {
  max_body_bytes : Int64
  max_header_count : Int32
  max_redirects : Int32
  timeout_ms : Int32
}

///|
pub fn Limits::default() -> Limits {
  {
    max_body_bytes: 16L * 1024L * 1024L,
    max_header_count: 100,
    max_redirects: 20,
    timeout_ms: 5000,
  }
}

///|
pub fn Limits::strict() -> Limits {
  {
    max_body_bytes: 1L * 1024L * 1024L,
    max_header_count: 50,
    max_redirects: 5,
    timeout_ms: 2000,
  }
}

///|
pub impl @moonknob.Mergeable for Limits with fn merge_into(
  self,
  extra,
  m,
  prefix,
) {
  let k = fn(name : String) { @moonknob.Merge::scoped_name(prefix, name) }
  {
    max_body_bytes: m.pick(
      k("max_body_bytes"),
      self.max_body_bytes,
      Some(extra.max_body_bytes),
    ),
    max_header_count: m.pick(
      k("max_header_count"),
      self.max_header_count,
      Some(extra.max_header_count),
    ),
    max_redirects: m.pick(
      k("max_redirects"),
      self.max_redirects,
      Some(extra.max_redirects),
    ),
    timeout_ms: m.pick(k("timeout_ms"), self.timeout_ms, Some(extra.timeout_ms)),
  }
}

///|
/// Resolve `Limits` using `preset < base < flat` precedence.
pub fn Limits::resolve(
  preset~ : Limits = Limits::default(),
  base? : Limits,
  max_body_bytes? : Int64,
  max_header_count? : Int32,
  max_redirects? : Int32,
  timeout_ms? : Int32,
  wins~ : @moonknob.Wins = Extra,
) -> Limits {
  let m = @moonknob.Merge::new(wins)
  let merged = match base {
    Some(b) => m.combine(preset, b, prefix="limits")
    None => preset
  }
  {
    max_body_bytes: m.pick(
      "limits.max_body_bytes",
      merged.max_body_bytes,
      max_body_bytes,
    ),
    max_header_count: m.pick(
      "limits.max_header_count",
      merged.max_header_count,
      max_header_count,
    ),
    max_redirects: m.pick(
      "limits.max_redirects",
      merged.max_redirects,
      max_redirects,
    ),
    timeout_ms: m.pick("limits.timeout_ms", merged.timeout_ms, timeout_ms),
  }
}

///|
/// Top-level ASGI seam configuration record.
#derive(Eq, Debug)
pub(all) struct AsgiConfig {
  limits : Limits
  enable_informational : Bool
  enable_webtransport : Bool
}

///|
pub fn AsgiConfig::default() -> AsgiConfig {
  {
    limits: Limits::default(),
    enable_informational: true,
    enable_webtransport: true,
  }
}

///|
pub fn AsgiConfig::resolve(
  preset~ : AsgiConfig = AsgiConfig::default(),
  base? : AsgiConfig,
  limits? : Limits,
  enable_informational? : Bool,
  enable_webtransport? : Bool,
  wins~ : @moonknob.Wins = Extra,
) -> AsgiConfig {
  let m = @moonknob.Merge::new(wins)
  let cur = match base {
    Some(b) =>
      {
        limits: m.combine(preset.limits, b.limits, prefix="asgi.limits"),
        enable_informational: m.pick(
          "asgi.enable_informational",
          preset.enable_informational,
          Some(b.enable_informational),
        ),
        enable_webtransport: m.pick(
          "asgi.enable_webtransport",
          preset.enable_webtransport,
          Some(b.enable_webtransport),
        ),
      }
    None => preset
  }
  {
    limits: match limits {
      Some(l) => m.combine(cur.limits, l, prefix="asgi.limits")
      None => cur.limits
    },
    enable_informational: m.pick(
      "asgi.enable_informational",
      cur.enable_informational,
      enable_informational,
    ),
    enable_webtransport: m.pick(
      "asgi.enable_webtransport",
      cur.enable_webtransport,
      enable_webtransport,
    ),
  }
}

///|
/// Middleware stack governance configuration record.
#derive(Eq, Debug)
pub(all) struct MidConfig {
  compress_minimum : Int32
  compress_level : Int32
  session_max_age : Int32
  body_limit : Int32
  timeout_ms : Int32
}

///|
pub fn MidConfig::default() -> MidConfig {
  {
    compress_minimum: 500,
    compress_level: 6,
    session_max_age: 1_209_600,
    body_limit: 1 << 20,
    timeout_ms: 5000,
  }
}

///|
pub fn MidConfig::resolve(
  preset~ : MidConfig = MidConfig::default(),
  base? : MidConfig,
  compress_minimum? : Int32,
  compress_level? : Int32,
  session_max_age? : Int32,
  body_limit? : Int32,
  timeout_ms? : Int32,
  wins~ : @moonknob.Wins = Extra,
) -> MidConfig {
  let m = @moonknob.Merge::new(wins)
  let cur = match base {
    Some(b) =>
      {
        compress_minimum: m.pick(
          "mid.compress_minimum",
          preset.compress_minimum,
          Some(b.compress_minimum),
        ),
        compress_level: m.pick(
          "mid.compress_level",
          preset.compress_level,
          Some(b.compress_level),
        ),
        session_max_age: m.pick(
          "mid.session_max_age",
          preset.session_max_age,
          Some(b.session_max_age),
        ),
        body_limit: m.pick(
          "mid.body_limit",
          preset.body_limit,
          Some(b.body_limit),
        ),
        timeout_ms: m.pick(
          "mid.timeout_ms",
          preset.timeout_ms,
          Some(b.timeout_ms),
        ),
      }
    None => preset
  }
  {
    compress_minimum: m.pick(
      "mid.compress_minimum",
      cur.compress_minimum,
      compress_minimum,
    ),
    compress_level: m.pick(
      "mid.compress_level",
      cur.compress_level,
      compress_level,
    ),
    session_max_age: m.pick(
      "mid.session_max_age",
      cur.session_max_age,
      session_max_age,
    ),
    body_limit: m.pick("mid.body_limit", cur.body_limit, body_limit),
    timeout_ms: m.pick("mid.timeout_ms", cur.timeout_ms, timeout_ms),
  }
}

///|
/// Test client configuration record resolved via `@moonknob`.
#derive(Eq, Debug)
pub(all) struct ClientConfig {
  timeout_ms : Int32
  follow_redirects : Bool
  max_redirects : Int32
  scheme : String
}

///|
pub fn ClientConfig::default() -> ClientConfig {
  {
    timeout_ms: 5000,
    follow_redirects: false,
    max_redirects: 20,
    scheme: "http",
  }
}

///|
pub fn ClientConfig::resolve(
  preset~ : ClientConfig = ClientConfig::default(),
  base? : ClientConfig,
  timeout_ms? : Int32,
  follow_redirects? : Bool,
  max_redirects? : Int32,
  scheme? : String,
  wins~ : @moonknob.Wins = Extra,
) -> ClientConfig {
  let m = @moonknob.Merge::new(wins)
  let cur = match base {
    Some(b) =>
      {
        timeout_ms: m.pick(
          "client.timeout_ms",
          preset.timeout_ms,
          Some(b.timeout_ms),
        ),
        follow_redirects: m.pick(
          "client.follow_redirects",
          preset.follow_redirects,
          Some(b.follow_redirects),
        ),
        max_redirects: m.pick(
          "client.max_redirects",
          preset.max_redirects,
          Some(b.max_redirects),
        ),
        scheme: m.pick("client.scheme", preset.scheme, Some(b.scheme)),
      }
    None => preset
  }
  {
    timeout_ms: m.pick("client.timeout_ms", cur.timeout_ms, timeout_ms),
    follow_redirects: m.pick(
      "client.follow_redirects",
      cur.follow_redirects,
      follow_redirects,
    ),
    max_redirects: m.pick(
      "client.max_redirects",
      cur.max_redirects,
      max_redirects,
    ),
    scheme: m.pick("client.scheme", cur.scheme, scheme),
  }
}

///|
/// Return the introspection schema for `moonasgi` configuration knobs.
pub fn config_schema() -> @moonknob.KnobSchema {
  @moonknob.KnobSchema::new([
    @moonknob.KnobMeta::new(
      "limits.max_body_bytes",
      type_name="Int64",
      default_repr="16777216",
      doc="Maximum request body size in bytes.",
    ),
    @moonknob.KnobMeta::new(
      "limits.timeout_ms",
      type_name="Int32",
      default_repr="5000",
      doc="Per-request timeout budget in milliseconds.",
    ),
    @moonknob.KnobMeta::new(
      "mid.compress_minimum",
      type_name="Int32",
      default_repr="500",
      doc="Minimum payload size eligible for response compression.",
    ),
    @moonknob.KnobMeta::new(
      "client.max_redirects",
      type_name="Int32",
      default_repr="20",
      doc="Maximum redirect hops followed by testing.Client.",
    ),
  ])
}

///|
pub extend Limits with Eq::{equal, not_equal}

///|
pub extend Limits with Debug::{to_repr}

///|
pub extend AsgiConfig with Eq::{equal, not_equal}

///|
pub extend AsgiConfig with Debug::{to_repr}

///|
pub extend MidConfig with Eq::{equal, not_equal}

///|
pub extend MidConfig with Debug::{to_repr}

///|
pub extend ClientConfig with Eq::{equal, not_equal}

///|
pub extend ClientConfig with Debug::{to_repr}
