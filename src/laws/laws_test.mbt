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
}
