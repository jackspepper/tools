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
#' The repo is a monorepo, so a tool's releases are tagged with a name prefix:
#' `<prefix>-v1.2.0`, `<prefix>-1.2.0`, `<prefix>/v1.2.0` or
#' `<prefix>_v1.2.0` (the `v` is optional, prefix matching ignores case).
#' The prefix is the folder name, or for R packages the package name; see
#' [tf_tag_prefixes()].
#'
#' @param tags Character vector of all tag names in the repo.
#' @param folder Character. One or more tag prefixes (typically from
#'   [tf_tag_prefixes()]).
#' @return A data frame with columns `tag` and `version`, newest version
#'   first (versions that parse as version numbers sort numerically).
#' @keywords internal
tf_folder_versions <- function(tags, folder) {
  pattern <- paste0(
    "^(",
    paste(tf_regex_escape(folder), collapse = "|"),
    ")[-/_][vV]?(.+)$"
  )
  hit <- grepl(pattern, tags, ignore.case = TRUE)
  tag <- tags[hit]
  version <- sub(pattern, "\\2", tag, ignore.case = TRUE)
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
#' per-tool tag forms for each prefix (`<prefix>-v<ver>`, `<prefix>-<ver>`,
#' `<prefix>/v<ver>`, `<prefix>/<ver>`, `<prefix>_v<ver>`, `<prefix>_<ver>`),
#' then repo-wide `v<ver>` / `<ver>`. Tag matching ignores case. If no tag
#' matches and the string looks like a commit SHA (7-40 hex characters) it is
#' used as a commit ref.
#'
#' @param tags Character vector of all tag names in the repo.
#' @param folder Character. One or more tag prefixes (typically from
#'   [tf_tag_prefixes()]).
#' @param version Character. Requested version, tag name or commit SHA.
#' @return A list with `ref` (what to fetch) and `version` (display label),
#'   or `NULL` if nothing matches.
#' @keywords internal
tf_match_version_tag <- function(tags, folder, version) {
  v <- sub("^[vV]", "", version)
  candidates <- unique(c(
    version,
    paste0(rep(folder, each = 6), c("-v", "-", "/v", "/", "_v", "_"), v),
    paste0("v", v),
    v
  ))
  idx <- match(tolower(candidates), tolower(tags))
  idx <- idx[!is.na(idx)]
  if (length(idx) > 0) {
    return(list(ref = tags[idx[1]], version = v))
  }
  if (grepl("^[0-9a-fA-F]{7,40}$", version)) {
    return(list(ref = version, version = version))
  }
  NULL
}

#' Tag prefixes a tool's releases may be tagged with
#'
#' Tools are tagged with their folder name, except R packages, which are
#' tagged with the package name (the `Package` field of `DESCRIPTION`), which
#' can differ from the folder name (e.g. folder `qPCR_pipeline`, tags
#' `qpcrpipeline-v0.3.2`). The package name is read from the folder's
#' `DESCRIPTION` on the default branch; if that can't be fetched, only the
#' folder name is used (an exact tag name can always be passed as `version`).
#'
#' @param folder Character. Tool folder name.
#' @return Character vector: the folder name, plus the package name if it
#'   differs.
#' @keywords internal
tf_tag_prefixes <- function(folder) {
  desc <- tf_remote_file(folder, tf_repo()$branch, "DESCRIPTION")
  pkg <- NULL
  if (!is.null(desc)) {
    pkg <- tryCatch(
      read.dcf(textConnection(desc), fields = "Package")[1, "Package"],
      error = function(e) NULL
    )
  }
  if (is.null(pkg) || is.na(pkg) || !nzchar(pkg)) {
    return(folder)
  }
  unique(c(folder, trimws(pkg)))
}

#' Resolve a version for a folder, erroring with the available versions
#' @inheritParams tf_match_version_tag
#' @keywords internal
tf_resolve_version <- function(folder, version) {
  if (!is.character(version) || length(version) != 1 || !nzchar(version)) {
    stop("`version` must be a single non-empty string or NULL.", call. = FALSE)
  }
  tags <- tf_fetch_tags_remote()
  prefixes <- tf_tag_prefixes(folder)
  hit <- tf_match_version_tag(tags, prefixes, version)
  if (!is.null(hit)) {
    return(hit)
  }
  avail <- tf_folder_versions(tags, prefixes)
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
        prefixes[length(prefixes)],
        "-v1.0.0')."
      )
    },
    call. = FALSE
  )
}

#' List the released versions of a tool in jackspepper/tools
#'
#' Looks up the repo's git tags and returns those belonging to a tool
#' folder. Tools are expected to be tagged with a name prefix, e.g.
#' `toolfetch-v0.4.0` (also `toolfetch-0.4.0`, `toolfetch/v0.4.0` or
#' `toolfetch_v0.4.0`). The prefix is the folder name, or, for R packages,
#' the package name from the folder's `DESCRIPTION` (so folder `qPCR_pipeline`
#' is matched by tags like `qpcrpipeline-v0.3.2`). Pass one of the listed versions to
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
  out <- tf_folder_versions(tags, tf_tag_prefixes(folder))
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
