# Run from the repository root with the five S2R+ packages and app dependencies installed.
app <- new.env(parent = globalenv())
for (file in list.files("apps/workbench/R", pattern = "\\.R$", full.names = TRUE)) {
  source(file, local = app, encoding = "UTF-8")
}
source("apps/workbench/app.R", local = app, encoding = "UTF-8")

testthat::test_that("CSV, DTA and the practice data reach the same tested R backend", {
  csv <- tempfile(fileext = ".csv")
  dta <- tempfile(fileext = ".dta")
  demo <- app$workbench_demo()
  utils::write.csv(demo, csv, row.names = FALSE)
  haven::write_dta(demo, dta, version = 14L)
  on.exit(unlink(c(csv, dta)))

  for (path in c(csv, dta)) {
    loaded <- app$workbench_import(path, basename(path))
    testthat::expect_s3_class(loaded, "s2r_data")
    clean <- app$workbench_clean(as.data.frame(loaded), deduplicate = TRUE, complete = TRUE)
    testthat::expect_equal(clean$counts, c(before = 10, duplicate = 1, missing = 1, filter = 0, after = 8))
    result <- app$workbench_analyze(clean$data, "score", "hours")
    testthat::expect_equal(result$summary$mean, 15.5, tolerance = 1e-10)
    testthat::expect_equal(result$estimate$N, 8L)
    testthat::expect_equal(unname(result$estimate$b), c(3, 2), tolerance = 1e-10)
    testthat::expect_equal(result$coefficients$estimate, c(3, 2), tolerance = 1e-10)
    testthat::expect_true(all(result$coefficients$lower < result$coefficients$estimate))
    testthat::expect_true(all(result$coefficients$upper > result$coefficients$estimate))
  }
  testthat::expect_error(app$workbench_import(csv, "notes.txt"), "file_type")
  writeLines(c("x,x", "1,2"), csv)
  testthat::expect_error(app$workbench_import(csv, "broken.csv"), "invalid_headers")
  writeLines(c("x,y", "1"), csv)
  testthat::expect_error(app$workbench_import(csv, "broken.csv"), "import_failed")
  testthat::expect_error(app$workbench_clean(demo, column = "hours", lower = "5", upper = "3"),
                         "invalid_filter")
  testthat::expect_error(app$workbench_analyze(demo[1:2, ], "score", "hours"),
                         "insufficient_observations")
})

testthat::test_that("filter bounds, missing tags and summary-only reports are explicit", {
  demo <- app$workbench_demo()
  filtered <- app$workbench_clean(demo, column = "hours", lower = "5", upper = "7")
  testthat::expect_equal(filtered$data$hours, c(5, 6, 7))
  data <- data.frame(x = s2rdta::s2r_tagged_missing(c("a", "b", "a")))
  cleaned <- app$workbench_clean(data, deduplicate = TRUE)
  testthat::expect_identical(s2rdta::s2r_missing_tag(cleaned$data$x), c("a", "b"))
  summary <- app$workbench_analyze(filtered$data, "score")
  testthat::expect_null(summary$estimate)
  testthat::expect_equal(summary$summary$mean, 20)
})

testthat::test_that("the application keeps previews separate and exports its current analysis", {
  csv <- tempfile(fileext = ".csv")
  report <- tempfile(fileext = ".html")
  cleaned <- tempfile(fileext = ".csv")
  utils::write.csv(app$workbench_demo(), csv, row.names = FALSE)
  on.exit(unlink(c(csv, report, cleaned)))

  shiny::testServer(app$workbench_server, {
    session$setInputs(language = "en",
                      upload = data.frame(name = "<sample>.csv", datapath = csv))
    testthat::expect_equal(nrow(state$data), 10L)
    session$setInputs(deduplicate = TRUE, complete = TRUE)
    testthat::expect_equal(nrow(preview_clean()$data), 8L)
    testthat::expect_equal(nrow(state$data), 10L)
    session$setInputs(apply_clean = 1L)
    testthat::expect_equal(nrow(state$data), 8L)
    session$setInputs(outcome = "score", predictor = "hours", run_analysis = 1L)
    testthat::expect_equal(unname(current_analysis()$estimate$b), c(3, 2), tolerance = 1e-10)
    testthat::expect_match(as.character(output$plot_panel$html), 'id="chart"', fixed = TRUE)
    write_report(report)
    write_csv(cleaned)
    html <- paste(readLines(report, encoding = "UTF-8"), collapse = "\n")
    testthat::expect_match(html, "S2R+ analysis report", fixed = TRUE)
    testthat::expect_match(html, "&lt;sample&gt;.csv", fixed = TRUE)
    testthat::expect_match(html, "data:image/png;base64,", fixed = TRUE)
    testthat::expect_match(html, "Deduplicate", fixed = TRUE)
    testthat::expect_match(html, "Linear regression", fixed = TRUE)
    testthat::expect_equal(nrow(utils::read.csv(cleaned)), 8L)

    session$setInputs(undo_clean = 1L)
    testthat::expect_equal(nrow(state$data), 10L)
    testthat::expect_null(current_analysis())
    testthat::expect_length(state$history, 0L)
    session$setInputs(upload = data.frame(name = "unsupported.txt", datapath = csv))
    testthat::expect_equal(nrow(state$data), 10L)
    testthat::expect_identical(state$import_notice$key, "file_type")
  })
})
