run_reshape <- function(data, lines) {
  session <- s2rruntime::s2r_session()
  s2r_register_commands(session)
  session$data <- s2rdta::s2r_data(data)
  s2rruntime::s2r_execute(session, lines)
}

test_that("reshape long sorts composite IDs and pads absent period columns", {
  data <- data.frame(
    district = c("B", "A", "A"), id = c(1L, 2L, 1L),
    income4 = c(26, 22, s2rdta::s2r_tagged_missing("b")),
    income0 = c(20, 16, 10), code4 = c("b", "a", "c"), constant = c(TRUE, FALSE, TRUE)
  )
  attr(data, "notes") <- "Synthetic data"
  attr(data$id, "label") <- "Person ID"
  attr(data$income0, "label") <- attr(data$income4, "label") <- "Income"
  attr(data$income0, "format.stata") <- attr(data$income4, "format.stata") <- "%9.0g"

  result <- run_reshape(data, "reshape long income code, i(district id) j(period)")
  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(names(output), c("district", "id", "period", "income", "code", "constant"))
  expect_identical(output$district, c("A", "A", "A", "A", "B", "B"))
  expect_identical(as.integer(output$id), c(1L, 1L, 2L, 2L, 1L, 1L))
  expect_identical(output$period, rep(c(0L, 4L), 3L))
  expect_identical(as.double(output$income), c(10, NA_real_, 16, 22, 20, 26))
  expect_identical(s2rdta::s2r_missing_tag(output$income), c(NA, "b", NA, NA, NA, NA))
  expect_identical(output$code, c("", "c", "", "a", "", "b"))
  expect_identical(output$constant, c(TRUE, TRUE, FALSE, FALSE, TRUE, TRUE))
  expect_identical(attr(output, "notes"), "Synthetic data")
  expect_identical(attr(output$id, "label"), "Person ID")
  expect_identical(attr(output$income, "label"), "Income")
  expect_identical(attr(output$income, "format.stata"), "%9.0g")
})

test_that("reshape wide matches keys and preserves typed missing and metadata", {
  data <- data.frame(
    id = c(2L, 1L, 1L), period = c(4, 4, 0), income = c(21, NA, 10),
    code = c("a", "b", "c"), time = as.Date(c("2020-01-02", "2020-01-01", "2020-01-01"))
  )
  data$income[[2L]] <- s2rdta::s2r_tagged_missing("z")
  attr(data$income, "label") <- "Synthetic income"
  attr(data$income, "labels") <- c(ten = 10)

  result <- run_reshape(data, "reshape wide income code, i(id) j(period)")
  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(names(output), c("id", "income0", "code0", "income4", "code4", "time"))
  expect_identical(output$id, 1:2)
  expect_identical(as.double(output$income0), c(10, NA_real_))
  expect_identical(output$code0, c("c", ""))
  expect_identical(s2rdta::s2r_missing_tag(output$income4), c("z", NA))
  expect_identical(attr(output$income4, "label"), "Synthetic income")
  expect_identical(attr(output$income0, "labels"), c(ten = 10))
  expect_identical(output$time, as.Date(c("2020-01-01", "2020-01-02")))

  restored <- run_reshape(output, "reshape long income code, i(id) j(period)")
  expect_true(restored$ok)
  expect_identical(as.data.frame(restored$data)$code, c("c", "b", "", "a"))
})

test_that("reshape long promotes numeric values and reports conflicting metadata", {
  data <- data.frame(id = 1:2, x1 = 1:2, x2 = c(1.5, 2.5))
  data$x1 <- structure(data$x1, labels = c(one = 1L), label = "First period",
                       class = c("haven_labelled", "vctrs_vctr", "integer"))
  data$x2 <- structure(data$x2, labels = c(one = 1), label = "Second period",
                       class = c("haven_labelled", "vctrs_vctr", "double"))

  result <- run_reshape(data, "reshape long x, i(id) j(period)")
  expect_true(result$ok)
  output <- as.data.frame(result$data)
  expect_identical(as.double(output$x), c(1, 1.5, 2, 2.5))
  expect_s3_class(output$x, "haven_labelled")
  expect_identical(attr(output$x, "labels"), c(one = 1))
  expect_null(attr(output$x, "label", exact = TRUE))
  expect_match(result$log[[1L]]$warnings, "conflicting metadata.*label")
})

test_that("reshaping invalidates estimates only after a successful shape change", {
  data <- data.frame(id = 1:4, x1 = c(4, 6, 9, 10), x2 = c(12, 9, 8, 6))
  failed <- run_reshape(data, c("regress x1 id",
                                "capture reshape long x, i(id) j(x2)"))
  expect_true(failed$ok)
  expect_identical(failed$diagnostics[[1L]]$reason, "variable_already_defined")
  expect_s3_class(failed$e, "s2r_est")
  expect_identical(as.data.frame(failed$data), data)

  converted <- run_reshape(data, c("regress x1 id", "reshape long x, i(id) j(period)"))
  expect_true(converted$ok)
  expect_identical(converted$e, list())
  expect_equal(nrow(as.data.frame(converted$data)), 8L)
})

test_that("reshape rejects invalid keys and types without altering data", {
  cases <- list(
    list(data.frame(id = c(1L, 1L), x1 = 1:2),
         "reshape long x, i(id) j(period)", "duplicate_reshape_id"),
    list(data.frame(id = rep(1L, 2L), period = c(1L, 1L), x = 1:2),
         "reshape wide x, i(id) j(period)", "duplicate_reshape_period"),
    list(data.frame(id = rep(1L, 2L), period = 1:2, x = 1:2,
                    constant = s2rdta::s2r_tagged_missing(c("a", "b"))),
         "reshape wide x, i(id) j(period)", "varying_reshape_constant"),
    list(data.frame(id = 1L, x1 = 1L, x2 = "a"),
         "reshape long x, i(id) j(period)", "reshape_type_mismatch"),
    list(data.frame(id = 1L, x1 = as.Date("2020-01-01"), x2 = 1L),
         "reshape long x, i(id) j(period)", "reshape_type_mismatch"),
    list(data.frame(id = 1L, x01 = 1L),
         "reshape long x, i(id) j(period)", "unsupported_reshape_period"),
    list(data.frame(id = 1L, x111 = 1L),
         "reshape long x x1, i(id) j(period)", "ambiguous_reshape_stub"),
    list(data.frame(id = NA_integer_, x1 = 1L),
         "reshape long x, i(id) j(period)", "missing_reshape_id"),
    list(data.frame(id = integer(), x1 = integer()),
         "reshape long x, i(id) j(period)", "no_observations")
  )
  for (case in cases) {
    result <- run_reshape(case[[1L]], paste("capture", case[[2L]]))
    expect_true(result$ok)
    expect_true(result$diagnostics[[1L]]$captured)
    expect_identical(result$diagnostics[[1L]]$reason, case[[3L]])
    expect_identical(as.data.frame(result$data), case[[1L]])
  }
})
