file_test_session <- function(path = NULL) {
  session <- s2rruntime::s2r_session(output_dir = path)
  s2r_register_commands(session)
  session
}

text_contents <- function(path) {
  rawToChar(readBin(path, "raw", n = file.info(path)$size))
}

test_that("file write uses literal text, scalar expressions, tabs and explicit newlines", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  session <- file_test_session(directory)
  path <- file.path(directory, "results sample.txt")
  started <- s2rruntime::s2r_execute(session, c(
    'file open handle using "results sample.txt", write text',
    'file write handle "total" _tab ((3 + 4) * 2) _n',
    'capture file write handle "partial" unexpected',
    'file write handle "tag" _tab (.a) _tab (.)'
  ))
  expect_true(started$ok)
  expect_identical(started$diagnostics[[1L]]$reason, "invalid_file_write_piece")
  expect_false(file.exists(path))
  result <- s2rruntime::s2r_execute(session, "file close handle")
  expect_true(result$ok)
  expect_identical(text_contents(path), "total\t14\ntag\t.a\t.")
})

test_that("file output requires authorization and cannot replace without permission", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  authorized <- file_test_session(directory)
  refused <- s2rruntime::s2r_execute(file_test_session(), "file open handle using output.txt, write")
  expect_identical(refused$diagnostics[[1L]]$reason, "output_not_authorized")
  path <- file.path(directory, "output.txt")
  writeBin(charToRaw("old"), path)
  result <- s2rruntime::s2r_execute(authorized, c(
    "capture file open handle using output.txt, write",
    'capture file open handle using "../outside.txt", write',
    "file open handle using output.txt, write replace",
    'file write handle "" "new"',
    "capture file open handle using third.txt, write"
  ))
  expect_true(result$ok)
  expect_identical(vapply(result$diagnostics, `[[`, character(1), "reason"),
                   c("output_already_exists", "invalid_output_filename", "output_handle_already_open"))
  expect_identical(text_contents(path), "old")
  expect_true(s2rruntime::s2r_execute(authorized, "file close handle")$ok)
  expect_identical(text_contents(path), "new")
})

test_that("file close protects destinations that appeared after open", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  session <- file_test_session(directory)
  path <- file.path(directory, "output.txt")
  expect_true(s2rruntime::s2r_execute(session, c(
    "file open target using output.txt, write",
    'file write target "original staged content"'
  ))$ok)
  writeBin(charToRaw("other writer"), path)
  failed <- s2rruntime::s2r_execute(session, "capture file close target")
  expect_true(failed$ok)
  expect_identical(failed$diagnostics[[1L]]$reason, "output_already_exists")
  expect_identical(text_contents(path), "other writer")
  unlink(path)
  expect_true(s2rruntime::s2r_execute(session, "file close target")$ok)
  expect_identical(text_contents(path), "original staged content")
})

test_that("postfile publishes typed numeric rows after postclose and preserves active data", {
  directory <- tempfile()
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  session <- file_test_session(directory)
  original <- s2rdta::s2r_data(data.frame(original = c(4, 5)))
  session$data <- original
  path <- file.path(directory, "estimates.dta")
  pending <- s2rruntime::s2r_execute(session, c(
    "postfile metrics estimate flag using estimates, double",
    "post metrics (1 + 2) (abs(-4))",
    "capture post metrics (98)",
    'capture post metrics (98) ("bad")',
    "post metrics (0.1) (.z)"
  ))
  expect_true(pending$ok)
  expect_false(file.exists(path))
  expect_identical(vapply(pending$diagnostics, `[[`, character(1), "reason"),
                   c("invalid_post_values", "type_mismatch"))
  final <- s2rruntime::s2r_execute(session, "postclose metrics")
  expect_true(final$ok)
  expect_identical(final$data, original)
  output <- as.data.frame(s2rdta::s2r_read_dta(path))
  expect_identical(names(output), c("estimate", "flag"))
  expect_equal(as.double(output$estimate), c(3, 0.1), tolerance = 1e-15)
  expect_equal(as.double(output$flag), c(4, NA_real_))
  expect_identical(s2rdta::s2r_missing_tag(output$flag), c(NA_character_, "z"))
})
