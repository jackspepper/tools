# Builds a minimal CLARIOstar-style workbook from scratch so the Excel path is
# exercised even without a real .xlsx fixture in inst/extdata.
make_workbook <- function(path, sheets = c("tidy", "matrix")) {
  skip_if_not_installed("writexl")
  meta <- c("User: USER", "Path: C:\\Data", "Test ID: 29",
            "Test Name: Crystal Violet 590nm", "Date: 14/07/2026",
            "Time: 11:51:50 AM", "ID1: Synthetic")
  pad <- function(m, ncol) {
    m <- as.data.frame(m, stringsAsFactors = FALSE)
    while (ncol(m) < ncol) m[[ncol(m) + 1]] <- NA_character_
    names(m) <- paste0("V", seq_len(ncol)); m
  }
  wells <- paste0(rep(LETTERS[1:8], each = 12), sprintf("%02d", 1:12))
  out <- list()
  if ("tidy" %in% sheets) {
    top <- cbind(meta, matrix(NA_character_, length(meta), 2))
    tbl <- rbind(c("Well", "Content", "Raw Data (590)"),
                 cbind(wells, "Sample", as.character(seq_along(wells) / 100)))
    out[["Table All Data points"]] <- pad(rbind(top, NA_character_, tbl), 3)
  }
  if ("matrix" %in% sheets) {
    top <- cbind(meta, NA_character_, matrix(NA_character_, length(meta), 12))
    block <- rbind(c(NA, "Raw Data  (590)", rep(NA, 12)),
                   c(NA, NA, 1:12))
    rows <- do.call(rbind, lapply(1:8, function(i)
      c(LETTERS[i], NA, round(runif(12), 3))))
    mat <- rbind(top, NA_character_, matrix(block, 2, 14), rows)
    out[["Microplate End point"]] <- pad(mat, 14)
  }
  writexl::write_xlsx(out, path, col_names = FALSE)
}

test_that("synthetic workbook with both sheets parses", {
  tmp <- tempfile(fileext = ".xlsx"); on.exit(unlink(tmp))
  make_workbook(tmp)
  res <- suppressMessages(read_clariostar(tmp))
  expect_equal(res$format_used, "tidy")
  expect_equal(nrow(res$data), 96)
  expect_equal(nrow(res$matrix_data), 96)
  expect_equal(res$metadata[["Test Name"]], "Crystal Violet 590nm")
})

test_that("synthetic workbook with matrix sheet only falls back to matrix", {
  tmp <- tempfile(fileext = ".xlsx"); on.exit(unlink(tmp))
  make_workbook(tmp, sheets = "matrix")
  res <- suppressMessages(read_clariostar(tmp))
  expect_equal(res$format_used, "matrix")
  expect_equal(nrow(res$data), 96)
})
