output_handle <- function(registry, name) {
  handle <- registry[[name]]
  if (is.null(handle)) {
    s2r_abort("output_handle_not_found", sprintf("Output handle '%s' is not open.", name),
              rc = 111L, dependency = "file", suggestion = "Open the handle before writing or closing it.")
  }
  handle
}

new_output_handle <- function(registry, name, session, filename, extension, replace) {
  if (!is_variable_name(name) || name == "_all") {
    s2r_abort("invalid_output_handle", "Expected one ordinary output handle name.",
              dependency = "file", suggestion = "Use a plain name for the handle.")
  }
  if (!is.null(registry[[name]])) {
    s2r_abort("output_handle_already_open", sprintf("Handle '%s' is already open.", name),
              dependency = "file", suggestion = "Close that handle or choose a different name.")
  }
  path <- authorized_output_path(session, filename, extension)
  if (!replace && file.exists(path)) {
    s2r_abort("output_already_exists", "The output file already exists.", rc = 602L,
              dependency = "file", suggestion = "Choose a new filename or explicitly request replace.")
  }
  list(filename = filename, replace = replace, pieces = list())
}

output_expression_end <- function(characters, start) {
  depth <- 0L
  quoted <- FALSE
  for (index in seq.int(start, length(characters))) {
    character <- characters[[index]]
    if (character == '"') {
      quoted <- !quoted
    } else if (!quoted && character == "(") {
      depth <- depth + 1L
    } else if (!quoted && character == ")") {
      depth <- depth - 1L
      if (depth == 0L) return(index)
    }
  }
  s2r_abort("invalid_output_expression", "An output expression has no closing parenthesis.",
            suggestion = "Put one balanced expression in each pair of parentheses.")
}

output_arguments <- function(text, start) {
  characters <- strsplit(text, "", fixed = TRUE)[[1L]]
  length_text <- length(characters)
  tokens <- list()
  index <- as.integer(start)
  while (index <= length_text) {
    character <- characters[[index]]
    if (grepl("^[[:space:]]$", character)) {
      index <- index + 1L
      next
    }
    if (character == "(") {
      end <- output_expression_end(characters, index)
      positions <- if (end > index + 1L) seq.int(index + 1L, end - 1L) else integer()
      token <- list(type = "expression", text = substr(text, index + 1L, end - 1L),
                    positions = positions)
    } else if (character == '"') {
      closing <- match('"', characters[seq.int(index + 1L, length.out = length_text - index)])
      if (is.na(closing)) {
        s2r_abort("invalid_output_text", "A text value has no closing double quote.",
                  suggestion = "Enclose text in plain double quotes.")
      }
      end <- index + closing
      token <- list(type = "text", text = substr(text, index + 1L, end - 1L))
    } else {
      word <- regmatches(substring(text, index),
                         regexpr("^[^[:space:]()\"]+", substring(text, index)))
      if (!length(word)) {
        s2r_abort("invalid_output_arguments", "Unexpected token in the output values.",
                  suggestion = "Use a quoted string or one scalar expression per field.")
      }
      end <- index + nchar(word) - 1L
      token <- list(type = "marker", text = word)
    }
    tokens[[length(tokens) + 1L]] <- token
    index <- end + 1L
  }
  tokens
}

output_scalar <- function(token, call, session) {
  if (!length(token$positions)) {
    s2r_abort("invalid_output_expression", "An empty output expression is not allowed.")
  }
  positions <- call$arguments_positions
  if (!is.null(positions)) positions <- positions[token$positions, , drop = FALSE]
  value <- s2r_eval(token$text, session, span = call$arguments_span,
                    macros = call$macros, positions = positions)
  if (length(value) != 1L || !is.null(dim(value))) {
    s2r_abort("non_scalar_output", "Each output expression must return exactly one value.",
              suggestion = "Use a constant or a returned scalar such as r(mean).")
  }
  value
}

file_piece <- function(token, call, session) {
  if (token$type == "text") return(token$text)
  if (token$type == "marker") {
    if (token$text == "_n") return("\n")
    if (token$text == "_tab") return("\t")
    s2r_abort("invalid_file_write_piece", "Use quoted text, an expression, _n, or _tab.",
              dependency = "file")
  }
  value <- output_scalar(token, call, session)
  if (is.character(value)) return(if (is.na(value)) "" else value)
  if (is.na(value)) {
    tag <- s2rdta::s2r_missing_tag(value)
    return(if (is.na(tag)) "." else paste0(".", tag))
  }
  format(value, digits = 16L, trim = TRUE, decimal.mark = ".")
}

command_file <- function(session, call) {
  arguments <- call$arguments
  header <- regmatches(arguments, regexpr(
    "^(open|write|close)[[:space:]]+[A-Za-z_][A-Za-z0-9_]*(?=[[:space:]]|$)",
    arguments, perl = TRUE
  ))
  if (!length(header)) {
    s2r_abort("unsupported_file_syntax", "Use file open, file write or file close.",
              dependency = "file", suggestion = "Supply a handle for a text output file.")
  }
  words <- strsplit(header, "[[:space:]]+")[[1L]]
  operation <- words[[1L]]
  name <- words[[2L]]
  if (!is_variable_name(name) || name == "_all") {
    s2r_abort("invalid_output_handle", "Specify one named output handle.", dependency = "file")
  }
  remainder <- trimws(substring(arguments, nchar(header) + 1L))
  registry <- session$file_handles
  if (operation == "open") {
    path <- command_words(remainder)
    if (length(path) != 2L || path[[1L]] != "using" || !"write" %in% call$options) {
      s2r_abort("invalid_file_open", "File output needs a filename and the write option.",
                dependency = "file", suggestion = "Use file open name using filename, write.")
    }
    registry[[name]] <- new_output_handle(registry, name, session, path[[2L]], "",
                                         "replace" %in% call$options)
  } else {
    if (length(call$options)) {
      s2r_abort("unexpected_file_options", "Specify file options when opening the handle.",
                dependency = "file")
    }
    handle <- output_handle(registry, name)
    if (operation == "write") {
      tokens <- output_arguments(arguments, nchar(header) + 1L)
      if (!length(tokens)) {
        s2r_abort("invalid_file_write_piece", "File write needs at least one output item.",
                  dependency = "file")
      }
      line <- vapply(tokens, file_piece, character(1L), call = call, session = session)
      handle$pieces[[length(handle$pieces) + 1L]] <- paste0(line, collapse = "")
      registry[[name]] <- handle
    } else {
      if (nzchar(remainder)) {
        s2r_abort("unsupported_file_syntax", "File close accepts only a single handle name.",
                  dependency = "file")
      }
      path <- authorized_output_path(session, handle$filename, "")
      publish_text_output(path, unlist(handle$pieces, use.names = FALSE), handle$replace)
      registry[[name]] <- NULL
    }
  }
  session$file_handles <- registry
  invisible(NULL)
}

command_postfile <- function(session, call) {
  words <- command_words(call$arguments)
  count <- length(words)
  if (count < 4L || words[[count - 1L]] != "using") {
    s2r_abort("invalid_postfile_syntax", "Postfile needs a handle, variable names, and a filename.",
              dependency = "file", suggestion = "Use postfile handle varlist using filename.")
  }
  name <- words[[1L]]
  variables <- words[seq.int(2L, count - 2L)]
  if (any(!is_variable_name(variables)) || anyDuplicated(variables)) {
    s2r_abort("invalid_postfile_variables", "Postfile requires distinct plain numeric variable names.",
              dependency = "file", suggestion = "Supply a varlist without types or duplicate names.")
  }
  registry <- session$post_handles
  handle <- new_output_handle(registry, name, session, words[[count]], ".dta",
                              "replace" %in% call$options)
  handle$variables <- variables
  handle$storage <- if ("double" %in% call$options) "double" else "float"
  registry[[name]] <- handle
  session$post_handles <- registry
  invisible(NULL)
}

command_post <- function(session, call) {
  header <- regmatches(call$arguments, regexpr("^[A-Za-z_][A-Za-z0-9_]*", call$arguments))
  if (!length(header)) {
    s2r_abort("invalid_post_syntax", "Post needs a handle followed by parenthesized expressions.",
              dependency = "file")
  }
  registry <- session$post_handles
  handle <- output_handle(registry, header)
  tokens <- output_arguments(call$arguments, nchar(header) + 1L)
  if (length(tokens) != length(handle$variables) ||
      any(vapply(tokens, function(token) token$type != "expression", logical(1L)))) {
    s2r_abort("invalid_post_values", "Post needs one parenthesized expression per output variable.",
              dependency = "file")
  }
  values <- vapply(tokens, function(token) {
    value <- output_scalar(token, call, session)
    if (!is.numeric(value) || is.complex(value)) {
      s2r_abort("type_mismatch", "Postfile currently accepts numeric values only.",
                rc = 109L, dependency = "file")
    }
    as.double(value)
  }, numeric(1L))
  handle$pieces[[length(handle$pieces) + 1L]] <- values
  registry[[header]] <- handle
  session$post_handles <- registry
  invisible(NULL)
}

command_postclose <- function(session, call) {
  name <- call$arguments
  if (!is_variable_name(name)) {
    s2r_abort("invalid_postclose_syntax", "Postclose needs one handle name.", dependency = "file")
  }
  registry <- session$post_handles
  handle <- output_handle(registry, name)
  path <- authorized_output_path(session, handle$filename, ".dta")
  if (!handle$replace && file.exists(path)) {
    s2r_abort("output_already_exists", "The DTA output file already exists.",
              rc = 602L, dependency = "file", suggestion = "Use a new filename or explicitly request replace.")
  }
  columns <- lapply(seq_along(handle$variables), function(index) {
    values <- vapply(handle$pieces, function(row) row[[index]], numeric(1L))
    numeric_storage(values, handle$storage)
  })
  names(columns) <- handle$variables
  frame <- as.data.frame(columns, optional = TRUE)
  tryCatch(s2rdta::s2r_write_dta(frame, path, version = 14L, overwrite = handle$replace),
           error = function(error) {
             s2r_abort("postclose_failed", conditionMessage(error), rc = 603L,
                       dependency = "file", suggestion = "Check the output directory and filename.")
           })
  registry[[name]] <- NULL
  session$post_handles <- registry
  invisible(NULL)
}
