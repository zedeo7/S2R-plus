with_merge_using <- function(data, code) {
  path <- tempfile("merge using ", fileext = ".dta")
  on.exit(unlink(path))
  s2rdta::s2r_write_dta(data, path)
  path <- normalizePath(path, winslash = "/")
  code(sprintf('using "%s"', path))
}

merge_session <- function(data) {
  session <- s2rruntime::s2r_session()
  s2r_register_commands(session)
  session$data <- s2rdta::s2r_data(data)
  session
}

test_that("one-to-one merge keeps master values and preserves data from both sources", {
  master <- data.frame(id = c(2, 1, 3), score = c(NA, 11, 33),
                       left = c("two", "one", "three"))
  attr(master, "label") <- "Master data"
  attr(master, "notes") <- "Master note"
  attr(master$score, "label") <- "Master score"
  using <- data.frame(id = c(4, 2, 1), score = c(44, 22, 11),
                      right = c(400, s2rdta::s2r_tagged_missing("a"), 100))
  attr(using$right, "label") <- "Using column"

  result <- with_merge_using(using, function(file) {
    s2rruntime::s2r_execute(merge_session(master), paste("merge 1:1 id", file))
  })
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_identical(names(data), c("id", "score", "left", "right", "_merge"))
  expect_equal(as.double(data$id), c(2, 1, 3, 4))
  expect_equal(as.double(data$score), c(NA, 11, 33, 44))
  expect_identical(as.character(data$left), c("two", "one", "three", ""))
  expect_identical(s2rdta::s2r_missing_tag(data$right), c("a", NA, "", NA))
  expect_identical(as.integer(data$'_merge'), c(3L, 3L, 1L, 2L))
  expect_identical(attr(data$'_merge', "labels"),
                   c("Master only (1)" = 1L, "Using only (2)" = 2L, "Matched (3)" = 3L))
  expect_identical(attr(data, "label"), "Master data")
  expect_identical(attr(data, "notes"), "Master note")
  expect_identical(attr(data$score, "label"), "Master score")
  expect_identical(attr(data$right, "label"), "Using column")
  expect_identical(result$log[[1L]]$output$N, c(1L, 1L, 2L))
})

test_that("many-to-one compound keys are exact and keep() selects match categories", {
  master <- data.frame(a = c("a|b", "a", "a|b", "missing"),
                       b = c("c", "b|c", "c", ""), x = 1:4)
  using <- data.frame(a = c("a", "a|b", "extra"),
                      b = c("b|c", "c", ""), z = c(10, 20, 30))
  result <- with_merge_using(using, function(file) {
    command <- paste0("merge m:1 a b ", file, ", keep(match 2) nogenerate")
    s2rruntime::s2r_execute(merge_session(master), command)
  })
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_identical(names(data), c("a", "b", "x", "z"))
  expect_equal(as.double(data$x), c(1, 2, 3, NA))
  expect_equal(as.double(data$z), c(20, 10, 20, 30))
  expect_identical(result$log[[1L]]$output$N, c(0L, 1L, 3L))
})

test_that("one-to-many keeps the master prefix and repeats the estimation sample", {
  master <- data.frame(id = c(2L, 1L, 3L), value = c(22, 11, 33))
  using <- data.frame(id = c(2L, 1L, 4L, 2L, 1L), value = 101:105, seq = 1:5)
  session <- merge_session(master)
  session$e <- list(b = c(id = 11), sample = c(TRUE, FALSE, TRUE))
  result <- with_merge_using(using, function(file) {
    s2rruntime::s2r_execute(session, paste0("merge 1:m id ", file, ", generate(source)"))
  })
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_equal(as.double(data$id), c(2, 1, 3, 4, 2, 1))
  expect_equal(as.double(data$value), c(22, 11, 33, 103, 22, 11))
  expect_equal(as.double(data$seq), c(1, 2, NA, 3, 4, 5))
  expect_identical(as.integer(data$source), c(3L, 3L, 1L, 2L, 3L, 3L))
  expect_identical(result$e$b, c(id = 11))
  expect_identical(result$e$sample, c(TRUE, FALSE, TRUE, FALSE, TRUE, FALSE))
})

test_that("ordinary and extended missing keys have separate exact identities", {
  tagged <- s2rdta::s2r_tagged_missing
  master <- data.frame(id = c(NA_real_, tagged("a"), tagged("b"), 9))
  using <- data.frame(id = c(tagged("b"), NA_real_, tagged("a"), tagged("c"), 8),
                      values = c(11, 22, 33, 44, 55))
  result <- with_merge_using(using, function(file) {
    s2rruntime::s2r_execute(merge_session(master), paste("merge 1:1 id", file))
  })
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_identical(s2rdta::s2r_missing_tag(data$id), c("", "a", "b", NA, "c", NA))
  expect_equal(as.double(data$values), c(22, 33, 11, NA, 44, 55))
  expect_identical(as.integer(data$'_merge'), c(3L, 3L, 3L, 1L, 2L, 2L))
})

test_that("invalid merge keys and options leave the active dataset unchanged", {
  master <- data.frame(id = c(1, 1), value = 1:2)
  duplicate_using <- data.frame(id = c(1, 1), value = c(3, 4))
  result <- with_merge_using(duplicate_using, function(file) {
    s2rruntime::s2r_execute(merge_session(master), c(
      paste("capture merge 1:1 id", file),
      paste("capture merge m:1 id", file),
      paste("capture merge 1:m absent", file),
      paste0("capture merge 1:1 id ", file, ", generate(source) nogenerate")
    ))
  })
  expect_true(result$ok)
  expect_identical(as.data.frame(result$data), master)
  expect_identical(vapply(result$diagnostics, `[[`, "", "reason"),
                   c("merge_duplicate_master_keys", "merge_duplicate_using_keys",
                     "variable_not_found", "conflicting_merge_options"))
  expect_true(all(vapply(result$diagnostics, `[[`, FALSE, "captured")))

  invalid_type <- with_merge_using(data.frame(id = "1"), function(file) {
    s2rruntime::s2r_execute(merge_session(master), paste("merge m:1 id", file))
  })
  expect_false(invalid_type$ok)
  expect_identical(as.data.frame(invalid_type$data), master)
  expect_identical(invalid_type$diagnostics[[1L]]$reason, "type_mismatch")
})

test_that("keeping no rows retains the merged schema", {
  master <- data.frame(id = 1L, x = 1)
  using <- data.frame(id = 1L, y = 2)
  result <- with_merge_using(using, function(file) {
    s2rruntime::s2r_execute(merge_session(master), paste0("merge 1:1 id ", file, ", keep(1)"))
  })
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_identical(names(data), c("id", "x", "y", "_merge"))
  expect_identical(nrow(data), 0L)
})

test_that("date and datetime keys keep their types through merge", {
  days <- as.Date(c("2020-02-29", "2021-01-01", "2021-01-02"))
  stamps <- as.POSIXct(c("2020-02-29 12:00:00", "2021-01-01 12:00:00",
                        "2021-01-02 12:00:00"), tz = "UTC")
  master <- data.frame(day = days[1:2], stamp = stamps[1:2])
  using <- data.frame(day = days[2:3], stamp = stamps[2:3], z = c(10, 20))
  result <- with_merge_using(using, function(file) {
    s2rruntime::s2r_execute(merge_session(master), paste("merge 1:1 day stamp", file))
  })
  expect_true(result$ok)
  data <- as.data.frame(result$data)
  expect_identical(data$day, days)
  expect_s3_class(data$stamp, "POSIXct")
  expect_identical(as.double(data$stamp), as.double(stamps))
  expect_equal(as.double(data$z), c(NA, 10, 20))
  expect_identical(as.integer(data$'_merge'), c(1L, 3L, 2L))
})
