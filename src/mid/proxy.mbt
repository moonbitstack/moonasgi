///|
/// Reverse-proxy header restoration middleware using `@moonip` CIDR prefixes.
///
/// Only requests from a peer matching `trusted` (IPv4/IPv6 CIDR such as
/// `"127.0.0.0/8"`, `"10.0.0.0/8"`, `"::1/128"`, single IP, or `"*"`) are
/// rewritten. `X-Forwarded-For` and RFC 7239 `Forwarded` hops are stripped from
/// right to left so a client cannot spoof the leftmost entry.
#derive(Eq, Debug)
pub(all) struct ProxyHeaders {
  trusted : Array[String]
}

///|
pub extend ProxyHeaders with Eq::{equal, not_equal}

///|
pub extend ProxyHeaders with Debug::{to_repr}

///|
/// Default: trust loopback proxies on IPv4 and IPv6.
pub let proxy_headers : ProxyHeaders = { trusted: ["127.0.0.1", "::1"], }

///|
pub fn ProxyHeaders::new(
  trusted~ : Array[String] = proxy_headers.trusted,
) -> ProxyHeaders {
  { trusted, }
}

///|
fn ProxyHeaders::trusts(self : ProxyHeaders, host : String) -> Bool {
  let clean = address(host.trim(chars=" ").to_owned())
  let parsed_ip : @moonip.Addr? = try Some(@moonip.Addr::parse(clean)) catch {
    _ => None
  } noraise {
    ip => ip
  }
  for entry in self.trusted {
    if entry == "*" || entry == clean {
      return true
    }
    if parsed_ip is Some(ip) {
      if entry.contains("/") {
        let pfx : @moonip.Prefix? = try
          Some(@moonip.Prefix::parse(entry, strict=false))
        catch {
          _ => None
        } noraise {
          p => p
        }
        if pfx is Some(p) && p.contains(ip) {
          return true
        }
      } else {
        let trusted_ip : @moonip.Addr? = try
          Some(@moonip.Addr::parse(entry))
        catch {
          _ => None
        } noraise {
          t => t
        }
        if trusted_ip is Some(t) && t == ip {
          return true
        }
      }
    }
  }
  false
}

///|
fn ProxyHeaders::forwarded(
  self : ProxyHeaders,
  headers : Array[(String, String)],
) -> (String?, String?) {
  let fors = list(headers, "x-forwarded-for")
  let protos = list(headers, "x-forwarded-proto")
  if !fors.is_empty() || !protos.is_empty() {
    let picked = self.pick(fors).map(p => address(p.0))
    let proto = protos.get(protos.length() - 1)
    return (picked, proto)
  }
  // RFC 7239: each element is one hop, `for=…;proto=…`.
  let hops = list(headers, "forwarded").map(element => {
    let fields : Map[String, String] = Map([])
    for pair in element.split(";") {
      if pair.find("=") is Some(k) {
        let key = pair.exact_view(end=k).trim(chars=" ").to_lower()
        let value = pair.exact_view(start=k + 1).trim(chars=" \"").to_owned()
        fields[key.to_owned()] = value
      }
    }
    (address(fields.get("for").unwrap_or("")), fields.get("proto"))
  })
  match self.pick(hops.map(h => h.0)) {
    Some((_, i)) => (Some(hops[i].0), hops[i].1)
    None => (None, None)
  }
}

///|
/// Right-to-left walk returning the rightmost untrusted hop, or leftmost if all
/// hops are trusted.
fn ProxyHeaders::pick(
  self : ProxyHeaders,
  chain : Array[String],
) -> (String, Int32)? {
  for i = chain.length() - 1; i >= 0; i = i - 1 {
    if !self.trusts(chain[i]) {
      return Some((chain[i], i))
    }
  }
  if chain.is_empty() {
    None
  } else {
    Some((chain[0], 0))
  }
}

///|
fn list(headers : Array[(String, String)], name : String) -> Array[String] {
  let out = []
  for h in headers {
    if h.0.to_lower() == name {
      for part in h.1.split(",") {
        let part = part.trim(chars=" ").to_owned()
        if !part.is_empty() {
          out.push(part)
        }
      }
    }
  }
  out
}

///|
/// Strip IPv6 brackets and optional port from a `Forwarded` node.
fn address(node : String) -> String {
  if node.has_prefix("[") {
    match node.find("]") {
      Some(end) => node.exact_view(start=1, end~).to_owned()
      None => node
    }
  } else {
    match node.find(":") {
      Some(k) if node.rev_find(":") == Some(k) =>
        node.exact_view(end=k).to_owned()
      _ => node
    }
  }
}

///|
fn scheme_for(proto : String?, websocket : Bool) -> String? {
  match (proto.map(p => p.to_lower()), websocket) {
    (Some("https" | "wss"), true) => Some("wss")
    (Some("http" | "ws"), true) => Some("ws")
    (Some("https" | "wss"), false) => Some("https")
    (Some("http" | "ws"), false) => Some("http")
    _ => None
  }
}

///|
pub impl Layer for ProxyHeaders with fn wrap(self, app) {
  (scope, receive, send) => {
    let scope = match scope {
      Http(hs) if hs.client is Some((peer, _)) && self.trusts(peer) => {
        let (client, proto) = self.forwarded(hs.headers)
        @spec.Scope::Http({
          ..hs,
          client: if client is Some(c) {
            Some((c, 0))
          } else {
            hs.client
          },
          scheme: scheme_for(proto, false).unwrap_or(hs.scheme),
        })
      }
      WebSocket(ws) if ws.client is Some((peer, _)) && self.trusts(peer) => {
        let (client, proto) = self.forwarded(ws.headers)
        @spec.Scope::WebSocket({
          ..ws,
          client: if client is Some(c) {
            Some((c, 0))
          } else {
            ws.client
          },
          scheme: scheme_for(proto, true).unwrap_or(ws.scheme),
        })
      }
      WebTransport(wt) if wt.client is Some((peer, _)) && self.trusts(peer) => {
        let (client, proto) = self.forwarded(wt.headers)
        @spec.Scope::WebTransport({
          ..wt,
          client: if client is Some(c) {
            Some((c, 0))
          } else {
            wt.client
          },
          scheme: scheme_for(proto, false).unwrap_or(wt.scheme),
        })
      }
      other => other
    }
    app(scope, receive, send)
  }
}

///|
pub extend ProxyHeaders with Layer::{wrap}
