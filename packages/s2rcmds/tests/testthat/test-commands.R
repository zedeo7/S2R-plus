run_commands <- function(lines, data = NULL) {
  session <- s2rruntime::s2r_session()
  s2r_register_commands(session)
  if (!is.null(data)) {
    session$data <- s2rdta::s2r_data(data)
  }
  s2rruntime::s2r_execute(session, lines)
}

test_that("column assignments update only the selected observations", {
  data <- data.frame(x = 1:5)
  attr(data$x, "label") <- "Input column"
  attr(data, "notes") <- "Synthetic data"
  result <- run_commands(c(
    "generate double generated = x^2 if x >= 3",
    "generate str label = \"ok\" in 2/3",
    "replace x = 12 if x == 3",
    "summarize x generated in 2/4"
  ), data)

  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(as.numeric(output$generated), c(NA_real_, NA_real_, 9, 16, 25))
  expect_identical(as.character(output$label), c("", "ok", "ok", "", ""))
  expect_equal(output$x, structure(c(1L, 2L, 12L, 4L, 5L), label = "Input column"))
  expect_identical(attr(output, "notes"), "Synthetic data")
  expect_equal(result$r$summary$N, c(3, 2))
  expect_equal(result$r$mean, 12.5)
  expect_equal(result$r$Var, 24.5)
})

test_that("storage precision follows the generate setting", {
  result <- run_commands(c(
    "generate x = 1.1",
    "set type double",
    "generate precise = 1.1",
    "replace x = 1.2"
  ), data.frame(row = 1L))
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_identical(as.double(data$precise), 1.1)
  expect_identical(as.double(data$x), 1.2000000476837158)
})

test_that("regression uses complete cases and predicts out of sample", {
  result <- run_commands(c(
    "regress y x",
    "predict double linear",
    "predict double residual if e(sample), residuals"
  ), data.frame(x = 1:6, y = c(2, 4, NA, 8, 11, NA)))

  expect_true(result$ok)
  expect_s3_class(result$e, "s2r_est")
  expect_equal(result$e$b, c(x = 2.2, `_cons` = -0.35), tolerance = 1e-12)
  expect_equal(unname(result$e$V), matrix(c(.0175, -.0525, -.0525, .20125), 2L),
               tolerance = 1e-12)
  expect_identical(result$e$sample, c(TRUE, TRUE, FALSE, TRUE, TRUE, FALSE))
  output <- as.data.frame(result$data)
  expect_equal(as.double(output$linear), c(1.85, 4.05, 6.25, 8.45, 10.65, 12.85))
  expect_equal(as.double(output$residual), c(.15, -.05, NA, -.45, .35, NA))
})

test_that("grouped generate creates one column and uses each group's row numbers", {
  result <- run_commands(c(
    "bysort g: generate double generated = _n + _N",
    "by g: summarize generated"
  ), data.frame(g = c(2L, 1L, 1L)))

  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(output$g, c(1L, 1L, 2L))
  expect_equal(as.double(output$generated), c(3, 4, 2))
  expect_equal(result$r$mean, 2)
})

test_that("noconstant estimates use the uncentered total sum of squares", {
  result <- run_commands(c("regress y x, noconstant", "predict double fitted, xb"),
                         data.frame(x = 1:3, y = c(1, 2, 4)))

  expect_true(result$ok)
  expect_equal(result$e$b, c(x = 17 / 14))
  expect_equal(result$e$r2, (17^2 / 14) / 21)
  expect_equal(as.double(as.data.frame(result$data)$fitted), (1:3) * 17 / 14)
})

test_that("command failures preserve data and return structured diagnostics", {
  data <- data.frame(x = 1:4, y = c(2, 3, 5, 8), same = 1:4)
  result <- run_commands(c(
    "capture generate x = 2",
    "capture replace y = \"string\"",
    "capture regress y x same",
    "predict value"
  ), data)

  expect_false(result$ok)
  expect_identical(as.data.frame(result$data), data)
  reasons <- vapply(result$diagnostics, `[[`, character(1), "reason")
  expect_identical(reasons, c("variable_already_defined", "type_mismatch",
                             "rank_deficient_model", "estimates_not_found"))
  expect_true(result$diagnostics[[3L]]$captured)
  expect_identical(result$diagnostics[[4L]]$span$line, 4L)
})
