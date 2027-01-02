test_that("all advertised writer versions round-trip the common DTA fields", {
  data <- data.frame(
    score = haven::labelled(c(1, s2r_tagged_missing("a"), NA_real_), c("One" = 1), label = "Score"),
    day = as.Date(c("1960-01-01", "2020-02-29", NA)),
    text = c("alpha", "beta", "")
  )
  attr(data$score, "format.stata") <- "%10.2f"
  attr(data, "label") <- "Synthetic"
  for (version in 8:15) {
    path <- tempfile(fileext = ".dta")
    s2r_write_dta(data, path, version = version)
    output <- as.data.frame(s2r_read_dta(path))
    unlink(path)
    expect_identical(as.double(output$score), c(1, NA_real_, NA_real_))
    expect_identical(s2r_missing_tag(output$score), c(NA_character_, "a", ""))
    expect_identical(attr(output$score, "label"), "Score")
    expect_equal(attr(output$score, "labels"), c("One" = 1))
    meta <- attr(output$score, "haven_meta", exact = TRUE)
    stored_format <- if (is.null(meta)) attr(output$score, "format.stata") else attr(meta, "format")
    expect_identical(stored_format, "%10.2f")
    expect_identical(attr(output, "label"), "Synthetic")
    expect_identical(as.double(output$day), as.double(data$day))
    expect_identical(as.character(output$text), data$text)
  }
})

test_that("strL text and Unicode round-trip and old widths fail before publication", {
  paths <- vapply(12:15, function(version) tempfile(fileext = ".dta"), character(1))
  on.exit(unlink(paths))
  ascii <- strrep("L", 2500L)
  unicode <- strrep("\u6c34", 1000L)
  expect_error(s2r_write_dta(data.frame(long_text = ascii), paths[[1L]], version = 12), "244 bytes")
  expect_false(file.exists(paths[[1L]]))
  s2r_write_dta(data.frame(long_text = ascii), paths[[2L]], version = 13)
  expect_identical(as.character(as.data.frame(s2r_read_dta(paths[[2L]]))$long_text), ascii)
  for (version in 14:15) {
    path <- paths[[version - 11L]]
    s2r_write_dta(data.frame(long_text = unicode), path, version = version)
    expect_identical(as.character(as.data.frame(s2r_read_dta(path))$long_text), unicode)
  }
})
