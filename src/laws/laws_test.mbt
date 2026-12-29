///|
test "moonasgi formal laws" {
  assert_eq(@laws.clamp_status(0), 100)
  assert_eq(@laws.clamp_status(999), 599)
  assert_eq(@laws.clamp_status(200), 200)
  assert_true(@laws.is_redirect(302))
  assert_false(@laws.is_redirect(200))
  assert_eq(@laws.remaining_body_budget(1024, 256), 768)
  assert_eq(@laws.remaining_body_budget(1024, 2048), 0)
  assert_true(@laws.status_in_valid_range(500))
  assert_eq(@laws.law_asgi_http_phase_monotone(1, 3), 3)
  assert_eq(@laws.law_asgi_http_phase_monotone(3, 1), 3)
  assert_true(@laws.law_mount_prefix_roundtrip(4, 10, 6))
  assert_true(
    @laws.law_zerocopy_span_no_overflow(10_000_000_000L, 5_000_000_000L, 1_024L),
  )
  assert_true(@laws.law_wt_stream_id_direction(0))
  assert_true(@laws.law_wt_stream_id_direction(3))
}
