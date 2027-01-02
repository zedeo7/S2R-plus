summary_reference <- function(x) {
  values <- as.double(x)
  values <- values[is.finite(values)]
  count <- length(values)
  out <- c(N = count, sum = 0, mean = NA_real_, var = NA_real_,
           sd = NA_real_, min = NA_real_, max = NA_real_)
  if (count > 0L) {
    out[["sum"]] <- sum(values)
    out[["mean"]] <- mean(values)
    out[["min"]] <- min(values)
    out[["max"]] <- max(values)
  }
  if (count > 1L) {
    out[["var"]] <- stats::var(values)
    out[["sd"]] <- sqrt(out[["var"]])
  }
  out
}

test_that("native summary kernel matches the pure R reference on boundary inputs", {
  cases <- list(
    c(1.5, -2, NA, Inf, NaN, 4, 0, 1e6),
    numeric(0),
    c(NA_real_, Inf, -Inf, NaN),
    c(3.25),
    c(1, 2, 3, 4, 5, 6, 7, 8, 9),
    seq(-1000, 1000, by = 0.5),
    c(1e9 + 1, 1e9 + 2, 1e9 + 3, 1e9 + 4),
    rep(7, 32)
  )
  for (x in cases) {
    native <- .Call("s2r_summary_stats_native", as.double(x), PACKAGE = "s2rcmds")
    expected <- summary_reference(x)
    expect_identical(names(native), names(expected))
    expect_identical(unname(native[["N"]]), unname(expected[["N"]]))
    expect_identical(is.na(native), is.na(expected))
    present <- !is.na(expected)
    expect_equal(unname(native[present]), unname(expected[present]), tolerance = 1e-10)
  }
})

test_that("native summary kernel stays accurate for large and random inputs", {
  set.seed(20270102)
  x <- c(stats::rnorm(10001), NA_real_, Inf, -Inf)
  native <- .Call("s2r_summary_stats_native", x, PACKAGE = "s2rcmds")
  expected <- summary_reference(x)
  expect_identical(unname(native[["N"]]), 10001)
  expect_equal(unname(native[names(native) != "N"]),
               unname(expected[names(expected) != "N"]), tolerance = 1e-10)
  expect_equal(unname(native[["var"]]), stats::var(x[is.finite(x)]), tolerance = 1e-10)
})

test_that("summary wrapper selects native or R and honours the global option", {
  x <- c(1, 2, 3, 4, 5)
  native <- s2r_summary_stats(x, engine = "native")
  expect_identical(native$engine, "native")
  expect_equal(native$mean, 3)
  expect_equal(native$var, 2.5)
  expect_equal(native$sd, sqrt(2.5))

  reference <- s2r_summary_stats_r(x)
  expect_identical(reference$engine, "r")
  expect_equal(reference$mean, 3)
  expect_equal(reference$var, 2.5)
  expect_identical(reference$N, 5L)

  auto <- s2r_summary_stats(x)
  expect_true(auto$engine %in% c("native", "r"))
  expect_equal(auto$mean, 3)

  old <- options(s2r.summary.engine = "r")
  on.exit(options(old), add = TRUE)
  expect_identical(s2r_summary_stats(x)$engine, "r")
  expect_error(s2r_summary_stats(x, engine = "bogus"))
})
