append_session <- function(data = NULL) {
  session <- s2rruntime::s2r_session()
  s2r_register_commands(session)
  if (!is.null(data)) {
    session$data <- s2rdta::s2r_data(data)
  }
  session
}

append_dta <- function(data, prefix = "s2r-append-") {
  path <- tempfile(pattern = prefix, fileext = ".dta")
  s2rdta::s2r_write_dta(data, path)
  normalizePath(path, winslash = "/")
}

test_that("append stacks files by exact variable name and tags the source rows", {
  master <- data.frame(id = c(2L, 1L), code = c(1, s2rdta::s2r_tagged_missing("x")),
                       master_text = c("one", "two"))
  attr(master, "label") <- "Master data"
  attr(master$code, "label") <- "Master code"
  attr(master$code, "labels") <- c(First = 1)
  attr(master$code, "format.stata") <- "%9.2f"
  incoming <- data.frame(code = c(s2rdta::s2r_tagged_missing("a"), 2.5),
                         id = c(4L, 3L), incoming_score = c(20, 30))
  attr(incoming$code, "label") <- "Using code"
  attr(incoming$incoming_score, "label") <- "File score"
  first <- append_dta(incoming, prefix = "s2r append ")
  second <- append_dta(data.frame(id = 5L, incoming_score = 40,
                                  arriving_text = "arrived"))
  on.exit(unlink(c(first, second)))
  second_without_extension <- tools::file_path_sans_ext(second)

  lines <- sprintf('append using "%s" "%s", generate(source)', first, second_without_extension)
  result <- s2rruntime::s2r_execute(append_session(master), lines)
  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(names(output), c("id", "code", "master_text", "incoming_score",
                                   "arriving_text", "source"))
  expect_equal(as.numeric(output$id), c(2, 1, 4, 3, 5))
  expect_identical(output$source, c(0L, 0L, 1L, 1L, 2L))
  expect_identical(output$master_text, c("one", "two", "", "", ""))
  expect_identical(as.character(output$arriving_text), c("", "", "", "", "arrived"))
  expect_equal(as.numeric(output$incoming_score), c(NA, NA, 20, 30, 40))
  expect_equal(as.numeric(output$code[c(1, 4)]), c(1, 2.5))
  expect_identical(s2rdta::s2r_missing_tag(output$code), c(NA, "x", "a", NA, ""))
  expect_identical(attr(output, "label"), "Master data")
  expect_identical(attr(output$code, "label"), "Master code")
  expect_identical(attr(output$code, "format.stata"), "%9.2f")
  expect_equal(attr(output$code, "labels"), c(First = 1))
  expect_identical(attr(output$incoming_score, "label"), "File score")
})

test_that("append can start without data or with an empty dataset", {
  path <- append_dta(data.frame(id = 4L))
  on.exit(unlink(path))
  line <- sprintf('append using "%s", generate(source)', path)
  empty_session <- s2rruntime::s2r_execute(append_session(), line)
  empty_frame <- s2rruntime::s2r_execute(append_session(data.frame(note = character())), line)

  expect_true(empty_session$ok)
  expect_true(empty_frame$ok)
  expect_identical(as.data.frame(empty_session$data)$source, 1L)
  expect_identical(as.data.frame(empty_frame$data)$note, "")
})

test_that("append preserves supported date and datetime columns", {
  stamp <- as.POSIXct("2020-01-01 12:00:00", tz = "UTC")
  master <- data.frame(day = as.Date("2020-01-01"), stamp = stamp)
  incoming <- append_dta(data.frame(day = as.Date("2020-01-02")))
  on.exit(unlink(incoming))

  result <- s2rruntime::s2r_execute(append_session(master),
                                   sprintf('append using "%s"', incoming))
  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(output$day, as.Date(c("2020-01-01", "2020-01-02")))
  expect_s3_class(output$stamp, "POSIXct")
  expect_identical(as.double(output$stamp), c(as.double(stamp), NA_real_))
})

test_that("append unions notes on haven backends that read notes", {
  skip_if(utils::packageVersion("haven") < "2.6.0")
  first <- data.frame(id = 1)
  second <- data.frame(id = 2)
  attr(first, "notes") <- c("First note", "Shared note")
  attr(second, "notes") <- c("Shared note", "Next note")
  path_first <- append_dta(first)
  path_second <- append_dta(second)
  on.exit(unlink(c(path_first, path_second)))

  lines <- c(sprintf('use "%s"', path_first), sprintf('append using "%s"', path_second))
  result <- s2rruntime::s2r_execute(append_session(), lines)
  expect_true(result$ok)
  meta <- attr(as.data.frame(result$data), "haven_meta", exact = TRUE)
  expect_identical(attr(meta, "notes", exact = TRUE), c("First note", "Shared note", "Next note"))
})

test_that("append extends a previous estimation sample with false values", {
  incoming <- append_dta(data.frame(x = 5:6, y = c(10, 12)))
  on.exit(unlink(incoming))
  master <- data.frame(x = 1:4, y = c(2, 4, 7, 8))
  lines <- c("regress y x", sprintf('append using "%s"', incoming),
             "generate double estimation_row = e(sample)")
  result <- s2rruntime::s2r_execute(append_session(master), lines)
  expect_true(result$ok)
  expect_identical(result$e$sample, c(TRUE, TRUE, TRUE, TRUE, FALSE, FALSE))
  expect_equal(as.numeric(as.data.frame(result$data)$estimation_row), c(1, 1, 1, 1, 0, 0))
})

test_that("append promotes float storage when incoming values need double precision", {
  value <- 0.123456789012345
  replacement <- 1.23456789012345
  incoming <- append_dta(data.frame(score = value))
  on.exit(unlink(incoming))

  lines <- c("generate score = 1", sprintf('append using "%s"', incoming),
             "replace score = 1.23456789012345 in 1")
  result <- s2rruntime::s2r_execute(append_session(data.frame(id = 1L)), lines)
  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(as.numeric(output$score), c(replacement, value))
  expect_identical(attr(output$score, "s2r_storage"), "double")
})

test_that("append failures leave the data unchanged even after reading the first file", {
  first <- append_dta(data.frame(id = 4L, incoming = 5L))
  incompatible <- append_dta(data.frame(id = "text"))
  missing <- tempfile(fileext = ".dta")
  on.exit(unlink(c(first, incompatible)))
  master <- data.frame(id = 1:2)
  session <- append_session(master)
  lines <- c(
    sprintf('capture append using "%s" "%s"', first, incompatible),
    sprintf('capture append using "%s" "%s"', first, missing),
    sprintf('capture append using "%s", generate(incoming)', first),
    sprintf('capture append using "%s", force', first)
  )
  result <- s2rruntime::s2r_execute(session, lines, file = "append.do")

  expect_true(result$ok)
  expect_false(session$data_changed)
  expect_identical(as.data.frame(result$data), master)
  expect_identical(vapply(result$diagnostics, `[[`, integer(1), "rc"),
                   c(106L, 601L, 110L, 198L))
  expect_identical(vapply(result$diagnostics, function(error) error$span$line, integer(1)), 1:4)
})
