test_that("tf_rel_path strips the folder prefix literally", {
  expect_identical(tf_rel_path("tool/sub/a.R", "tool"), "sub/a.R")
  expect_identical(tf_rel_path("a.b+c/x.R", "a.b+c"), "x.R")
  # a '.' in the folder name must not match any character
  expect_identical(tf_rel_path("axb/x.R", "a.b"), "axb/x.R")
})

test_that("fs_is_absolute recognises POSIX, home and Windows paths", {
  expect_true(fs_is_absolute("/tmp/x"))
  expect_true(fs_is_absolute("~/x"))
  expect_true(fs_is_absolute("C:/x"))
  expect_true(fs_is_absolute("C:\\x"))
  expect_true(fs_is_absolute("\\\\server\\share"))
  expect_false(fs_is_absolute("rel/path"))
})

test_that("tools_fetch skips the download when up to date", {
  d <- withr::local_tempdir()
  local_mocked_bindings(
    tf_get_folders = function(...) "x",
    tf_up_to_date = function(...) TRUE,
    tf_download_folder = function(...) stop("should not download")
  )
  res <- tools_fetch("x", base_dir = d, install = "auto", quiet = TRUE)
  expect_true(res$skipped)
  expect_false(res$installed)
  expect_identical(res$branch, "main")
})

test_that("force = TRUE bypasses the up-to-date check", {
  d <- withr::local_tempdir()
  local_mocked_bindings(
    tf_get_folders = function(...) "x",
    tf_up_to_date = function(...) stop("should not check"),
    tf_download_folder = function(folder_name, dest_dir, ...) {
      list(dest_dir = dest_dir, is_package = FALSE)
    }
  )
  res <- tools_fetch("x", base_dir = d, force = TRUE, quiet = TRUE)
  expect_false(res$skipped)
})

test_that("install = 'never' skips the installed-package part of the check", {
  d <- withr::local_tempdir()
  seen <- NULL
  local_mocked_bindings(
    tf_get_folders = function(...) "x",
    tf_up_to_date = function(folder, ref, dest_dir, check_installed) {
      seen <<- check_installed
      FALSE
    },
    tf_download_folder = function(folder_name, dest_dir, ...) {
      list(dest_dir = dest_dir, is_package = FALSE)
    }
  )
  tools_fetch("x", base_dir = d, install = "never", quiet = TRUE)
  expect_false(seen)
})

test_that("normal return value has a consistent shape including skipped", {
  d <- withr::local_tempdir()
  local_mocked_bindings(
    tf_get_folders = function(...) "x",
    tf_up_to_date = function(...) FALSE,
    tf_download_folder = function(folder_name, dest_dir, ...) {
      list(dest_dir = dest_dir, is_package = FALSE)
    }
  )
  res <- tools_fetch("x", base_dir = d, quiet = TRUE)
  expect_named(
    res,
    c("dest_dir", "branch", "ref", "version", "is_package", "installed", "cleaned_up", "skipped"),
    ignore.order = TRUE
  )
  expect_false(res$skipped)
  expect_identical(res$ref, "main")
  expect_identical(res$version, NA_character_)
})

test_that("version and branch cannot be combined; version needs a folder", {
  expect_error(
    tools_fetch("x", branch = "dev", version = "1.0"),
    "either `branch` or `version`"
  )
  expect_error(tools_fetch(version = "1.0"), "`folder` must be specified")
})

test_that("version resolves to a tag and is fetched at that ref", {
  d <- withr::local_tempdir()
  dl_ref <- NULL
  chk_ref <- NULL
  local_mocked_bindings(
    tf_resolve_version = function(folder, version) {
      list(ref = "x-v1.2.0", version = "1.2.0")
    },
    tf_fetch_folders_remote = function(branch) {
      expect_identical(branch, "x-v1.2.0")
      "x"
    },
    tf_up_to_date = function(folder, ref, ...) {
      chk_ref <<- ref
      FALSE
    },
    tf_download_folder = function(folder_name, dest_dir, ..., ref = NULL) {
      dl_ref <<- ref
      list(dest_dir = dest_dir, is_package = FALSE)
    }
  )
  res <- tools_fetch("x", version = "v1.2.0", base_dir = d, quiet = TRUE)
  expect_identical(dl_ref, "x-v1.2.0")
  expect_identical(chk_ref, "x-v1.2.0")
  expect_identical(res$ref, "x-v1.2.0")
  expect_identical(res$version, "1.2.0")
  expect_identical(res$branch, NA_character_)
})

test_that("an unknown folder at a pinned version gives a tag hint", {
  local_mocked_bindings(
    tf_resolve_version = function(folder, version) list(ref = "r", version = "1"),
    tf_fetch_folders_remote = function(branch) "other"
  )
  expect_error(
    tools_fetch("x", version = "1", quiet = TRUE),
    "tools_versions"
  )
})
