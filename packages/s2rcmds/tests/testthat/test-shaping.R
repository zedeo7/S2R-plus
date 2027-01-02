run_shaping_commands <- function(lines, data = NULL) {
  session <- s2rruntime::s2r_session()
  s2r_register_commands(session)
  if (!is.null(data)) {
    session$data <- s2rdta::s2r_data(data)
  }
  s2rruntime::s2r_execute(session, lines)
}

test_that("count reports r(N) after if and in qualifiers", {
  data <- data.frame(x = c(1, 2, 3, 4, 5))
  result <- run_shaping_commands(c("count", "count if x >= 3", "count if x >= 2 in 2/4"), data)
  expect_true(result$ok)
  expect_equal(result$r$N, 3)
  no_data <- run_shaping_commands("count", NULL)
  expect_identical(no_data$diagnostics[[1L]]$reason, "no_data")
  error <- run_shaping_commands("count x", data)
  expect_identical(error$diagnostics[[1L]]$reason, "unsupported_count_syntax")
})

test_that("keep and drop select rows and keep dataset and estimation metadata aligned", {
  data <- data.frame(x = 1:6, y = c(2, 4, NA, 8, 10, 12), code = letters[1:6])
  attr(data$x, "label") <- "Input x"
  attr(data, "label") <- "Synthetic dataset"
  attr(data, "notes") <- "Metadata must survive row selection"
  kept <- run_shaping_commands(c("regress y x", "keep if x >= 2", "count"), data)
  expect_true(kept$ok)
  kept_data <- as.data.frame(kept$data)
  expect_identical(kept_data$code, c("b", "c", "d", "e", "f"))
  expect_identical(attr(kept_data$x, "label"), "Input x")
  expect_identical(attr(kept_data, "label"), "Synthetic dataset")
  expect_identical(attr(kept_data, "notes"), "Metadata must survive row selection")
  expect_identical(kept$e$sample, c(TRUE, FALSE, TRUE, TRUE, TRUE))
  expect_equal(kept$r$N, 5)

  dropped <- run_shaping_commands(c("drop if x == 2 | x == 5", "drop in 1", "count"), data)
  expect_true(dropped$ok)
  expect_equal(as.double(as.data.frame(dropped$data)$x), c(3, 4, 6))
  expect_equal(dropped$r$N, 3)
  expect_identical(run_shaping_commands("keep", data)$diagnostics[[1L]]$reason,
                   "missing_keep_variables")
  empty <- run_shaping_commands("drop if x > 0", data)
  expect_true(empty$ok)
  expect_equal(nrow(as.data.frame(empty$data)), 0L)
  expect_identical(names(as.data.frame(empty$data)), names(data))
})

test_that("keep and drop select columns without losing metadata", {
  data <- data.frame(x = 1:3, y = c(2, 3, 4), z = letters[1:3])
  attr(data, "label") <- "Synthetic dataset"
  attr(data$y, "label") <- "Input y"
  attr(data$y, "format.stata") <- "%9.2f"
  result <- run_shaping_commands(c("keep z x"), data)
  expect_true(result$ok)
  kept <- as.data.frame(result$data)
  expect_identical(names(kept), c("x", "z"))
  expect_identical(attr(kept, "label"), "Synthetic dataset")

  result <- run_shaping_commands(c("drop x z"), data)
  expect_true(result$ok)
  dropped <- as.data.frame(result$data)
  expect_identical(names(dropped), "y")
  expect_identical(attr(dropped$y, "label"), "Input y")
  expect_identical(attr(dropped$y, "format.stata"), "%9.2f")
  expect_identical(run_shaping_commands("drop x y z", data)$diagnostics[[1L]]$reason,
                   "cannot_drop_all_variables")
  expect_identical(run_shaping_commands("keep x if x > 1", data)$diagnostics[[1L]]$reason,
                   "unsupported_keep_syntax")
  expect_identical(run_shaping_commands("drop missing", data)$diagnostics[[1L]]$reason,
                   "variable_not_found")
})

test_that("sort orders stable keys with numbers, strings and missing values", {
  data <- data.frame(x = 1:6, y = c(3, 1, 2, NA, 5, 4), group = c("b", "a", "a", "a", "b", "b"))
  attr(data, "label") <- "Synthetic dataset"
  attr(data$y, "label") <- "Input y"
  result <- run_shaping_commands(c("regress y x", "sort group y"), data)
  expect_true(result$ok)
  sorted <- as.data.frame(result$data)
  expect_equal(as.double(sorted$y), c(1, 2, NA, 3, 4, 5))
  expect_identical(sorted$group, c("a", "a", "a", "b", "b", "b"))
  expect_identical(sorted$x, c(2L, 3L, 4L, 1L, 6L, 5L))
  expect_identical(attr(sorted, "label"), "Synthetic dataset")
  expect_identical(attr(sorted$y, "label"), "Input y")
  expect_identical(result$e$sample, c(TRUE, TRUE, FALSE, TRUE, TRUE, TRUE))
  expect_equal(unname(result$e$b), rev(unname(stats::coef(stats::lm(y ~ x, data = data)))),
               tolerance = 1e-12)

  missing_data <- data.frame(x = c(2, NA_real_, 1, s2rdta::s2r_tagged_missing("a")))
  ordered <- run_shaping_commands("sort x", missing_data)
  expect_true(ordered$ok)
  ordered_x <- as.data.frame(ordered$data)$x
  expect_equal(as.double(ordered_x), c(1, 2, NA, NA))
  expect_identical(s2rdta::s2r_missing_tag(ordered_x), c(NA, NA, "", "a"))
  expect_identical(run_shaping_commands("sort", data)$diagnostics[[1L]]$reason,
                   "missing_sort_variables")
  expect_identical(run_shaping_commands("sort x x", data)$diagnostics[[1L]]$reason,
                   "duplicate_sort_variable")
})
