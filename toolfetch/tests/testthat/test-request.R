test_that("tf_github_token prefers GITHUB_PAT, then GITHUB_TOKEN", {
  withr::local_envvar(GITHUB_PAT = "pat", GITHUB_TOKEN = "tok")
  expect_identical(tf_github_token(), "pat")

  withr::local_envvar(GITHUB_PAT = NA, GITHUB_TOKEN = "tok")
  expect_identical(tf_github_token(), "tok")

  withr::local_envvar(GITHUB_PAT = NA, GITHUB_TOKEN = NA)
  expect_null(tf_github_token())
})

test_that("tf_request adds a bearer token only when one is set", {
  withr::local_envvar(GITHUB_PAT = "secret", GITHUB_TOKEN = NA)
  expect_true("Authorization" %in% names(tf_request("https://example.com")$headers))

  withr::local_envvar(GITHUB_PAT = NA, GITHUB_TOKEN = NA)
  expect_false("Authorization" %in% names(tf_request("https://example.com")$headers))
})

test_that("tf_rate_limit_hint only appears for rate-limit statuses without a token", {
  withr::local_envvar(GITHUB_PAT = NA, GITHUB_TOKEN = NA)
  expect_match(tf_rate_limit_hint(403L), "GITHUB_PAT")
  expect_match(tf_rate_limit_hint(429L), "GITHUB_PAT")
  expect_identical(tf_rate_limit_hint(404L), "")

  withr::local_envvar(GITHUB_PAT = "x")
  expect_identical(tf_rate_limit_hint(403L), "")
})
