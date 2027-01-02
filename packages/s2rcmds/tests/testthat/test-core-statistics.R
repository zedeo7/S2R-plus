statistics_session <- function(data) {
  session <- s2rruntime::s2r_session()
  s2r_register_commands(session)
  session$data <- s2rdta::s2r_data(data)
  session
}

test_that("logit reproduces an independently solvable binary design", {
  data <- data.frame(
    y = c(0, 0, 0, 0, 2, -7, 0, 0, rep(1, 6), NA, 0),
    x = c(rep(0, 6), rep(1, 8), 2, NA)
  )
  session <- statistics_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "version 19", "logit y x in 1/14",
    "predict double probability", "predict double xb, xb",
    "predict double inside if e(sample), pr"
  ))

  expect_true(result$ok)
  expect_s3_class(result$e, "s2r_est")
  expect_equal(result$e$b, c(x = log(6), `_cons` = -log(2)), tolerance = 1e-9)
  expected_covariance <- matrix(c(17/12, -3/4, -3/4, 3/4), 2L)
  expect_equal(unname(result$e$V), expected_covariance, tolerance = 1e-9)
  expect_equal(result$e$N, 14L)
  expect_identical(result$e$sample, c(rep(TRUE, 14), FALSE, FALSE))
  expect_identical(result$e$converged, 1L)
  expect_equal(result$e$ll, 2 * log(1/3) + 4 * log(2/3) + 6 * log(3/4) + 2 * log(1/4))
  expect_equal(result$e$ll_0, 8 * log(8/14) + 6 * log(6/14))
  expect_equal(result$e$r2_p, 1 - result$e$ll / result$e$ll_0)
  expect_equal(result$e$p, stats::pchisq(2 * (result$e$ll - result$e$ll_0), 1, lower.tail = FALSE))

  output <- as.data.frame(result$data)
  expect_equal(as.double(output$probability), c(rep(1/3, 6), rep(3/4, 8), 18/19, NA_real_))
  expect_equal(as.double(output$xb), c(rep(-log(2), 6), rep(log(3), 8), log(18), NA_real_))
  expect_equal(as.double(output$inside), c(rep(1/3, 6), rep(3/4, 8), NA_real_, NA_real_))
})

test_that("unstable logit and unsupported prediction preserve prior estimates", {
  session <- statistics_session(data.frame(y = c(0, 1, 1, 1), x = rep(2, 4), perfect = c(0, 1, 1, 1)))
  result <- s2rruntime::s2r_execute(session, c(
    "logit y x, noconstant", "capture logit y perfect",
    "capture predict double errors, residuals"
  ))
  expect_true(result$ok)
  expect_equal(result$e$b, c(x = log(3) / 2), tolerance = 1e-9)
  expect_equal(unname(result$e$V), matrix(1/3, 1L), tolerance = 1e-9)
  expect_identical(vapply(result$diagnostics, `[[`, character(1), "reason"),
                   c("unstable_logit", "unsupported_prediction_statistic"))
  expect_false("errors" %in% names(as.data.frame(result$data)))
})

test_that("ttest distinguishes pooled, Satterthwaite, and Stata Welch tests", {
  data <- data.frame(x = c(2, 5, 8, 10, 11, 13, 14, NA, 90, 80),
                     g = c(1, 1, 1, 2, 2, 2, 2, 1, NA, 3))
  session <- statistics_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "version 19", "ttest x if g != 3, by(g)", "ttest x in 1/7, by(g) unequal",
    "ttest x in 1/7, by(g) welch reverse level(90)"
  ))
  expect_true(result$ok)
  pooled <- result$log[[2L]]$output
  expect_equal(pooled$mu_diff, -7)
  expect_equal(pooled$df_t, 5)
  expect_equal(pooled$se, sqrt(98/30))
  expect_equal(pooled$sd, stats::sd(data$x[1:7]))

  unequal <- result$log[[3L]]$output
  reference <- stats::t.test(data$x[1:3], data$x[4:7])
  expect_equal(unequal$df_t, unname(reference$parameter))
  expect_equal(unequal$t, unname(reference$statistic))
  expect_equal(unequal$p, reference$p.value)
  expect_equal(c(unequal$lb_diff, unequal$ub_diff), as.double(reference$conf.int))

  expect_equal(result$r$N_1, 4L)
  expect_equal(result$r$N_2, 3L)
  expect_equal(result$r$groups, c(2, 1))
  expect_equal(result$r$mu_diff, 7)
  expect_equal(result$r$df_t, 529/86 - 2)
  expect_equal(result$r$level, 90)
  expect_equal(result$r$se, sqrt(23/6))
  expect_equal(result$r$p, 2 * stats::pt(-7 / sqrt(23/6), 529/86 - 2))
  expect_equal(result$r$p_l + result$r$p_u, 1)
})

test_that("ttest supports one sample, paired rows, and unpaired columns", {
  data <- data.frame(x = c(1, 4, 8, 5, NA), y = c(1, 3, 5, NA, 4))
  session <- statistics_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "ttest x == 3 in 1/3", "ttest x==y",
    "ttest x==y, unpaired", "capture ttest x==y, unequal"
  ))
  expect_true(result$ok)
  one_sample <- result$log[[1L]]$output
  reference <- stats::t.test(data$x[1:3], mu = 3)
  expect_equal(one_sample$t, unname(reference$statistic))
  expect_equal(c(one_sample$lb_1, one_sample$ub_1), as.double(reference$conf.int))

  paired <- result$log[[2L]]$output
  expect_equal(paired$N_1, 3L)
  expect_equal(paired$N_2, 3L)
  expect_equal(paired$mu_diff, 4/3)
  expect_equal(paired$sd_diff, sqrt(7/3))
  expect_equal(paired$t, 4/sqrt(7))
  expect_equal(result$r$N_combined, 8L)
  expect_equal(result$r$p, stats::t.test(data$x, data$y, var.equal = TRUE)$p.value)
  expect_identical(result$diagnostics[[1L]]$reason, "invalid_ttest_syntax")
})

test_that("tabulate retains frequencies, labels and distinct missing categories", {
  category <- c(2, 1, 2, NA_real_, s2rdta::s2r_tagged_missing(c("a", "z")))
  attr(category, "labels") <- c(Low = 1, High = 2)
  data <- data.frame(category = category)
  data$category <- category
  session <- statistics_session(data)
  result <- s2rruntime::s2r_execute(session, c("tabulate category", "tabulate category, missing"))
  expect_true(result$ok)
  observed <- result$log[[1L]]$output
  expect_equal(observed$N, 3L)
  expect_identical(observed$table$code, c("1", "2"))
  expect_identical(observed$table$label, c("Low", "High"))
  expect_identical(observed$table$frequency, c(1L, 2L))
  expect_equal(observed$table$cumulative, c(100/3, 100))

  expect_identical(result$r$table$code, c("1", "2", ".", ".a", ".z"))
  expect_identical(s2rdta::s2r_missing_tag(result$r$table$value), c(NA, NA, "", "a", "z"))
  expect_identical(result$r$table$frequency, c(1L, 2L, 1L, 1L, 1L))
})

test_that("two-way tabulate reports percentages and uncorrected Pearson chi-squared", {
  data <- data.frame(first = rep(c("b", "a"), each = 5),
                     second = c(2, 2, 2, 2, 1, 2, 1, 1, 1, 1))
  session <- statistics_session(data)
  result <- s2rruntime::s2r_execute(session, c(
    "tabulate first second, chi2 row column cell",
    "capture tabulate first if 0"
  ))
  expect_true(result$ok)
  expect_equal(result$r$N, 10L)
  expect_equal(result$r$r, 2L)
  expect_equal(result$r$c, 2L)
  expect_equal(result$r$table, matrix(c(4, 1, 1, 4), 2L, dimnames = list(first = c("a", "b"), second = c("1", "2"))))
  expect_equal(unname(result$r$row_percent), matrix(c(80, 20, 20, 80), 2L))
  expect_equal(unname(result$r$column_percent), matrix(c(80, 20, 20, 80), 2L))
  expect_equal(unname(result$r$cell_percent), matrix(c(40, 10, 10, 40), 2L))
  expect_equal(result$r$chi2, 3.6)
  expect_equal(result$r$p, stats::pchisq(3.6, 1, lower.tail = FALSE))
  expect_identical(result$diagnostics[[1L]]$reason, "no_observations")
})
