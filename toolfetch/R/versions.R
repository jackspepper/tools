#' Escape regular-expression metacharacters in a string
#' @param x Character vector.
#' @keywords internal
tf_regex_escape <- function(x) {
  gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", x)
}

#' Query the GitHub API for tags in the repo
#'
#' @return Character vector of tag names.
#' @keywords internal
tf_fetch_tags_remote <- function() {
  cfg <- tf_repo()
  url <- sprintf(
    "https://api.github.com/repos/%s/%s/tags?per_page=100",
    cfg$owner,
    cfg$repo
  )

  tags <- character(0)
  page <- 1
  repeat {
    resp <- tf_request(url) |>
      httr2::req_url_query(page = page) |>
      httr2::req_perform()

    if (httr2::resp_status(resp) >= 400) {
      stop(
        "Failed to list tags from ",
        cfg$owner,
        "/",
        cfg$repo,
        " (HTTP ",
        httr2::resp_status(resp),
        "). ",
        "Check your network connection or GitHub API rate limit.",
        tf_rate_limit_hint(httr2::resp_status(resp)),
        call. = FALSE
      )
    }

    entries <- httr2::resp_body_json(resp)
    if (length(entries) == 0) {
      break
    }
    tags <- c(tags, vapply(entries, function(x) x$name, character(1)))
    if (length(entries) < 100) {
      break
    }
    page <- page + 1
  }
  tags
}

#' Tags that belong to a tool folder, with their version part
#'
#' The repo is a monorepo, so a tool's releases are tagged with the folder
#' name as a prefix: `<folder>-v1.2.0`, `<folder>-1.2.0`, `<folder>/v1.2.0`
#' or `<folder>_v1.2.0` (the `v` is optional).
#'
#' @param tags Character vector of all tag names in the repo.
#' @param folder Character. Tool folder name.
#' @return A data frame with columns `tag` and `version`, newest version
#'   first (versions that parse as version numbers sort numerically).
#' @keywords internal
tf_folder_versions <- function(tags, folder) {
  pattern <- paste0("^", tf_regex_escape(folder), "[-/_][vV]?(.+)$")
  hit <- grepl(pattern, tags)
  tag <- tags[hit]
  version <- sub(pattern, "\\1", tag)
  out <- data.frame(tag = tag, version = version, stringsAsFactors = FALSE)
  if (nrow(out) == 0) {
    return(out)
  }
  parsed <- lapply(out$version, function(v) {
    tryCatch(package_version(v), error = function(e) NULL)
  })
  ok <- which(!vapply(parsed, is.null, logical(1)))
  bad <- which(vapply(parsed, is.null, logical(1)))
  ord_ok <- if (length(ok) > 0) {
    ok[order(do.call(c, parsed[ok]), decreasing = TRUE)]
  } else {
    integer(0)
  }
  ord_bad <- bad[order(out$version[bad], decreasing = TRUE)]
  ord <- c(ord_ok, ord_bad)
  out <- out[ord, , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' Resolve a requested version to a git ref (tag or commit SHA)
#'
#' Tries, in order: the string as an exact tag name, then the conventional
#' per-tool tag forms (`<folder>-v<ver>`, `<folder>-<ver>`, `<folder>/v<ver>`,
#' `<folder>/<ver>`, `<folder>_v<ver>`, `<folder>_<ver>`), then repo-wide
#' `v<ver>` / `<ver>`. If no tag matches and the string looks like a commit
#' SHA (7-40 hex characters) it is used as a commit ref.
#'
#' @param tags Character vector of all tag names in the repo.
#' @param folder Character. Tool folder name.
#' @param version Character. Requested version, tag name or commit SHA.
#' @return A list with `ref` (what to fetch) and `version` (display label),
#'   or `NULL` if nothing matches.
#' @keywords internal
tf_match_version_tag <- function(tags, folder, version) {
  v <- sub("^[vV]", "", version)
  candidates <- unique(c(
    version,
    paste0(folder, "-v", v),
    paste0(folder, "-", v),
    paste0(folder, "/v", v),
    paste0(folder, "/", v),
    paste0(folder, "_v", v),
    paste0(folder, "_", v),
    paste0("v", v),
    v
  ))
  found <- candidates[candidates %in% tags]
  if (length(found) > 0) {
    return(list(ref = found[1], version = v))
  }
  if (grepl("^[0-9a-fA-F]{7,40}$", version)) {
    return(list(ref = version, version = version))
  }
  NULL
}

#' Resolve a version for a folder, erroring with the available versions
#' @inheritParams tf_match_version_tag
#' @keywords internal
tf_resolve_version <- function(folder, version) {
  if (!is.character(version) || length(version) != 1 || !nzchar(version)) {
    stop("`version` must be a single non-empty string or NULL.", call. = FALSE)
  }
  tags <- tf_fetch_tags_remote()
  hit <- tf_match_version_tag(tags, folder, version)
  if (!is.null(hit)) {
    return(hit)
  }
  avail <- tf_folder_versions(tags, folder)
  stop(
    "No tag found for version '",
    version,
    "' of '",
    folder,
    "'. ",
    if (nrow(avail) > 0) {
      paste0("Available versions: ", paste(avail$version, collapse = ", "), ".")
    } else {
      paste0(
        "No version tags found for '",
        folder,
        "' (expected tags like '",
        folder,
        "-v1.0.0')."
      )
    },
    call. = FALSE
  )
}

#' List the released versions of a tool in jackspepper/tools
#'
#' Looks up the repo's git tags and returns those belonging to a tool
#' folder. Tools are expected to be tagged with the folder name as a prefix,
#' e.g. `toolfetch-v0.4.0` (also `toolfetch-0.4.0`, `toolfetch/v0.4.0` or
#' `toolfetch_v0.4.0`). Pass one of the listed versions to
#' `tools_fetch(version = ...)` to download that release instead of the
#' branch head.
#'
#' @param folder Character. Tool folder name. If `NULL` (default), every tag
#'   in the repo is returned as a character vector.
#' @param quiet Logical. Suppress printing.
#'
#' @return With `folder`, a data frame with columns `tag` and `version`,
#'   newest first, invisibly returned and also printed. With `folder = NULL`,
#'   a character vector of all tag names.
#' @export
#'
#' @examples
#' \dontrun{
#' tools_versions("toolfetch")
#' tools_versions() # every tag in the repo
#' }
tools_versions <- function(folder = NULL, quiet = FALSE) {
  tags <- tf_fetch_tags_remote()
  if (is.null(folder)) {
    if (!quiet) {
      for (i in seq_along(tags)) {
        cat(sprintf("%2d. %s\n", i, tags[i]))
      }
    }
    return(invisible(tags))
  }
  out <- tf_folder_versions(tags, folder)
  if (!quiet) {
    if (nrow(out) == 0) {
      message("No version tags found for '", folder, "'.")
    } else {
      for (i in seq_len(nrow(out))) {
        cat(sprintf("%2d. %s  (tag: %s)\n", i, out$version[i], out$tag[i]))
      }
    }
  }
  invisible(out)
}
