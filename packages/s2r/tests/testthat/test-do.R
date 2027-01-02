write_script <- function(lines) {
  path <- tempfile(fileext = ".do")
  writeLines(lines, path)
  path
}

test_that("a local do-file produces the expected data and model", {
  work_dir <- tempfile()
  dir.create(work_dir)
  fixture <- normalizePath(test_path("fixtures", "analysis.do"))
  previous <- setwd(work_dir)
  on.exit({
    setwd(previous)
    unlink(work_dir, recursive = TRUE)
  })

  data <- data.frame(x = as.double(1:6), y = c(6, 6, 12, 14, 17, 20))
  attr(data$x, "label") <- "Input variable"
  haven::write_dta(data, "observations.dta", version = 14)
  result <- s2r_do(fixture)

  expect_s3_class(result, "s2r_result")
  expect_true(result$ok)
  expect_identical(result$rc, 0L)
  expect_length(result$diagnostics, 0L)
  summary_event <- Filter(function(event) identical(event$name, "summarize"), result$log)
  expect_length(summary_event, 1L)
  expect_true(summary_event[[1L]]$quiet)
  expect_null(summary_event[[1L]]$output)
  use_event <- Filter(function(event) identical(event$name, "use"), result$log)
  expect_length(use_event, 1L)
  expect_identical(use_event[[1L]]$macros[[1L]]$name, "input")
  expect_identical(use_event[[1L]]$macros[[1L]]$span$line, 4L)
  output <- as.data.frame(result$data)
  expect_equal(as.double(output$z), c(2, 4, 6, 8, 11, 12))
  expect_equal(as.double(output$fitted), c(5, 8, 11, 14, 17, 20), tolerance = 1e-10)
  expect_identical(attr(output$x, "label"), "Input variable")
  expect_equal(result$r$mean, 7.25)
  expect_equal(result$e$b[c("x", "_cons")], c(x = 3, `_cons` = 2), tolerance = 1e-10)
  expect_equal(unname(result$e$V[c("x", "_cons"), c("x", "_cons")]),
               matrix(c(0.2, -0.6, -0.6, 2.2), 2L), tolerance = 1e-10)
  expect_identical(result$e$sample, c(rep(TRUE, 5L), FALSE))
})

test_that("uncaptured and captured failures return source diagnostics", {
  script <- write_script(c("* synthetic failure", "unknown_s2r_command", "version 18"))
  captured <- write_script(c("capture unknown_s2r_command", "version 18"))
  on.exit(unlink(c(script, captured)))

  halted <- s2r_do(script)
  expect_false(halted$ok)
  expect_identical(halted$rc, 199L)
  expect_length(halted$diagnostics, 1L)
  failure <- halted$diagnostics[[1L]]
  expect_identical(failure$reason, "unsupported_command")
  expect_identical(failure$stage, "dispatch")
  expect_identical(failure$span$file, script)
  expect_identical(failure$span$line, 2L)
  expect_equal(halted$version, 19)

  continued <- s2r_do(script, stop_on_error = FALSE)
  expect_false(continued$ok)
  expect_equal(continued$version, 18)

  recovered <- s2r_do(captured)
  expect_true(recovered$ok)
  expect_length(recovered$diagnostics, 1L)
  expect_true(recovered$diagnostics[[1L]]$captured)
  expect_identical(recovered$capture_rc, 199L)
  expect_equal(recovered$version, 18)
})

test_that("an unreadable script returns a failed result", {
  result <- s2r_do(tempfile(fileext = ".do"))
  expect_s3_class(result, "s2r_result")
  expect_false(result$ok)
  expect_length(result$diagnostics, 1L)
})

test_that("the public entry point runs versioned code and publishes authorized results", {
  directory <- tempfile()
  dir.create(directory)
  input <- tempfile(fileext = ".dta")
  haven::write_dta(data.frame(x = 1:3), input, version = 14L)
  script <- write_script(c(
    sprintf('use "%s", clear', normalizePath(input, winslash = "/")),
    "version 4: generate double old = -x^2",
    "generate double modern = -x^2",
    "log using analysis, text", "count if x >= 2",
    "postfile counts n using results, double", "post counts (r(N))",
    "postclose counts", "log close", "save transformed"
  ))
  on.exit({
    unlink(c(input, script))
    unlink(directory, recursive = TRUE)
  })

  result <- s2r_do(script, output_dir = directory)
  expect_true(result$ok)
  transformed <- haven::read_dta(file.path(directory, "transformed.dta"))
  expect_equal(as.double(transformed$old), c(1, 4, 9))
  expect_equal(as.double(transformed$modern), c(-1, -4, -9))
  expect_equal(as.double(haven::read_dta(file.path(directory, "results.dta"))$n), 2)
  expect_true(any(grepl("^\\. count", readLines(file.path(directory, "analysis.log")))))
  expect_identical(s2r_do(script)$diagnostics[[1L]]$reason, "output_not_authorized")
})

test_that("one do-file can append, join, and reshape local datasets", {
  master <- tempfile(fileext = ".dta")
  supplement <- tempfile("additional rows ", fileext = ".dta")
  lookup <- tempfile(fileext = ".dta")
  stata_path <- function(path) normalizePath(path, winslash = "/")

  haven::write_dta(data.frame(ID = c(2, 1), Amount1 = c(20, 10), Amount2 = c(21, 11)),
                   master, version = 14L)
  haven::write_dta(data.frame(ID = 3, Amount1 = 30, Amount2 = 31), supplement, version = 14L)
  regions <- data.frame(ID = 2:4, Region = c("east", "west", "south"))
  attr(regions$Region, "label") <- "Lookup region"
  haven::write_dta(regions, lookup, version = 14L)
  script <- write_script(c(
    sprintf('use "%s", clear', stata_path(master)),
    sprintf('append using "%s", generate(Source)', stata_path(supplement)),
    sprintf('merge 1:1 ID using "%s", keep(master match) nogenerate', stata_path(lookup)),
    'reshape long Amount, i(ID) j(Period)'
  ))
  on.exit(unlink(c(master, supplement, lookup, script)))

  result <- s2r_do(script)
  expect_true(result$ok)
  expect_length(result$diagnostics, 0L)
  output <- as.data.frame(result$data)
  expect_equal(as.double(output$ID), rep(1:3, each = 2L))
  expect_equal(as.double(output$Period), rep(1:2, 3L))
  expect_equal(as.double(output$Amount), c(10, 11, 20, 21, 30, 31))
  expect_equal(as.double(output$Source), c(0, 0, 0, 0, 1, 1))
  expect_identical(as.character(output$Region), rep(c("", "east", "west"), each = 2L))
  expect_identical(attr(output$Region, "label"), "Lookup region")
})
