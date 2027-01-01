test_that("a data frame retains dataset and column metadata in memory", {
  values <- haven::labelled(c(1, 2, s2r_tagged_missing("a"), NA_real_),
                            labels = c(first = 1, second = 2), label = "An input column")
  attr(values, "format.stata") <- "%9.0g"
  data <- data.frame(code = values)
  attr(data, "label") <- "Synthetic values"
  attr(data, "notes") <- "Created for this test"

  wrapped <- s2r_data(data)
  expect_identical(as.data.frame(wrapped), data)
  metadata <- s2r_data_metadata(wrapped)
  expect_identical(metadata$dataset$notes, "Created for this test")
  expect_identical(metadata$columns$code$label, "An input column")
  expect_identical(s2r_missing_tag(as.data.frame(wrapped)$code), c(NA, NA, "a", ""))
  expect_error(s2r_tagged_missing("A"), "lowercase")
})

test_that("local DTA input retains labels and extended missing values", {
  path <- tempfile(fileext = ".dta")
  on.exit(unlink(path))
  code <- haven::labelled(c(1, s2r_tagged_missing("z"), 2, NA_real_),
                          labels = c(first = 1, second = 2), label = "An input column")
  data <- data.frame(code = code)
  haven::write_dta(data, path, version = 14L, label = "Generated fixture")

  imported <- as.data.frame(s2r_read_dta(path))
  expect_identical(attr(imported, "label"), "Generated fixture")
  expect_identical(attr(imported$code, "label"), "An input column")
  expect_equal(attr(imported$code, "labels"), c(first = 1, second = 2))
  expect_identical(s2r_missing_tag(imported$code), c(NA, "z", NA, ""))
  expect_error(s2r_read_dta("https://example.invalid/input.dta"), "Only local DTA")
})

test_that("DTA output preserves supported metadata, values and missing tags", {
  path <- tempfile(fileext = ".dta")
  on.exit(unlink(path))
  code <- haven::labelled(c(1, s2r_tagged_missing("a"), 2, NA_real_),
                          labels = c(first = 1, second = 2), label = "An input column")
  attr(code, "format.stata") <- "%9.2f"
  instant <- as.POSIXct(rep("2020-01-02 22:00:00", 4L), tz = "America/New_York")
  data <- data.frame(code = code, instant = instant)
  attr(data, "label") <- "Generated fixture"

  written <- s2r_write_dta(s2r_data(data), path, version = 14)
  expect_true(file.exists(written))
  imported <- as.data.frame(s2r_read_dta(path))
  expect_identical(attr(imported, "label"), "Generated fixture")
  expect_identical(attr(imported$code, "label"), "An input column")
  expect_equal(attr(imported$code, "labels"), c(first = 1, second = 2))
  expect_identical(s2r_missing_tag(imported$code), c(NA, "a", NA, ""))
  expect_equal(as.double(imported$instant), as.double(instant))
  if ("meta" %in% getNamespaceExports("haven")) {
    metadata <- getExportedValue("haven", "meta")(imported$code)
    expect_identical(attr(metadata, "format", exact = TRUE), "%9.2f")
  } else {
    expect_identical(attr(imported$code, "format.stata"), "%9.2f")
  }
})

test_that("DTA output requires explicit permission to overwrite", {
  path <- tempfile(fileext = ".dta")
  on.exit(unlink(path))
  s2r_write_dta(data.frame(x = 1L), path)
  snapshot <- readBin(path, "raw", n = file.info(path)$size)

  expect_error(s2r_write_dta(data.frame(x = 2L), path), "already exists")
  expect_error(s2r_write_dta(data.frame(x = Inf), path, overwrite = TRUE), "infinite")
  expect_identical(readBin(path, "raw", n = file.info(path)$size), snapshot)
  expect_error(s2r_write_dta(data.frame(x = 3L), path, version = 19L), "version from 8 through 15")

  s2r_write_dta(data.frame(x = 4L), path, overwrite = TRUE)
  expect_equal(as.numeric(as.data.frame(s2r_read_dta(path))$x), 4)
})

test_that("DTA notes have an explicit writer version requirement", {
  path <- tempfile(fileext = ".dta")
  on.exit(unlink(path))
  data <- data.frame(x = 1L)
  attr(data, "notes") <- c("First synthetic note", "Second synthetic note")

  if (utils::packageVersion("haven") < "2.6.0") {
    expect_error(s2r_write_dta(data, path), "requires haven 2.6.0")
    expect_false(file.exists(path))
  } else {
    s2r_write_dta(data, path)
    imported <- getExportedValue("haven", "meta")(as.data.frame(s2r_read_dta(path)))
    expect_identical(attr(imported, "notes", exact = TRUE), attr(data, "notes"))
  }
})
