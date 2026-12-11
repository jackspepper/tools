test_that("tf_resolve_branch defaults to main and validates input", {
  expect_identical(tf_resolve_branch(NULL), "main")
  expect_identical(tf_resolve_branch(""), "main")
  expect_identical(tf_resolve_branch("dev"), "dev")
  expect_error(tf_resolve_branch(c("a", "b")), "single string")
})

test_that("tf_cache_branch_key sanitises branch names", {
  expect_identical(tf_cache_branch_key("feature/x y"), "feature_x_y")
})

test_that("tf_cache_stale handles missing, fresh and old caches", {
  expect_true(tf_cache_stale(NULL))
  expect_false(tf_cache_stale(list(fetched_at = Sys.time())))
  expect_true(tf_cache_stale(list(fetched_at = Sys.time() - 8 * 86400)))
})
