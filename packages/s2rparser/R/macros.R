macro_value <- function(scope, name) {
    if (!nzchar(name)) return("")
    value <- if (is.environment(scope)) get0(name, envir = scope, inherits = FALSE) else
        if (name %in% names(scope)) scope[[name]]
    if (is.null(value)) "" else paste(as.character(value), collapse = " ")
}

s2r_macro_function <- function(text, locals = list(), globals = list(),
                               span = NULL, macros = list()) {
    text <- trimws(text)
    fail <- function(code, message, offset = 1L) {
        parse_failure(code, message, span, macros, phase = "macro")
    }
    lookup <- regmatches(text, regexec(
        "^(copy|strlen|ustrlen)[[:space:]]+(local|global)[[:space:]]+([A-Za-z_][A-Za-z0-9_]*|[0-9]+)$",
        text, perl = TRUE
    ))[[1L]]
    if (length(lookup)) {
        value <- macro_value(if (lookup[[3L]] == "local") locals else globals, lookup[[4L]])
        return(switch(lookup[[2L]], copy = value,
                      strlen = as.character(nchar(value, type = "bytes")),
                      ustrlen = as.character(nchar(value, type = "chars"))))
    }
    word <- regmatches(text, regexec(
        "^word[[:space:]]+(count|[0-9]+[[:space:]]+of)(?:[[:space:]]+(.*))?$",
        text, perl = TRUE
    ))[[1L]]
    if (!length(word)) {
        fail("unsupported_macro_function", "Use word count, word # of, copy, strlen, or ustrlen.")
    }
    value <- split_chars(word[[3L]])
    index <- 1L
    words <- character()
    while (index <= length(value)) {
        if (is_space(value[[index]])) {
            index <- index + 1L
            next
        }
        if (quote_step(value, index, 0L)$quote != 0L) {
            token <- read_string_token(value, index, fail)
            words <- c(words, token$value)
            index <- token$end + 1L
            if (index <= length(value) && !is_space(value[[index]])) {
                fail("invalid_macro_function", "Use whitespace after a quoted word.")
            }
        } else {
            end <- index + 1L
            while (end <= length(value) && !is_space(value[[end]])) end <- end + 1L
            words <- c(words, paste0(value[seq.int(index, end - 1L)], collapse = ""))
            index <- end
        }
    }
    if (word[[2L]] == "count") return(as.character(length(words)))
    position <- as.double(sub("[[:space:]]+of$", "", word[[2L]]))
    if (position >= 1L && position <= length(words)) words[[position]] else ""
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
        if (scope == "local" && startsWith(trimws(name), ":")) {
            span <- statement_span(statement, start, index)
            value <- s2r_macro_function(substring(trimws(name), 2L), locals, globals, span, events)
            events[[length(events) + 1L]] <<- list(scope = "function", name = ":",
                                                   span = span)
            return(list(text = value, next_offset = index + 1L))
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
