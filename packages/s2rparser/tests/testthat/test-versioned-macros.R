test_that("Stata 4 binds a unary sign before power", {
  modern <- s2r_parse_expression("-3^2", version = 19)
  legacy <- s2r_parse_expression("-3^2", version = 4)
  expect_identical(modern$type, "unary")
  expect_identical(modern$operand$op, "^")
  expect_identical(legacy$type, "binary")
  expect_identical(legacy$left$op, "-")
  expect_identical(s2r_parse_expression("(-3)^2")$type, "binary")
})

test_that("extended text macros retain quoting and scope", {
  values <- list(text = "\u6c34")
  expect_identical(s2r_macro_function('word count x "two words" y'), "3")
  expect_identical(s2r_macro_function('word 2 of x "two words" y'), "two words")
  expect_identical(s2r_macro_function("word 3 of x y"), "")
  expect_identical(s2r_macro_function("copy local text", locals = values), "水")
  expect_identical(s2r_macro_function("strlen local text", locals = values), "3")
  expect_identical(s2r_macro_function("ustrlen local text", locals = values), "1")
  input <- s2r_parse_script("display `: word count a b c'", "macros.do")[[1L]]
  expanded <- s2r_expand_macros(input)
  expect_identical(expanded$text, "display 3")
  expect_identical(expanded$macros[[1L]]$span$file, "macros.do")
})
