#' Fetch a single file from a tool folder via raw.githubusercontent.com
#'
#' Used for cheap version checks. Raw URLs don't count against the GitHub
#' API rate limit. Returns `NULL` if the file doesn't exist (HTTP >= 400) or
#' the request fails outright (e.g. offline), so callers can fall back to a
#' normal download.
#'
#' @param folder Character. Tool folder name.
#' @param ref Character. Branch, tag or commit SHA.
#' @param file Character. File name inside `folder`, e.g. `"DESCRIPTION"`.
#' @keywords internal
tf_remote_file <- function(folder, ref, file) {
  cfg <- tf_repo()
  url <- sprintf(
    "https://raw.githubusercontent.com/%s/%s/%s/%s/%s",
    cfg$owner,
    cfg$repo,
    ref,
    folder,
    file
  )
  tryCatch(
    {
      resp <- tf_request(url, json = FALSE) |> httr2::req_perform()
      if (httr2::resp_status(resp) >= 400) {
        NULL
      } else {
        httr2::resp_body_string(resp)
      }
    },
    error = function(e) NULL
  )
}

#' Compare two version strings
#'
#' Compared as version numbers when both parse (e.g. `"1.2.0"`), otherwise
#' as exact (whitespace-trimmed) strings, so date-style versions also work.
#'
#' @param a,b Character. Version strings.
#' @keywords internal
tf_same_version <- function(a, b) {
  a <- trimws(a)
  b <- trimws(b)
  va <- tryCatch(package_version(a), error = function(e) NULL)
  vb <- tryCatch(package_version(b), error = function(e) NULL)
  if (!is.null(va) && !is.null(vb)) {
    va == vb
  } else {
    identical(a, b)
  }
}

#' Is the remote tool folder already up to date locally?
#'
#' For R packages (remote `DESCRIPTION`), compares the remote `Version`
#' against the installed version. For other tools (remote `VERSION` file),
#' compares against the `VERSION` file in a previously downloaded
#' `dest_dir`. Folders with neither file are never considered up to date.
#'
#' @param folder Character. Tool folder name.
#' @param ref Character. Branch, tag or commit SHA to check against.
#' @param dest_dir Character. Where a previous download would live.
#' @param check_installed Logical. If `FALSE`, packages are never treated as
#'   up to date (used when the caller won't install, so only the files
#'   matter).
#' @keywords internal
tf_up_to_date <- function(folder, ref, dest_dir, check_installed = TRUE) {
  # Package: compare remote DESCRIPTION against the installed version
  desc <- tf_remote_file(folder, ref, "DESCRIPTION")
  if (!is.null(desc)) {
    if (!check_installed) {
      return(FALSE)
    }
    d <- read.dcf(textConnection(desc))
    inst <- tryCatch(
      utils::packageVersion(d[1, "Package"]),
      error = function(e) NULL
    )
    return(
      !is.null(inst) &&
        tf_same_version(as.character(inst), d[1, "Version"])
    )
  }

  # Non-package: compare remote VERSION against the previously downloaded copy
  remote_v <- tf_remote_file(folder, ref, "VERSION")
  local_f <- file.path(dest_dir, "VERSION")
  if (is.null(remote_v) || !file.exists(local_f)) {
    return(FALSE)
  }
  tf_same_version(remote_v, readLines(local_f, n = 1, warn = FALSE))
}
