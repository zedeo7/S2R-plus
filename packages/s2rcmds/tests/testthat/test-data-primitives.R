primitive_session <- function(data, ...) {
  session <- s2rruntime::s2r_session(...)
  s2r_register_commands(session)
  if (!is.null(data)) session$data <- s2rdta::s2r_data(data)
  session
}

test_that("describe and list expose metadata and the selected rows without changing data", {
  data <- data.frame(score = c(3, 7, NA, 12), id = 1:4)
  attr(data, "label") <- "Practice dataset"
  attr(data$score, "label") <- "Assessment score"
  attr(data$score, "format.stata") <- "%9.2f"
  attr(data$score, "labels") <- c(Pass = 7)
  session <- primitive_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "describe score, varlist",
    "list id score if score < . in 2/4",
    "list score in 2/2, noobs",
    "describe, short"
  ))
  testthat::expect_true(result$ok)
  detail <- result$log[[1L]]$output
  testthat::expect_equal(detail$N, 4)
  testthat::expect_equal(detail$k, 2)
  testthat::expect_identical(detail$datalabel, "Practice dataset")
  testthat::expect_identical(detail$varlist, "score id")
  testthat::expect_identical(detail$variables$variable, "score")
  testthat::expect_identical(detail$variables$label, "Assessment score")
  testthat::expect_identical(detail$variables$format, "%9.2f")
  testthat::expect_equal(detail$variables$value_labels[[1L]], c(Pass = 7))
  testthat::expect_identical(row.names(result$log[[2L]]$output), c("2", "4"))
  testthat::expect_identical(result$log[[2L]]$output$id, c(2L, 4L))
  testthat::expect_identical(row.names(result$log[[3L]]$output), "1")
  testthat::expect_null(result$log[[4L]]$output$variables)
  testthat::expect_identical(as.data.frame(result$data), data)
})

test_that("literal rename is simultaneous and preserves the original model declaration", {
  data <- data.frame(x = 1:5, y = c(3, 6, 8, 12, 14), z = c(1, 0, 0, 1, 0))
  attr(data$x, "label") <- "original x"
  session <- primitive_session(data)
  fit <- s2rruntime::s2r_execute(session, c("regress y x", "predict double original"))
  testthat::expect_true(fit$ok)
  result <- s2rruntime::s2r_execute(session, c(
    "rename (x z) (z x)",
    "capture rename y x",
    "predict double after_rename"
  ))
  testthat::expect_true(result$ok)
  testthat::expect_identical(result$diagnostics[[1L]]$reason, "variable_already_defined")
  out <- as.data.frame(result$data)
  testthat::expect_identical(names(out), c("z", "y", "x", "original", "after_rename"))
  testthat::expect_identical(attr(out$z, "label"), "original x")
  testthat::expect_equal(as.double(out$after_rename), as.double(out$original))
  testthat::expect_identical(result$e$b, fit$e$b)
  testthat::expect_identical(result$e$V, fit$e$V)
  testthat::expect_identical(result$e$sample, fit$e$sample)
})

test_that("recode applies the first matching rule to the original values and keeps tags", {
  data <- data.frame(x = c(1, 2, 5, 7, NA_real_, s2rdta::s2r_tagged_missing("b")))
  attr(data$x, "label") <- "Reading"
  session <- primitive_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "recode x (1=2) (2=1) (5/7=9) (7=8) (.=0) (missing=.a), generate(mapped)",
    "recode x (min/2=0) (else=3) in 2/4, generate(restricted)",
    "recode x (.b=2) in 6/6, generate(retained) copyrest",
    "capture recode x (7/2=9)"
  ))
  testthat::expect_true(result$ok)
  out <- as.data.frame(result$data)
  testthat::expect_equal(as.double(out$mapped), c(2, 1, 9, 9, 0, NA_real_))
  testthat::expect_identical(s2rdta::s2r_missing_tag(out$mapped), c(rep(NA_character_, 5L), "a"))
  testthat::expect_identical(attr(out$mapped, "label"), "RECODE of x (Reading)")
  testthat::expect_equal(as.double(out$restricted), c(NA_real_, 0, 3, 3, NA_real_, NA_real_))
  testthat::expect_equal(as.double(out$retained), c(1, 2, 5, 7, NA_real_, 2))
  testthat::expect_identical(out$x, data$x)
  testthat::expect_identical(result$diagnostics[[1L]]$reason, "invalid_recode_range")
})

test_that("recode validates all columns before publishing changes", {
  data <- data.frame(x = c(1, 2), group = c("A", "B"))
  session <- primitive_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "capture recode x group (1=9)",
    "recode x (1=.a)"
  ))
  testthat::expect_true(result$ok)
  testthat::expect_identical(result$diagnostics[[1L]]$reason, "type_mismatch")
  testthat::expect_identical(s2rdta::s2r_missing_tag(as.data.frame(result$data)$x), c("a", NA))
  testthat::expect_identical(as.data.frame(result$data)$group, data$group)
})

test_that("egen calculates grouped aggregates, ordered IDs and row statistics", {
  data <- data.frame(g = c("B", "A", "B", "A", ""), x = c(1, 2, 3, NA, NA),
                     y = c(2, NA, 4, NA, 4))
  session <- primitive_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "egen double group_mean = mean(x + 1), by(g)",
    "egen row_mean = rowmean(x y)",
    "egen row_total = rowtotal(x y)",
    "egen row_total_missing = rowtotal(x y), missing",
    "egen identifier = group(g), missing",
    "egen restricted_total = total(x) in 2/4",
    "bysort g: egen group_count = count(x)",
    "capture egen invalid = rowmean(x y), by(g)"
  ))
  testthat::expect_true(result$ok)
  out <- as.data.frame(result$data)
  testthat::expect_identical(out$g, c("", "A", "A", "B", "B"))
  testthat::expect_equal(as.double(out$group_mean), c(NA_real_, 3, 3, 3, 3))
  testthat::expect_equal(as.double(out$row_mean), c(4, 2, NA_real_, 1.5, 3.5))
  testthat::expect_equal(as.double(out$row_total), c(4, 2, 0, 3, 7))
  testthat::expect_equal(as.double(out$row_total_missing), c(4, 2, NA_real_, 3, 7))
  testthat::expect_equal(as.double(out$identifier), c(1, 2, 2, 3, 3))
  testthat::expect_equal(as.double(out$restricted_total), c(NA_real_, 5, 5, NA_real_, 5))
  testthat::expect_equal(as.double(out$group_count), c(0, 1, 1, 2, 2))
  testthat::expect_identical(result$diagnostics[[1L]]$reason, "unsupported_egen_grouping")
  testthat::expect_false("invalid" %in% names(out))
})

test_that("save uses the authorized local directory and explicit overwrite", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  data <- data.frame(x = c(1, 4, s2rdta::s2r_tagged_missing("z")))
  attr(data$x, "label") <- "Saved measurement"
  denied <- primitive_session(data)
  output_path <- file.path(directory, "analysis.dta")
  testthat::expect_false(s2rruntime::s2r_execute(denied, "save analysis")$ok)
  testthat::expect_false(file.exists(output_path))

  session <- primitive_session(data, output_dir = directory)
  result <- s2rruntime::s2r_execute(session, c(
    "generate extra = x * 2",
    "save analysis",
    "replace x = 20 in 1/1",
    "capture save analysis",
    "capture save ../analysis"
  ))
  testthat::expect_true(result$ok)
  testthat::expect_length(result$diagnostics, 2L)
  testthat::expect_identical(result$diagnostics[[1L]]$reason, "file_already_exists")
  testthat::expect_true(session$data_changed)
  first <- as.data.frame(s2rdta::s2r_read_dta(output_path))
  testthat::expect_equal(as.double(first$x), c(1, 4, NA_real_))
  testthat::expect_identical(s2rdta::s2r_missing_tag(first$x), c(NA, NA, "z"))
  testthat::expect_identical(attr(first$x, "label"), "Saved measurement")

  saved <- s2rruntime::s2r_execute(session, c(
    "save analysis, replace",
    sprintf('describe x using "%s", varlist', gsub("\\\\", "/", output_path))
  ))
  testthat::expect_true(saved$ok)
  testthat::expect_false(session$data_changed)
  testthat::expect_identical(saved$r$varlist, "x extra")
  testthat::expect_equal(as.double(as.data.frame(s2rdta::s2r_read_dta(output_path))$x), c(20, 4, NA))
})
