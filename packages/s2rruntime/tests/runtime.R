library(s2rruntime)

session <- s2r_session()
sample <- data.frame(group = c(2, 1, 2, 1),
                     x = c(5, NA_real_, s2rdta::s2r_tagged_missing("c"), 10))
attr(sample, "label") <- "Generated fixture"
session$data <- s2rdta::s2r_data(sample)
session$e$sample <- c(TRUE, FALSE, TRUE, FALSE)
stopifnot(
  identical(s2r_eval("2 + 3 * 4", session), 14),
  identical(s2r_eval('("a" + "b") == "ab"', session), 1),
  identical(s2r_eval("x > 9", session), c(0, 1, 1, 1)),
  identical(s2r_eval("x >= .c", session), c(0, 0, 1, 0)),
  identical(s2r_eval("!x", session), rep(0, 4)),
  identical(s2r_eval("inrange(x, 6, .)", session), c(0, 0, 0, 1)),
  identical(s2rdta::s2r_missing_tag(s2r_eval(".a + 1", session)), ""),
  identical(s2r_eval("1/0", session), NA_real_),
  identical(s2r_eval("e(sample)", session, c(2L, 3L)), c(0, 1)),
  identical(s2r_eval("missing(x)", session), c(0, 1, 1, 0))
)

s2r_register(session, "probe", function(session, call) {
  list(rows = call$rows, n = s2r_eval("_n", session, call$rows),
       n_total = s2r_eval("_N", session), version = call$version)
}, allow_by = TRUE)

result <- s2r_execute(session, c(
  "local minimum 5",
  "global test_value 2",
  "version 17",
  "set type double",
  "version 18: probe in 2/l if x > `minimum'",
  "quietly display 2",
  "capture display unknown_variable",
  "display _rc",
  "display _rc",
  "capture display 1",
  "display _rc",
  "capture by group: probe",
  "bysort group: probe if !missing(x)"
), "test.do")
stopifnot(
  isTRUE(result$ok), result$rc == 0L, result$version == 17,
  identical(result$settings$type, "double"),
  identical(result$log[[5L]]$output$rows, 2:4),
  result$log[[5L]]$output$version == 18,
  identical(result$log[[5L]]$macros[[1L]]$name, "minimum"),
  identical(result$log[[5L]]$macros[[1L]]$span$file, "test.do"),
  is.null(result$log[[6L]]$output), isTRUE(result$log[[6L]]$quiet),
  isTRUE(result$diagnostics[[1L]]$captured), result$diagnostics[[1L]]$rc == 111L,
  result$diagnostics[[1L]]$span$line == 7L, result$diagnostics[[1L]]$span$file == "test.do",
  result$log[[8L]]$output == 111, result$log[[9L]]$output == 111,
  result$log[[11L]]$output == 0, result$capture_rc == 5L,
  identical(result$diagnostics[[2L]]$reason, "not_sorted"),
  identical(result$log[[13L]]$output[[1L]]$output$n, 2),
  identical(result$log[[13L]]$output[[2L]]$output$n, 1),
  identical(as.data.frame(result$data)$group, c(1, 1, 2, 2)),
  identical(result$e$sample, c(FALSE, FALSE, TRUE, TRUE)),
  identical(attr(as.data.frame(result$data), "label"), "Generated fixture")
)

second <- s2r_execute(session, c("display $test_value", "display `minimum'", "display 9"),
                      stop_on_error = FALSE)
stopifnot(
  !second$ok, second$rc == 198L, second$version == 19,
  identical(second$log[[1L]]$output, 2), identical(second$log[[3L]]$output, 9)
)

failed <- s2r_execute_file(session, tempfile(fileext = ".do"))
stopifnot(!failed$ok, failed$rc == 601L, identical(failed$diagnostics[[1L]]$stage, "frontend"))

bad_file <- tempfile(fileext = ".do")
writeBin(c(charToRaw("display 1\n"), as.raw(0xff)), bad_file)
bad_encoding <- s2r_execute_file(session, bad_file)
writeBin(c(charToRaw("display 1\n"), as.raw(0L)), bad_file)
bad_nul <- s2r_execute_file(session, bad_file)
unlink(bad_file)
stopifnot(
  identical(bad_encoding$diagnostics[[1L]]$reason, "invalid_script_encoding"),
  identical(bad_nul$diagnostics[[1L]]$reason, "script_contains_nul"),
  identical(bad_nul$diagnostics[[1L]]$stage, "frontend"),
  !length(bad_encoding$log), !length(bad_nul$log)
)

continued <- s2r_execute(session, c("  probe if ///", "    x @ 2"), file = "continued.do")
stopifnot(
  !continued$ok, identical(continued$diagnostics[[1L]]$reason, "unexpected_expression_token"),
  continued$diagnostics[[1L]]$span$line == 2L,
  continued$diagnostics[[1L]]$span$column == 7L
)

s2r_register(session, "readoptions", function(session, call) {
  list(options = call$options, values = call$option_values)
}, options = c("flag", "keys"), select_rows = FALSE, option_arguments = "keys")

parsed_options <- s2r_execute(session, c(
  "readoptions, FLAG keys(KeyOne KeyTwo)",
  "capture readoptions, keys",
  "capture readoptions, flag(on)",
  "capture readoptions, keys(A) keys(B)",
  "capture readoptions, unknown(A)"
))
stopifnot(
  parsed_options$ok,
  identical(parsed_options$log[[1L]]$output,
            list(options = c("flag", "keys"), values = list(keys = "KeyOne KeyTwo"))),
  identical(vapply(parsed_options$diagnostics, `[[`, character(1), "reason"),
            c("invalid_option_argument", "invalid_option_argument",
              "duplicate_option", "unsupported_option"))
)
