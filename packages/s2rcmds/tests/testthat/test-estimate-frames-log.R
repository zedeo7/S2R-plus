milestone_session <- function(data = NULL, version = 19L, output_dir = NULL) {
  session <- s2rruntime::s2r_session(version = version, output_dir = output_dir)
  s2r_register_commands(session)
  if (!is.null(data)) session$data <- s2rdta::s2r_data(data)
  session
}

test_that("stored OLS samples follow rows and Wald inference uses the common covariance", {
  data <- data.frame(x = 1:6, y = 2 + 3 * (1:6) + c(1, -2, 1, 0, 0, 0), order = 6:1)
  session <- milestone_session(data)
  run <- function(...) s2rruntime::s2r_execute(session, c(...))
  result <- run("regress y x in 1/5", "estimates store fitted, nocopy",
                "capture test x", "sort order", "keep in 1/4", "rename x age",
                "estimates restore fitted", "predict double xb if e(sample), xb")
  expect_true(result$ok)
  expect_identical(result$diagnostics[[1L]]$reason, "estimates_not_found")
  expect_identical(result$e$sample, c(FALSE, TRUE, TRUE, TRUE))
  expect_equal(as.double(as.data.frame(result$data)$xb), c(NA, 17, 14, 11))
  result <- run("test x = 2")
  expect_equal(result$r$F, 5, tolerance = 1e-10)
  expect_equal(result$r$p, pf(5, 1, 3, lower.tail = FALSE), tolerance = 1e-10)
  result <- run("lincom 2*x + _b[_cons], level(90)")
  expect_equal(result$r$estimate, 8, tolerance = 1e-10)
  expect_equal(result$r$se, sqrt(0.6), tolerance = 1e-10)
  expect_equal(result$r$lb, 8 - qt(0.95, 3) * sqrt(0.6), tolerance = 1e-10)
})

test_that("logit uses asymptotic Wald inference with the same coefficient interface", {
  session <- milestone_session(data.frame(y = c(0, 1, 1, 1), x = rep(2, 4)))
  result <- s2rruntime::s2r_execute(session, c(
    "logit y x, noconstant", "test x"
  ))
  expect_true(result$ok)
  expect_equal(result$r$chi2, 3 * log(3)^2 / 4, tolerance = 1e-9)
  result <- s2rruntime::s2r_execute(session, "lincom x")
  expect_true(result$ok)
  expect_equal(result$r$z, sqrt(3) * log(3) / 2, tolerance = 1e-9)
})

test_that("frames keep data separate and restore only observations belonging to a model", {
  session <- milestone_session(data.frame(x = 1:5, y = c(1, 4, 5, 8, 11)))
  run <- function(...) s2rruntime::s2r_execute(session, c(...))
  result <- run("regress y x in 1/4", "estimates store model", "frame copy default copy",
                "frame change copy", "drop in 1/2", "estimates restore model",
                "capture frame drop copy")
  expect_true(result$ok)
  expect_identical(result$diagnostics[[1L]]$reason, "cannot_drop_current_frame")
  expect_equal(as.data.frame(result$data)$x, 3:5)
  expect_identical(result$e$sample, rep(FALSE, 3))
  result <- run("frame rename default originals", "frame change originals",
                "frame drop copy", "estimates restore model", "frame dir")
  expect_true(result$ok)
  expect_equal(as.data.frame(result$data)$x, 1:5)
  expect_identical(result$e$sample, c(rep(TRUE, 4), FALSE))
  old <- s2rruntime::s2r_execute(milestone_session(version = 15L), "frame dir")
  expect_false(old$ok)
  expect_length(old$diagnostics, 1)
})

test_that("plain logs require authorization, pause cleanly and publish only on close", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  session <- milestone_session(data.frame(x = 1:3), output_dir = directory)
  run <- function(...) s2rruntime::s2r_execute(session, c(...))
  result <- run("log using analysis, text", "count", "log off",
                "summarize x", "log on", "quietly count")
  path <- file.path(directory, "analysis.log")
  expect_true(result$ok)
  expect_false(file.exists(path))
  expect_true(run("log close")$ok)
  lines <- readLines(path, encoding = "UTF-8")
  expect_length(grep("^\\. count", lines), 2)
  expect_false(any(grepl("^\\. summarize", lines)))
  expect_identical(run("log using analysis, text")$diagnostics[[1L]]$reason, "output_already_exists")
  denied <- s2rruntime::s2r_execute(milestone_session(), "log using analysis, text")
  expect_identical(denied$diagnostics[[1L]]$reason, "output_not_authorized")
})
