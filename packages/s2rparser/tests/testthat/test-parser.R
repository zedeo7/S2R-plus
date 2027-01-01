test_that("logical statements preserve coordinates across comments and continuations", {
    script <- s2r_parse_script(c(
        "* synthetic test", '  use "local // name.dta", clear // comment',
        "generate x = 1 /// comment", "   + /* ignore", "this */ 2",
        "summarize x"), "analysis.do")
    expect_length(script, 3L)
    expect_identical(script[[1L]]$text, 'use "local // name.dta", clear')
    expect_equal(script[[1L]]$span, list(file = "analysis.do", line = 2L,
                                       column = 3L, end_line = 2L, end_column = 32L))
    expect_match(script[[2L]]$text, "^generate x = 1 +\\+ +2$")
    expect_equal(script[[2L]]$span$end_line, 5L)
    expect_equal(script[[2L]]$span$end_column, 9L)
    expect_equal(script[[3L]]$span$line, 6L)
})

test_that("semicolon delimiters preserve quoted punctuation and trailing comments", {
    script <- s2r_parse_script(paste(
        "#delimit ;", "local value `\"a; b\"'; summarize",
        "x; // comment", "#delimit cr", "local other test", sep = "\n"))
    expect_equal(vapply(script, `[[`, "", "text"),
                 c("local value `\"a; b\"'", "summarize x", "local other test"))
    error <- tryCatch(s2r_parse_script(c("#delimit ;", "summarize x")), s2r_parse_error = identity)
    expect_identical(error$code, "missing_delimiter")
    expect_identical(error$phase, "frontend")
})

test_that("macros resolve in supplied scopes and retain source spans", {
    statement <- s2r_parse_script(c("* ignored", ' generate x = ``key\'\' + ${offset} + `$macro\''))[[1L]]
    value <- s2r_expand_macros(statement, list(key = "factor", factor = 3, term = 2),
                              c(offset = "4", macro = "term"))
    expect_identical(value$text, "generate x = 3 + 4 + 2")
    expect_identical(vapply(value$macros, `[[`, "", "name"), c("key", "factor", "offset", "macro", "term"))
    expect_equal(value$macros[[1L]]$span[c("line", "column")], list(line = 2L, column = 16L))
    escaped <- s2r_parse_script('local x "\\$value / `missing\'"')[[1L]]
    expect_identical(s2r_expand_macros(escaped, globals = c(value = "9"))$text, 'local x "$value / "')
})

test_that("command syntax separates grouping, qualifiers and options", {
    cmd <- s2r_parse_command('cap version 19: by grp, sort: qui regress y x in 1/4 if inrange(x, 1, 5), level(90)')
    expect_identical(cmd$name, "regress")
    expect_identical(cmd$args, "y x")
    expect_identical(cmd$by, "grp")
    expect_true(cmd$by_sort)
    expect_equal(cmd$version, 19)
    expect_identical(cmd$prefixes, c("capture", "quietly"))
    expect_identical(cmd$if_text, "inrange(x, 1, 5)")
    expect_identical(cmd$in_text, "1/4")
    expect_identical(cmd$options, "level(90)")
    expect_identical(s2r_parse_command("local cmd if x>1, value")$args, "cmd if x>1, value")
    expect_identical(s2r_parse_command("local partial inrange(")$args, "partial inrange(")
    expect_identical(s2r_parse_command('use "here if a,in.dta", clear')$args, '"here if a,in.dta"')
    error <- tryCatch(s2r_parse_command("by grp: capture generate x = (1"), s2r_parse_error = identity)
    expect_identical(error$code, "unmatched_delimiter")
    expect_identical(error$prefixes, "capture")
})

test_that("command errors locate malformed syntax on physical source lines", {
    statement <- s2r_parse_script(c("* ignored", "  capture generate y = ///", "  (1 + ///", "    2"),
                                  "broken.do")[[1L]]
    error <- tryCatch(s2r_parse_command(s2r_expand_macros(statement)), s2r_parse_error = identity)
    expect_identical(error$code, "unmatched_delimiter")
    expect_identical(error$span, list(file = "broken.do", line = 3L, column = 3L,
                                     end_line = 3L, end_column = 3L))
    expect_identical(error$prefixes, "capture")
    error <- tryCatch(s2r_parse_command('capture local x "bad'), s2r_parse_error = identity)
    expect_identical(error$code, "unterminated_string")
    expect_identical(error$prefixes, "capture")
    error <- tryCatch(s2r_parse_command('generate y = 1 if x > 2 if x > 3'), s2r_parse_error = identity)
    expect_identical(error$code, "duplicate_qualifier")
    expect_length(error$prefixes, 0L)
})

test_that("expression diagnostics can point inside a continued qualifier", {
    statement <- s2r_parse_script(c("summarize x if 1 ///", "   + @"), "error.do")[[1L]]
    cmd <- s2r_parse_command(s2r_expand_macros(statement))
    error <- tryCatch(s2r_parse_expression(cmd$if_text, cmd$if_span,
                                           cmd$macros, cmd$if_positions),
                      s2r_parse_error = identity)
    expect_identical(error$code, "unexpected_expression_token")
    expect_identical(error$span, list(file = "error.do", line = 2L, column = 6L,
                                     end_line = 2L, end_column = 6L))
})

test_that("expressions represent operator precedence and missing tags explicitly", {
    expr <- s2r_parse_expression('!x ^ -2 | 1 + inrange(.a, -2, .) ~= "text"')
    expect_identical(expr$op, "|")
    expect_identical(expr$left$op, "^")
    expect_identical(expr$left$left$op, "!")
    expect_identical(expr$left$right$op, "-")
    expect_identical(expr$right$op, "!=")
    call <- expr$right$left$right
    expect_identical(call$name, "inrange")
    expect_identical(call$args[[1L]], list(type = "missing", tag = "a"))
    expect_identical(call$args[[3L]], list(type = "missing", tag = ""))
    expect_equal(s2r_parse_expression(".5e2")$value, 50)
    expect_identical(s2r_parse_expression('`"x "quote""\'')$value, 'x "quote"')
    expect_error(s2r_parse_expression("x = 1"), class = "s2r_parse_error")
    expect_error(s2r_parse_expression("inrange(x, )"), class = "s2r_parse_error")
})

test_that("R-only expressions are rejected without interpreting source as R", {
    expect_error(s2r_parse_expression("base::sum(1, 2)"), class = "s2r_parse_error")
    expect_error(s2r_parse_expression("{sum(c(1, 2)); 3}"), class = "s2r_parse_error")
    expect_error(s2r_parse_expression("(function(x) x)(1)"), class = "s2r_parse_error")
})
