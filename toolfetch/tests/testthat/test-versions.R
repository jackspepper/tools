tags <- c(
  "toolfetch-v0.4.0",
  "toolfetch-v0.10.0",
  "toolfetch-v0.9.1",
  "toolfetch_nightly",
  "toolfetch.x-v1",
  "other-v1.0",
  "v2.0"
)

test_that("tf_regex_escape escapes metacharacters", {
  expect_identical(tf_regex_escape("a.b+c"), "a\\.b\\+c")
  expect_true(grepl(tf_regex_escape("a.b"), "a.b"))
  expect_false(grepl(tf_regex_escape("a.b"), "axb"))
})

test_that("tf_folder_versions finds a tool's tags, newest first", {
  out <- tf_folder_versions(tags, "toolfetch")
  expect_identical(out$version, c("0.10.0", "0.9.1", "0.4.0", "nightly"))
  expect_identical(out$tag[1], "toolfetch-v0.10.0")
})

test_that("tf_folder_versions treats folder names literally", {
  out <- tf_folder_versions(tags, "toolfetch.x")
  expect_identical(out$tag, "toolfetch.x-v1")
  expect_equal(nrow(tf_folder_versions(tags, "nothing")), 0)
})

test_that("tf_match_version_tag resolves common forms", {
  expect_identical(tf_match_version_tag(tags, "toolfetch", "0.4.0")$ref, "toolfetch-v0.4.0")
  expect_identical(tf_match_version_tag(tags, "toolfetch", "v0.4.0")$ref, "toolfetch-v0.4.0")
  expect_identical(tf_match_version_tag(tags, "toolfetch", "v0.10.0")$version, "0.10.0")
  expect_identical(tf_match_version_tag(tags, "toolfetch", "toolfetch-v0.9.1")$ref, "toolfetch-v0.9.1")
  expect_identical(tf_match_version_tag(tags, "other", "1.0")$ref, "other-v1.0")
})

test_that("tf_match_version_tag falls back to repo-wide tags, then SHAs", {
  expect_identical(tf_match_version_tag(tags, "unlisted", "2.0")$ref, "v2.0")
  sha <- tf_match_version_tag(tags, "toolfetch", "abc1234")
  expect_identical(sha$ref, "abc1234")
  expect_null(tf_match_version_tag(tags, "toolfetch", "9.9"))
})

test_that("tf_folder_versions and tf_match_version_tag accept several prefixes", {
  pk_tags <- c("qpcrpipeline-v0.3.2", "protocol3Parser-v0.1.2", "protocol3Parser-v0.1.1")

  out <- tf_folder_versions(pk_tags, c("qPCR_pipeline", "qpcrpipeline"))
  expect_identical(out$tag, "qpcrpipeline-v0.3.2")

  out <- tf_folder_versions(pk_tags, c("protocol3_parse_reports", "protocol3Parser"))
  expect_identical(out$version, c("0.1.2", "0.1.1"))

  hit <- tf_match_version_tag(pk_tags, c("qPCR_pipeline", "qpcrpipeline"), "0.3.2")
  expect_identical(hit$ref, "qpcrpipeline-v0.3.2")
})

test_that("tag prefix matching ignores case but returns the real tag", {
  pk_tags <- c("protocol3Parser-v0.1.2")
  hit <- tf_match_version_tag(pk_tags, c("protocol3_parse_reports", "protocol3parser"), "0.1.2")
  expect_identical(hit$ref, "protocol3Parser-v0.1.2")
  expect_identical(
    tf_folder_versions(pk_tags, "PROTOCOL3PARSER")$tag,
    "protocol3Parser-v0.1.2"
  )
})

test_that("tf_tag_prefixes adds the package name when it differs from the folder", {
  local_mocked_bindings(
    tf_remote_file = function(folder, ref, file) {
      expect_identical(ref, "main")
      "Package: qpcrpipeline\nVersion: 0.3.2\n"
    }
  )
  expect_identical(tf_tag_prefixes("qPCR_pipeline"), c("qPCR_pipeline", "qpcrpipeline"))
  expect_identical(tf_tag_prefixes("qpcrpipeline"), "qpcrpipeline")
})

test_that("tf_tag_prefixes falls back to the folder name", {
  local_mocked_bindings(tf_remote_file = function(...) NULL)
  expect_identical(tf_tag_prefixes("toolfetch"), "toolfetch")

  local_mocked_bindings(tf_remote_file = function(...) "garbage without fields")
  expect_identical(tf_tag_prefixes("toolfetch"), "toolfetch")
})

test_that("tf_resolve_version uses the package name from DESCRIPTION", {
  pk_tags <- c("qpcrpipeline-v0.3.2", "toolfetch-v0.4.0")
  local_mocked_bindings(
    tf_fetch_tags_remote = function() pk_tags,
    tf_tag_prefixes = function(folder) c(folder, "qpcrpipeline")
  )
  res <- tf_resolve_version("qPCR_pipeline", "v0.3.2")
  expect_identical(res$ref, "qpcrpipeline-v0.3.2")
  expect_identical(res$version, "0.3.2")
})

test_that("tf_resolve_version errors helpfully", {
  local_mocked_bindings(
    tf_fetch_tags_remote = function() tags,
    tf_tag_prefixes = function(folder) folder
  )
  expect_identical(tf_resolve_version("toolfetch", "0.4.0")$ref, "toolfetch-v0.4.0")
  expect_error(tf_resolve_version("toolfetch", "9.9"), "Available versions: 0.10.0, 0.9.1")
  expect_error(tf_resolve_version("nothing", "1.0"), "No version tags found")
  expect_error(tf_resolve_version("toolfetch", c("a", "b")), "single non-empty")
})

test_that("tools_versions returns a tool's versions or all tags", {
  local_mocked_bindings(
    tf_fetch_tags_remote = function() tags,
    tf_tag_prefixes = function(folder) folder
  )
  out <- tools_versions("toolfetch", quiet = TRUE)
  expect_s3_class(out, "data.frame")
  expect_identical(out$version[1], "0.10.0")
  expect_identical(tools_versions(quiet = TRUE), tags)
  expect_message(tools_versions("nothing"), "No version tags")
})
