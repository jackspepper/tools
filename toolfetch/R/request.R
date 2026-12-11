#' Find a GitHub token in the environment, if any
#'
#' Checks `GITHUB_PAT` then `GITHUB_TOKEN`. Returns `NULL` if neither is set.
#' @keywords internal
tf_github_token <- function() {
  for (var in c("GITHUB_PAT", "GITHUB_TOKEN")) {
    tok <- Sys.getenv(var, unset = "")
    if (nzchar(tok)) {
      return(tok)
    }
  }
  NULL
}

#' Build an httr2 request for GitHub
#'
#' Adds a user agent and, when a token is available (see
#' [tf_github_token()]), bearer authentication, which lifts the
#' unauthenticated GitHub API rate limit (60 requests/hour). HTTP errors are
#' left for the caller to handle via the response status.
#'
#' @param url Character. URL to request.
#' @param json Logical. Send the GitHub JSON `Accept` header (for API calls).
#' @keywords internal
tf_request <- function(url, json = TRUE) {
  req <- httr2::request(url) |>
    httr2::req_user_agent("toolfetch (https://github.com/jackspepper/tools)") |>
    httr2::req_error(is_error = function(resp) FALSE)
  if (isTRUE(json)) {
    req <- httr2::req_headers(req, Accept = "application/vnd.github+json")
  }
  tok <- tf_github_token()
  if (!is.null(tok)) {
    req <- httr2::req_auth_bearer_token(req, tok)
  }
  req
}

#' Extra hint to append to an HTTP failure message
#'
#' @param status Integer. HTTP status code.
#' @keywords internal
tf_rate_limit_hint <- function(status) {
  if (status %in% c(403L, 429L) && is.null(tf_github_token())) {
    paste0(
      " This may be the GitHub API rate limit; set a GITHUB_PAT ",
      "environment variable to raise it."
    )
  } else {
    ""
  }
}
