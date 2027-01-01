# Positions are one-based and inclusive, measured in source characters.
source_span <- function(file, start_line, start_column, end_line = start_line,
                        end_column = start_column) {
    list(file = file, line = as.integer(start_line), column = as.integer(start_column),
         end_line = as.integer(end_line), end_column = as.integer(end_column))
}

parse_failure <- function(code, message, span = NULL, macros = list(),
                          phase = "parse", prefixes = character()) {
    stop(structure(list(message = message, call = NULL, code = code,
                        phase = phase, span = span, macros = macros,
                        prefixes = prefixes),
                   class = c("s2r_parse_error", "error", "condition")))
}

split_chars <- function(text) strsplit(text, "", fixed = TRUE)[[1L]]

at_offset <- function(chars, offset) {
    if (offset <= length(chars)) chars[[offset]] else ""
}

is_space <- function(char) nzchar(char) && grepl("^[[:space:]]$", char)

# A plain quote can occur inside a compound quote. Only the paired `" and "'
# delimiters change compound quote depth.
quote_step <- function(chars, offset, quote) {
    char <- chars[[offset]]
    next_char <- at_offset(chars, offset + 1L)
    if (quote >= 0L && char == "`" && next_char == '"') {
        return(list(quote = quote + 1L, width = 2L))
    }
    if (quote > 0L && char == '"' && next_char == "'") {
        return(list(quote = quote - 1L, width = 2L))
    }
    if (quote <= 0L && char == '"') {
        return(list(quote = if (quote == 0L) -1L else 0L, width = 1L))
    }
    list(quote = quote, width = 1L)
}

s2r_parse_script <- function(lines, file = "<text>") {
    stopifnot(is.character(lines), !anyNA(lines), is.character(file),
              length(file) == 1L, !is.na(file))
    if (length(lines) == 1L && grepl("\n", lines, fixed = TRUE)) {
        lines <- strsplit(lines, "\r?\n")[[1L]]
    }
    lines <- sub("\r$", "", lines)
    if (length(lines)) lines[[1L]] <- sub("^\ufeff", "", lines[[1L]])

    statements <- list()
    chunks <- list()
    delimiter <- "cr"
    block <- NULL
    quote <- 0L
    continued <- FALSE

    add_chunk <- function(chars, line, columns) {
        if (length(chars)) chunks[[length(chunks) + 1L]] <<- list(
            chars = chars, lines = rep.int(line, length(chars)), columns = columns)
    }

    flush <- function() {
        if (!length(chunks)) return(invisible(NULL))
        chars <- unlist(lapply(chunks, `[[`, "chars"), use.names = FALSE)
        line_numbers <- unlist(lapply(chunks, `[[`, "lines"), use.names = FALSE)
        columns <- unlist(lapply(chunks, `[[`, "columns"), use.names = FALSE)
        chunks <<- list()
        nonspace <- which(!grepl("^[[:space:]]$", chars))
        if (!length(nonspace)) return(invisible(NULL))
        start <- nonspace[[1L]]
        end <- nonspace[[length(nonspace)]]
        part <- seq.int(start, end)
        statements[[length(statements) + 1L]] <<- list(
            text = paste0(chars[part], collapse = ""),
            span = source_span(file, line_numbers[[start]], columns[[start]],
                               line_numbers[[end]], columns[[end]]),
            positions = cbind(line = line_numbers[part], column = columns[part]))
        invisible(NULL)
    }

    for (line in seq_along(lines)) {
        raw_line <- lines[[line]]
        if (is.null(block) && quote == 0L && !continued) {
            if (grepl("^[[:space:]]*\\*", raw_line)) next
            if (grepl("^[[:space:]]*#delimit([[:space:]]|$)", raw_line)) {
                directive <- trimws(sub("[[:space:]]+//.*$", "", raw_line))
                if (length(chunks) || !grepl("^#delimit[[:space:]]+(cr|;)$", directive)) {
                    parse_failure("invalid_delimiter", "Use #delimit cr or #delimit ; between commands.",
                                  source_span(file, line, 1L), phase = "frontend")
                }
                delimiter <- sub("^#delimit[[:space:]]+", "", directive)
                next
            }
        }

        chars <- split_chars(raw_line)
        output <- chars
        continued <- FALSE
        index <- 1L
        start <- 1L
        while (index <= length(chars)) {
            char <- chars[[index]]
            next_char <- at_offset(chars, index + 1L)
            if (!is.null(block)) {
                output[[index]] <- " "
                if (char == "*" && next_char == "/") {
                    output[[index + 1L]] <- " "
                    block <- NULL
                    index <- index + 1L
                }
            } else if (char == "\\" && next_char %in% c("`", "$", "\\")) {
                index <- index + 1L
            } else if (quote == 0L && char == "/" && next_char == "*") {
                block <- source_span(file, line, index)
                output[index + 0:1] <- " "
                index <- index + 1L
            } else if (quote == 0L && char == "/" && next_char == "/" &&
                       (index == 1L || is_space(chars[[index - 1L]]))) {
                continued <- at_offset(chars, index + 2L) == "/"
                break
            } else if (quote == 0L && char == ";" && delimiter == ";") {
                if (start < index) {
                    part <- seq.int(start, index - 1L)
                    add_chunk(output[part], line, part)
                }
                flush()
                start <- index + 1L
            } else {
                step <- quote_step(chars, index, quote)
                quote <- step$quote
                index <- index + step$width - 1L
            }
            index <- index + 1L
        }
        if (start < index) {
            part <- seq.int(start, index - 1L)
            if (length(chunks) || any(!grepl("^[[:space:]]$", output[part]))) {
                add_chunk(output[part], line, part)
            }
        }
        if (delimiter == "cr" && is.null(block) && !continued) {
            flush()
            quote <- 0L
        } else if (length(chunks)) {
            add_chunk(" ", line, length(chars) + 1L)
        }
    }
    if (!is.null(block)) {
        parse_failure("unterminated_comment", "Close the block comment with */.",
                      block, phase = "frontend")
    }
    if (continued || length(chunks)) {
        parse_failure(if (continued) "unterminated_continuation" else "missing_delimiter",
                      if (continued) "Supply a source line after the continuation." else
                          "End the last command with a semicolon.",
                      source_span(file, length(lines), nchar(lines[[length(lines)]]) + 1L),
                      phase = "frontend")
    }
    statements
}

statement_span <- function(statement, start, end) {
    positions <- statement$positions
    span <- statement$span
    if (is.null(positions) || !nrow(positions) || is.null(span)) return(span)
    start <- min(max(1L, start), nrow(positions))
    end <- min(max(start, end), nrow(positions))
    source_span(span$file, positions[start, "line"], positions[start, "column"],
                positions[end, "line"], positions[end, "column"])
}
