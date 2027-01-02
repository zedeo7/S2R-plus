command_markers <- function(text, fail, stop_at = NULL, raw = FALSE) {
    chars <- split_chars(text)
    quote <- 0L
    quote_start <- 1L
    delimiters <- character()
    opened_at <- integer()
    markers <- list()
    index <- 1L
    while (index <= length(chars)) {
        char <- chars[[index]]
        step <- quote_step(chars, index, quote)
        if (quote == 0L && step$quote != 0L) quote_start <- index
        if (!raw && quote == 0L && step$quote == 0L) {
            if (char %in% c("(", "[")) {
                delimiters <- c(delimiters, if (char == "(") ")" else "]")
                opened_at <- c(opened_at, index)
            } else if (char %in% c(")", "]")) {
                depth <- length(delimiters)
                if (!depth || delimiters[[depth]] != char) {
                    fail("unmatched_delimiter", "Unexpected closing delimiter.", index)
                }
                delimiters <- delimiters[-depth]
                opened_at <- opened_at[-depth]
            } else if (!length(delimiters)) {
                kind <- NULL
                if (char %in% c(",", ":")) kind <- char
                if (char == "i" && (index == 1L || is_space(chars[[index - 1L]]))) {
                    word <- paste0(char, at_offset(chars, index + 1L))
                    after <- at_offset(chars, index + 2L)
                    if (word %in% c("if", "in") && (is_space(after) || !nzchar(after))) kind <- word
                }
                if (!is.null(kind)) {
                    markers[[length(markers) + 1L]] <- list(kind = kind, offset = index)
                    if (identical(kind, stop_at)) break
                }
            }
        }
        quote <- step$quote
        index <- index + step$width
    }
    if (quote != 0L) fail("unterminated_string", "Close the string delimiter.", quote_start)
    if (length(delimiters)) {
        fail("unmatched_delimiter", "Close the parenthesis or bracket.", opened_at[[length(opened_at)]])
    }
    markers
}

s2r_parse_command <- function(expanded) {
    if (is.character(expanded)) expanded <- list(text = expanded)
    original <- expanded$text
    stopifnot(is.character(original), length(original) == 1L, !is.na(original))
    macros <- expanded$macros
    if (is.null(macros)) macros <- list()
    prefixes <- character()
    by <- NULL
    by_sort <- FALSE
    version <- NULL
    left <- sub("^[[:space:]]*", "", original)
    origin <- nchar(original) - nchar(left) + 1L

    fail <- function(code, message, offset = 1L) {
        position <- origin + offset - 1L
        parse_failure(code, message, statement_span(expanded, position, position),
                      macros = macros, prefixes = prefixes)
    }
    advance <- function(width) {
        tail <- substring(left, width + 1L)
        left <<- sub("^[[:space:]]*", "", tail)
        origin <<- origin + width + nchar(tail) - nchar(left)
    }
    find_word <- function(text) {
        regmatches(text, regexpr("^[A-Za-z_][A-Za-z_0-9]*", text))
    }
    fragment <- function(start, end) {
        part <- substr(left, start, end)
        part_left <- sub("^[[:space:]]*", "", part)
        text <- trimws(part_left)
        if (!nzchar(text)) return(list(text = ""))
        first <- origin + start - 1L + nchar(part) - nchar(part_left)
        last <- first + nchar(text) - 1L
        positions <- if (!is.null(expanded$positions)) {
            expanded$positions[seq.int(first, last), , drop = FALSE]
        }
        list(text = text, span = statement_span(expanded, first, last), positions = positions)
    }

    if (!nzchar(left)) return(NULL)
    repeat {
        word <- find_word(left)
        if (!length(word)) fail("invalid_command", "Expected a command name.")
        rest <- substring(left, nchar(word) + 1L)
        if (nzchar(rest) && !is_space(substr(rest, 1L, 1L)) &&
            !substr(rest, 1L, 1L) %in% c(":", ",")) {
            fail("invalid_command", "Expected whitespace or command punctuation after the command name.")
        }
        if (word %in% c("capture", "cap", "quietly", "qui")) {
            canonical <- if (word %in% c("capture", "cap")) "capture" else "quietly"
            prefixes <- c(prefixes, canonical)
            advance(nchar(word))
        } else if (word %in% c("by", "bys", "bysort")) {
            markers <- command_markers(rest, function(code, message, offset)
                fail(code, message, nchar(word) + offset), stop_at = ":")
            colons <- Filter(function(token) token$kind == ":", markers)
            if (!length(colons)) fail("missing_by_command", "Separate the by prefix from its command with a colon.")
            if (!is.null(by)) fail("duplicate_by_prefix", "Use one by or bysort prefix per command.")
            colon <- colons[[1L]]$offset
            by <- trimws(substr(rest, 1L, colon - 1L))
            by_sort <- word != "by" || grepl(",[[:space:]]*sort$", by)
            by <- trimws(sub(",[[:space:]]*sort$", "", by))
            if (!nzchar(by)) fail("missing_by_variables", "Supply grouping variables after the by prefix.")
            advance(nchar(word) + colon)
        } else if (word == "version" && grepl("^[[:space:]]+[^:]*:", rest)) {
            match <- regmatches(rest, regexpr("^[[:space:]]+[0-9]+(\\.[0-9]+)?[[:space:]]*:", rest))
            if (!length(match)) fail("invalid_version_prefix", "Supply a numeric version before the colon.")
            if (!is.null(version)) fail("duplicate_version_prefix", "Use one version prefix per command.")
            version <- as.numeric(trimws(sub(":$", "", match)))
            if (!is.finite(version) || version <= 0) {
                fail("invalid_version_prefix", "Supply a positive, finite version before the colon.")
            }
            advance(nchar(word) + nchar(match))
        } else {
            break
        }
    }

    advance(nchar(word))
    args_end <- nchar(left)
    condition <- NULL
    in_text <- NULL
    options <- ""
    raw <- word %in% c("local", "global", "if", "else", "while", "foreach", "forvalues",
                      "args", "syntax", "return", "ereturn")
    markers <- command_markers(left, fail, raw = raw)
    if (!raw) {
        sections <- Filter(function(token) token$kind %in% c("if", "in", ","), markers)
        if (length(sections)) {
            args_end <- sections[[1L]]$offset - 1L
        }
        for (slot in seq_along(sections)) {
            token <- sections[[slot]]
            if (token$kind == ",") {
                options <- trimws(substring(left, token$offset + 1L))
                break
            }
            end <- if (slot < length(sections)) sections[[slot + 1L]]$offset - 1L else nchar(left)
            content <- fragment(token$offset + 2L, end)
            if (!nzchar(content$text)) {
                fail("missing_qualifier_value", paste("Supply a value after", token$kind), token$offset)
            }
            if (token$kind == "if" && is.null(condition)) {
                condition <- content
            } else if (token$kind == "in" && is.null(in_text)) {
                in_text <- content$text
            } else {
                fail("duplicate_qualifier", "Use at most one if qualifier and one in qualifier.",
                     token$offset)
            }
        }
    }
    args <- fragment(1L, args_end)
    list(name = word, args = args$text, raw_arguments = left, arguments_span = args$span,
         arguments_positions = args$positions, if_text = condition$text,
         if_span = condition$span, if_positions = condition$positions, in_text = in_text,
         options = options, prefixes = prefixes, by = by, by_sort = by_sort,
         version = version, span = expanded$span, macros = macros)
}
