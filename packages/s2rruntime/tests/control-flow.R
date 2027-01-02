library(s2rruntime)

session <- s2r_session()
session$data <- s2rdta::s2r_data(data.frame(x = c(1, 99), y = c(2, -1)))
execute <- function(lines, ...) s2r_execute(session, lines, file = "control.do", ...)
display_values <- function(result) {
  values <- Filter(function(entry) identical(entry$name, "display") && !entry$quiet, result$log)
  unlist(lapply(values, "[[", "output"), use.names = FALSE)
}

branches <- execute(c(
  "if x == 99 {",
  "  invalid_command",
  "}",
  "else if x == 1 {",
  "  if 0 {",
  "    invalid_command",
  "  }",
  "  else {",
  "    display x + y",
  "  }",
  "}",
  "else {",
  "  invalid_command",
  "}"
))
stopifnot(branches$ok, identical(display_values(branches), 3), !length(branches$diagnostics))

loops <- execute(c(
  "local n 2",
  "forvalues i = 1/`n' {",
  "  display `i'",
  "  local n 100",
  "}",
  "forvalues i = 8(-3)1 {",
  "  display `i'",
  "}",
  "forvalues i = 3 2 to 1 {",
  "  display `i'",
  "}",
  "forvalues i = 2/1 {",
  "  invalid_command",
  "}",
  "local k 0",
  "while `k' < 2 {",
  "  local k = `k' + 1",
  "  display `k' * 10",
  "}"
))
stopifnot(loops$ok, identical(display_values(loops), c(1, 2, 8, 5, 2, 3, 2, 1, 10, 20)))

foreach <- execute(c(
  "foreach name in \"two words\" three {",
  "  display \"`name'\"",
  "}",
  "local values 4 7",
  "global data_names x y",
  "foreach value of local values {",
  "  display `value'",
  "}",
  "foreach name of global data_names {",
  "  display `name'",
  "}",
  "foreach name of varlist x y {",
  "  display `name' * 10",
  "}",
  "foreach value of numlist 5 8/9 {",
  "  display `value'",
  "}",
  "foreach name of local empty_macro {",
  "  invalid_command",
  "}"
))
stopifnot(foreach$ok, identical(display_values(foreach),
                              c("two words", "three", "4", "7", "1", "2", "10", "20", "5", "8", "9")))

failures <- execute(c(
  "capture if 1 {",
  "  unsupported_leaf",
  "  display 999",
  "}",
  "display _rc",
  "quietly if 1 {",
  "  display 999",
  "}",
  "capture foreach name of varlist unknown {",
  "  display 999",
  "}",
  "display _rc",
  "if 1 {",
  "  unsupported_leaf",
  "  display 999",
  "}",
  "display 8"
), stop_on_error = FALSE)
stopifnot(
  !failures$ok, failures$rc == 199L, identical(display_values(failures), c(199, 111, 8)),
  identical(vapply(failures$diagnostics, `[[`, logical(1), "captured"), c(TRUE, TRUE, FALSE)),
  failures$diagnostics[[1L]]$span$line == 2L, failures$diagnostics[[3L]]$span$line == 14L
)

bad_layout <- execute(c("display 8", "while 1 {", "display 9"))
stopifnot(!bad_layout$ok, !length(bad_layout$log),
          identical(bad_layout$diagnostics[[1L]]$reason, "unclosed_block"),
          bad_layout$diagnostics[[1L]]$span$line == 2L)

budget <- execute(c("capture while 1 {", "}", "display 5"), stop_on_error = FALSE)
stopifnot(!budget$ok, !length(display_values(budget)),
          identical(budget$diagnostics[[1L]]$reason, "execution_step_limit"),
          !budget$diagnostics[[1L]]$captured)

programs <- execute(c(
  "local secret 9",
  "program define inner, rclass",
  "  args a b",
  "  return scalar total = `a' + `b'",
  "  return local text \"two words\"",
  "end",
  "program define compute, rclass",
  "  syntax varname(numeric) [if] [in] [, scale(real 2)]",
  "  inner `varlist' `scale'",
  "  return scalar answer = r(total)",
  "  return local qualifiers \"`if' `in'\"",
  "  return local local_value \"`secret'\"",
  "  local secret 100",
  "end",
  "compute x if x >= 1 in 1/2, scale(4)",
  "display `secret'",
  "display r(answer)",
  "capture compute x, scale(no)",
  "display _rc",
  "program define estimates, eclass",
  "  ereturn post",
  "  ereturn scalar N = 2",
  "  ereturn local cmd \"estimates\"",
  "end",
  "estimates"
))
stopifnot(
  programs$ok, identical(display_values(programs), c(9, 5, 198)),
  identical(programs$r$answer, 5), identical(programs$r$qualifiers, "if x >= 1 in 1/2"),
  identical(programs$r$local_value, ""), identical(programs$e, list(N = 2, cmd = "estimates")),
  identical(programs$diagnostics[[1L]]$reason, "invalid_program_option"),
  isTRUE(programs$diagnostics[[1L]]$captured)
)

persisted <- execute(c("compute y", "display r(answer)",
                      "program drop compute", "capture compute y", "display _rc"))
stopifnot(persisted$ok, identical(display_values(persisted), c(4, 199)))

settings <- execute(c("set level 90.50", "capture set level 90.501", "display _rc"))
stopifnot(settings$ok, identical(settings$settings$level, 90.5),
          identical(display_values(settings), 198))
stopifnot(is.null(s2r_session()$output_dir),
          identical(s2r_session(output_dir = tempdir())$output_dir,
                    normalizePath(tempdir(), winslash = "/", mustWork = TRUE)))
