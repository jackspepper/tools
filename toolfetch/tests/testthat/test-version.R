test_that("tf_same_version compares numerically when versions parse", {
  expect_true(tf_same_version("1.2.0\n", "1.2.0"))
  expect_true(tf_same_version(" 1.2 ", "1.2"))
  expect_false(tf_same_version("1.2.0", "1.10.0"))
})

test_that("tf_same_version falls back to string comparison", {
  expect_true(tf_same_version("2026-01-02", " 2026-01-02"))
  expect_false(tf_same_version("2026-01-02", "2026-01-03"))
})

test_that("tf_up_to_date: package compares remote vs installed version", {
  d <- withr::local_tempdir()
  sv <- as.character(utils::packageVersion("stats"))

  local_mocked_bindings(
    tf_remote_file = function(folder, ref, file) {
      if (file == "DESCRIPTION") {
        sprintf("Package: stats\nVersion: %s\n", sv)
      } else {
        NULL
      }
    }
  )
  expect_true(tf_up_to_date("x", "main", d))
  expect_false(tf_up_to_date("x", "main", d, check_installed = FALSE))

  local_mocked_bindings(
    tf_remote_file = function(folder, ref, file) {
      if (file == "DESCRIPTION") "Package: stats\nVersion: 99.0\n" else NULL
    }
  )
  expect_false(tf_up_to_date("x", "main", d))

  local_mocked_bindings(
    tf_remote_file = function(folder, ref, file) {
      if (file == "DESCRIPTION") "Package: notinstalledpkg\nVersion: 1.0\n" else NULL
    }
  )
  expect_false(tf_up_to_date("x", "main", d))
})

test_that("tf_up_to_date: plain tool compares remote vs local VERSION file", {
  d <- withr::local_tempdir()
  local_mocked_bindings(
    tf_remote_file = function(folder, ref, file) {
      if (file == "VERSION") "1.0.0\n" else NULL
    }
  )
  expect_false(tf_up_to_date("x", "main", d)) # no local copy yet

  writeLines("1.0.0", file.path(d, "VERSION"))
  expect_true(tf_up_to_date("x", "main", d))

  writeLines("0.9.0", file.path(d, "VERSION"))
  expect_false(tf_up_to_date("x", "main", d))
})

test_that("tf_up_to_date is FALSE when the folder has no version file", {
  d <- withr::local_tempdir()
  local_mocked_bindings(tf_remote_file = function(...) NULL)
  expect_false(tf_up_to_date("x", "main", d))
})

test_that("tf_remote_file returns NULL instead of erroring when offline", {
  local_mocked_bindings(
    req_perform = function(...) stop("Could not resolve host"),
    .package = "httr2"
  )
  expect_null(tf_remote_file("x", "main", "DESCRIPTION"))
})

test_that("tf_remote_file returns NULL on HTTP errors and the body on success", {
  local_mocked_bindings(
    req_perform = function(req, ...) httr2::response(status_code = 404),
    .package = "httr2"
  )
  expect_null(tf_remote_file("x", "main", "VERSION"))

  local_mocked_bindings(
    req_perform = function(req, ...) {
      httr2::response(status_code = 200, body = charToRaw("1.2.3\n"))
    },
    .package = "httr2"
  )
  expect_identical(tf_remote_file("x", "main", "VERSION"), "1.2.3\n")
})
