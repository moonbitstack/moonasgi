///|
test "config three-layer resolution and schema introspection" {
  let l = @moonasgi.Limits::resolve(
    base={ ..@moonasgi.Limits::strict(), max_redirects: 7, },
    timeout_ms=1500,
  )
  assert_eq(l.max_redirects, 7)
  assert_eq(l.timeout_ms, 1500)
  assert_eq(l.max_header_count, 50)

  let a = @moonasgi.AsgiConfig::resolve(enable_webtransport=false)
  assert_false(a.enable_webtransport)
  assert_true(a.enable_informational)

  let m = @moonasgi.MidConfig::resolve(
    base={ ..@moonasgi.MidConfig::default(), compress_minimum: 1024, },
    timeout_ms=3000,
  )
  assert_eq(m.compress_minimum, 1024)
  assert_eq(m.timeout_ms, 3000)

  let c = @moonasgi.ClientConfig::resolve(
    follow_redirects=true,
    max_redirects=3,
  )
  assert_true(c.follow_redirects)
  assert_eq(c.max_redirects, 3)

  let schema = @moonasgi.config_schema()
  assert_true(schema.contains("limits.max_body_bytes"))
  assert_true(schema.contains("client.max_redirects"))
}
