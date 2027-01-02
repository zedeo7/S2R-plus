# Ordering follows the operator table in the Stata User's Guide. Unary minus
# binds between multiplication and power; logical negation binds above power.
binary_precedence <- c("|" = 1L, "&" = 2L, "==" = 3L, ">=" = 4L, "<=" = 5L,
                       "<" = 6L, ">" = 7L, "!=" = 8L, "+" = 9L, "-" = 10L,
                       "*" = 11L, "/" = 12L, "^" = 14L)

read_string_token <- function(chars, index, fail) {
    start <- index
    opening <- quote_step(chars, index, 0L)
    index <- index + opening$width
    first <- index
    quote <- opening$quote
    while (index <= length(chars)) {
        step <- quote_step(chars, index, quote)
        if (step$quote == 0L) {
            value <- if (first == index) "" else paste0(chars[seq.int(first, index - 1L)], collapse = "")
            return(list(kind = "literal", value = value, start = start, end = index + step$width - 1L))
        }
        quote <- step$quote
        index <- index + step$width
    }
    fail("unterminated_string", "Close the string delimiter.", start)
}

lex_expression <- function(text, fail) {
    chars <- split_chars(text)
    tokens <- vector("list", length(chars) + 1L)
    count <- 0L
    index <- 1L
    while (index <= length(chars)) {
        char <- chars[[index]]
        next_char <- at_offset(chars, index + 1L)
        if (is_space(char)) {
            index <- index + 1L
            next
        }
        if (char == '"' || (char == "`" && next_char == '"')) {
            token <- read_string_token(chars, index, fail)
        } else if (grepl("^[A-Za-z_]$", char)) {
            tail <- substring(text, index)
            word <- regmatches(tail, regexpr("^[A-Za-z_][A-Za-z_0-9]*", tail))
            token <- list(kind = "identifier", value = word, start = index, end = index + nchar(word) - 1L)
        } else if (char == "." && !grepl("^[0-9]$", next_char)) {
            tag <- if (grepl("^[a-z]$", next_char)) next_char else ""
            token <- list(kind = "missing", value = tag, start = index, end = index + nchar(tag))
        } else if (grepl("^[0-9.]$", char)) {
            tail <- substring(text, index)
            pattern <- "^(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?"
            number <- regmatches(tail, regexpr(pattern, tail, perl = TRUE))
            value <- as.numeric(number)
            if (!is.finite(value)) fail("numeric_literal_overflow", "Use a finite numeric literal.", index)
            token <- list(kind = "literal", value = value, start = index, end = index + nchar(number) - 1L)
        } else if (char %in% c("(", ")", "[", "]", ",")) {
            token <- list(kind = char, value = char, start = index, end = index)
        } else {
            pair <- paste0(char, next_char)
            operator <- if (pair %in% c("!=", "~=", "<=", ">=", "==")) pair else char
            canonical <- switch(operator, "~" = "!", "~=" = "!=", operator)
            if (!canonical %in% c(names(binary_precedence), "!")) {
                fail("unexpected_expression_token", paste("Unexpected expression token:", char), index)
            }
            token <- list(kind = "operator", value = canonical, start = index,
                          end = index + nchar(operator) - 1L)
        }
        count <- count + 1L
        tokens[[count]] <- token
        index <- token$end + 1L
    }
    tokens[[count + 1L]] <- list(kind = "eof", value = "", start = index, end = index)
    tokens[seq_len(count + 1L)]
}

s2r_parse_expression <- function(text, span = NULL, macros = list(), positions = NULL,
                                 version = 19) {
    stopifnot(is.character(text), length(text) == 1L, !is.na(text))
    fail <- function(code, message, offset) {
        position <- statement_span(list(span = span, positions = positions), offset, offset)
        parse_failure(code, message, position, macros = macros)
    }
    tokens <- lex_expression(text, fail)
    index <- 1L
    peek <- function() tokens[[index]]
    consume <- function() {
        token <- peek()
        index <<- index + 1L
        token
    }
    expect <- function(kind) {
        token <- peek()
        if (token$kind != kind) {
            fail("expected_expression_token", paste("Expected", shQuote(kind), "in expression."), token$start)
        }
        consume()
        invisible(NULL)
    }

    read_primary <- function(depth) {
        token <- consume()
        if (token$kind == "literal") return(list(type = "literal", value = token$value))
        if (token$kind == "missing") return(list(type = "missing", tag = token$value))
        if (token$kind == "identifier") {
            if (token$value %in% c("_b", "_coef") && peek()$kind == "[") {
                consume()
                coefficient <- peek()
                expect("identifier")
                expect("]")
                return(list(type = "coefficient", name = coefficient$value))
            }
            if (peek()$kind != "(") return(list(type = "variable", name = token$value))
            consume()
            args <- list()
            if (peek()$kind != ")") {
                repeat {
                    args[[length(args) + 1L]] <- read_binary(1L, depth + 1L)
                    if (peek()$kind != ",") break
                    consume()
                }
            }
            expect(")")
            return(list(type = "call", name = token$value, args = args))
        }
        if (token$kind == "(") {
            expression <- read_binary(1L, depth + 1L)
            expect(")")
            return(expression)
        }
        if (token$kind == "operator" && token$value %in% c("!", "-", "+")) {
            minimum <- if (token$value == "!" || version <= 4) 15L else 13L
            operand <- read_binary(minimum, depth + 1L)
            return(list(type = "unary", op = token$value, operand = operand))
        }
        fail("expected_expression", "Expected an expression operand.", token$start)
    }

    read_binary <- function(minimum, depth) {
        if (depth > 128L) {
            fail("expression_nesting_limit", "Use an expression with fewer nested operations.", peek()$start)
        }
        left <- read_primary(depth)
        repeat {
            token <- peek()
            operator <- token$value
            if (token$kind != "operator" || !operator %in% names(binary_precedence) ||
                binary_precedence[[operator]] < minimum) break
            consume()
            next_minimum <- binary_precedence[[operator]] + if (operator == "^") 0L else 1L
            right <- read_binary(next_minimum, depth + 1L)
            left <- list(type = "binary", op = operator, left = left, right = right)
        }
        left
    }

    tree <- read_binary(1L, 1L)
    if (peek()$kind != "eof") {
        fail("trailing_expression_tokens", "Unexpected text after the expression.", peek()$start)
    }
    tree$span <- span
    tree$macros <- macros
    tree
}
