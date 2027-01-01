macro_value <- function(scope, name) {
    if (!nzchar(name)) return("")
    value <- if (is.environment(scope)) get0(name, envir = scope, inherits = FALSE) else
        if (name %in% names(scope)) scope[[name]]
    if (is.null(value)) "" else paste(as.character(value), collapse = " ")
}

s2r_expand_macros <- function(statement, locals = list(), globals = list()) {
    chars <- split_chars(statement$text)
    fragments <- character(length(chars))
    origins <- seq_along(chars)
    events <- list()

    record_reference <- function(scope, name, start, end) {
        value <- macro_value(if (scope == "local") locals else globals, name)
        events[[length(events) + 1L]] <<- list(
            scope = scope, name = name, span = statement_span(statement, start, end))
        list(text = value, next_offset = end + 1L)
    }

    macro_error <- function(code, message, start, end) {
        parse_failure(code, message, statement_span(statement, start, end), events,
                      phase = "macro")
    }

    reference <- function(start, depth = 1L) {
        if (depth > 64L) {
            macro_error("macro_nesting_limit", "Use fewer nested macro references.", start, start)
        }
        scope <- if (chars[[start]] == "`") "local" else "global"
        opener <- at_offset(chars, start + 1L)
        if (scope == "local" && opener == '"') {
            return(list(text = '`"', next_offset = start + 2L))
        }
        if (scope == "global" && opener != "{") {
            rest <- substring(statement$text, start + 1L)
            name <- regmatches(rest, regexpr("^[A-Za-z_][A-Za-z0-9_]*", rest))
            if (!length(name)) return(list(text = "$", next_offset = start + 1L))
            return(record_reference(scope, name, start, start + nchar(name)))
        }

        end_char <- if (scope == "local") "'" else "}"
        index <- start + if (scope == "local") 1L else 2L
        name <- character()
        while (index <= length(chars) && chars[[index]] != end_char) {
            if (chars[[index]] %in% c("`", "$")) {
                nested <- reference(index, depth + 1L)
                name <- c(name, nested$text)
                index <- nested$next_offset
            } else {
                name <- c(name, chars[[index]])
                index <- index + 1L
            }
        }
        if (index > length(chars)) {
            macro_error("unterminated_macro", "Close the macro reference.", start, index - 1L)
        }
        name <- paste0(name, collapse = "")
        if (startsWith(trimws(name), ":")) {
            macro_error("unsupported_macro_function", "Inline extended macro functions are outside the parser subset.",
                        start, index)
        }
        if (!grepl("^([A-Za-z_][A-Za-z0-9_]*|[0-9]+)?$", name)) {
            macro_error("invalid_macro_name", "Use a named or positional macro reference.", start, index)
        }
        record_reference(scope, name, start, index)
    }

    index <- 1L
    while (index <= length(chars)) {
        char <- chars[[index]]
        next_char <- at_offset(chars, index + 1L)
        if (char == "\\" && next_char %in% c("`", "$", "\\")) {
            fragments[[index]] <- next_char
            index <- index + 2L
        } else if (char %in% c("`", "$")) {
            token <- reference(index)
            fragments[[index]] <- token$text
            index <- token$next_offset
        } else {
            fragments[[index]] <- char
            index <- index + 1L
        }
    }
    text <- paste0(fragments, collapse = "")
    positions <- statement$positions
    if (!is.null(positions)) {
        positions <- positions[rep(origins, nchar(fragments, type = "chars")), , drop = FALSE]
    }
    list(text = text, span = statement$span, macros = events, positions = positions)
}
