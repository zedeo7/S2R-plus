control_layout_error <- function(reason, message, statement) {
  stop(structure(
    list(message = message, call = NULL, code = reason, phase = "parse",
         span = statement$span, macros = list(), prefixes = character()),
    class = c("s2r_parse_error", "error", "condition")
  ))
}

control_head <- function(text) {
  sub("^(?:(?:capture|cap|quietly|qui)[[:space:]]+|version[[:space:]]+[0-9]+(?:[.][0-9]+)?[[:space:]]*:[[:space:]]*)+",
      "", text, perl = TRUE)
}

compile_control_layout <- function(statements) {
  cursor <- 1L
  size <- length(statements)
  sequence <- function(terminator = NULL, opening = NULL, depth = 0L) {
    if (depth > 64L) {
      control_layout_error("block_nesting_limit", "Control blocks can nest at most 64 levels.", opening)
    }
    nodes <- list()
    while (cursor <= size) {
      node <- statements[[cursor]]
      cursor <<- cursor + 1L
      text <- node$text
      if (identical(text, terminator)) {
        return(nodes)
      }
      if (grepl("^\\}", text) || identical(text, "end")) {
        control_layout_error("unexpected_block_end", "This block terminator is out of place.", node)
      }
      head <- control_head(text)
      if (grepl("^else(?:[[:space:]]|$)", head, perl = TRUE)) {
        control_layout_error("unexpected_else", "Place else immediately after the closing brace of an if block.",
                             node)
      }
      if (grepl("^program[[:space:]]+(?:define(?:[[:space:]]|$)|(?!(?:list|drop)(?:[[:space:]]|$)))",
                head, perl = TRUE)) {
        if (depth > 0L) {
          control_layout_error("nested_program_definition", "Define local programs at script level.", node)
        }
        node$kind <- "program"
        node$body <- sequence("end", node, depth + 1L)
      } else if (grepl("^(if|foreach|forvalues|while)[[:space:]].*\\{$", head)) {
        node$kind <- sub("[[:space:]].*$", "", head)
        node$body <- sequence("}", node, depth + 1L)
        if (identical(node$kind, "if")) {
          node$otherwise <- list()
          while (cursor <= size) {
            alternate <- statements[[cursor]]
            if (!grepl("^else(?:[[:space:]]|$)", alternate$text, perl = TRUE)) {
              break
            }
            if (!grepl("^else[[:space:]]+(?:if[[:space:]]+.+[[:space:]]*)?\\{$",
                       alternate$text, perl = TRUE)) {
              control_layout_error("invalid_else_block", "Use else or else if with an opening brace.", alternate)
            }
            cursor <<- cursor + 1L
            alternate$kind <- "else"
            alternate$body <- sequence("}", alternate, depth + 1L)
            node$otherwise[[length(node$otherwise) + 1L]] <- alternate
            if (grepl("^else[[:space:]]+\\{$", alternate$text)) {
              break
            }
          }
        }
      }
      nodes[[length(nodes) + 1L]] <- node
    }
    if (!is.null(terminator)) {
      control_layout_error("unclosed_block", sprintf("Close the block with '%s'.", terminator), opening)
    }
    nodes
  }
  sequence()
}

language_words <- function(text) {
  text <- trimws(text)
  result <- character()
  while (nzchar(text)) {
    match <- regmatches(text, regexpr('^(?:"[^"]*"|[^"[:space:]]+)+(?=[[:space:]]|$)',
                                      text, perl = TRUE))
    if (!length(match)) {
      s2r_abort("invalid_word_list", "Expected space-separated words and complete quoted items.",
                suggestion = "Quote an item with double quotes if it contains spaces.")
    }
    result <- c(result, sub('^"([^"]*)"$', "\\1", match))
    text <- trimws(substring(text, nchar(match) + 1L))
  }
  result
}

language_macro_name <- "[A-Za-z_][A-Za-z0-9_]*"

control_condition <- function(session, call, strip_if = FALSE) {
  previous_version <- session$active_version
  session$active_version <- call$version %or% session$version
  on.exit(session$active_version <- previous_version)
  expression <- call$args
  positions <- call$arguments_positions
  if (strip_if) {
    prefix <- regexpr("^if[[:space:]]+", expression)
    offset <- attr(prefix, "match.length")
    expression <- substring(expression, offset + 1L)
    if (!is.null(positions)) {
      positions <- positions[seq.int(offset + 1L, nrow(positions)), , drop = FALSE]
    }
  }
  value <- s2r_eval(expression, session, scalar_rows(session), call$arguments_span,
                    call$macros, positions)
  if (length(value) != 1L) {
    s2r_abort("invalid_control_condition", "A control condition must evaluate to one number.",
              stage = "evaluation", suggestion = "Use a scalar or an expression with a first observation.")
  }
  truth(value)
}

foreach_items <- function(session, arguments) {
  captures <- regmatches(arguments, regexec(
    paste0("^(", language_macro_name, ")(?:(?:[[:space:]]+in)(?:[[:space:]]+(.*))?|",
           "(?:[[:space:]]+of[[:space:]]+(local|global|varlist|newlist|numlist)[[:space:]]+(.+)))$"),
    arguments, perl = TRUE
  ))[[1L]]
  if (!length(captures)) {
    s2r_abort("invalid_foreach", "Expected foreach name in list or foreach name of listtype list.")
  }
  name <- captures[[2L]]
  type <- captures[[4L]]
  values <- captures[[5L]]
  if (!nzchar(type)) {
    return(list(name = name, values = language_words(captures[[3L]])))
  }
  if (type %in% c("local", "global")) {
    if (!grepl(paste0("^", language_macro_name, "$"), values)) {
      s2r_abort("invalid_foreach", "Supply one macro name after of local or of global.")
    }
    scope <- if (type == "local") session$locals else session$globals
    return(list(name = name, values = language_words(get0(values, envir = scope, inherits = FALSE,
                                                         ifnotfound = ""))))
  }
  words <- language_words(values)
  if (type == "numlist") {
    entries <- list()
    size <- 0L
    for (word in words) {
      values <- if (grepl(paste0("^", loop_number_pattern, "$"), word, perl = TRUE)) {
        as.numeric(word)
      } else {
        parse_loop_range(word)
      }
      if (any(!is.finite(values))) {
        s2r_abort("invalid_loop_range", "A number list must contain finite values.")
      }
      size <- size + length(values)
      if (size > 10000L) {
        s2r_abort("loop_range_limit", "A number list may contain at most 10000 entries.")
      }
      entries[[length(entries) + 1L]] <- loop_number_text(values)
    }
    return(list(name = name, values = unlist(entries, use.names = FALSE)))
  }
  if (!all(grepl("^[A-Za-z_][A-Za-z_0-9]{0,31}$", words))) {
    s2r_abort("unsupported_foreach_varlist", "Supply complete variable names for this foreach form.")
  }
  columns <- if (!is.null(session$data)) names(as.data.frame(session$data))
  if (type == "varlist" && !all(words %in% columns)) {
    s2r_abort("unknown_foreach_variable", "A foreach variable was not found.", rc = 111L,
              suggestion = "Use exact names of existing variables.")
  }
  if (type == "newlist" && (anyDuplicated(words) || any(words %in% columns))) {
    s2r_abort("duplicate_foreach_variable", "A foreach newlist name is already defined or repeated.",
              rc = 110L, suggestion = "Use distinct names for variables that do not exist.")
  }
  list(name = name, values = words)
}

loop_number_pattern <- "[+-]?(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[eE][+-]?[0-9]+)?"

loop_number_text <- function(values) {
  format(values, digits = 16L, trim = TRUE, scientific = FALSE, decimal.mark = ".")
}

parse_loop_range <- function(range) {
  number <- paste0("(", loop_number_pattern, ")")
  pattern <- function(between, after = "") {
    paste0("^", number, between, number, after, "$")
  }
  slash <- regmatches(range, regexec(pattern("[[:space:]]*/[[:space:]]*"), range, perl = TRUE))[[1L]]
  step <- regmatches(range, regexec(pattern("[[:space:]]*\\([[:space:]]*",
                                paste0("[[:space:]]*\\)[[:space:]]*", number)), range, perl = TRUE))[[1L]]
  pair <- regmatches(range, regexec(pattern("[[:space:]]+",
                                paste0("[[:space:]]+(?:to|:)[[:space:]]+", number)), range, perl = TRUE))[[1L]]
  if (length(slash)) {
    bounds <- c(as.numeric(slash[[2L]]), 1, as.numeric(slash[[3L]]))
  } else if (length(step)) {
    bounds <- as.numeric(step[-1L])
  } else if (length(pair)) {
    pars <- as.numeric(pair[-1L])
    bounds <- c(pars[[1L]], pars[[2L]] - pars[[1L]], pars[[3L]])
  } else {
    s2r_abort("invalid_loop_range", "Expected literal bounds in a forvalues range.",
              suggestion = "Use first/last, first(step)last or first second to last.")
  }
  start <- bounds[[1L]]
  increment <- bounds[[2L]]
  target <- bounds[[3L]]
  if (any(!is.finite(bounds)) || increment == 0 || (start != target && start + increment == start)) {
    s2r_abort("invalid_loop_range", "Forvalues needs finite bounds and a representable nonzero step.")
  }
  if ((increment > 0 && start > target) || (increment < 0 && start < target)) {
    return(numeric())
  }
  span <- (target - start) / increment
  if (!is.finite(span) || span >= 10000) {
    s2r_abort("loop_range_limit", "A numeric loop may contain at most 10000 entries.")
  }
  start + increment * seq.int(0L, floor(span + 8 * .Machine$double.eps * max(1, span)))
}

forvalues_items <- function(arguments) {
  captures <- regmatches(arguments, regexec(
    paste0("^(", language_macro_name, ")[[:space:]]*=[[:space:]]*(.+)$"),
    arguments, perl = TRUE
  ))[[1L]]
  if (!length(captures)) {
    s2r_abort("invalid_forvalues", "Expected forvalues name = range.")
  }
  list(name = captures[[2L]], values = loop_number_text(parse_loop_range(captures[[3L]])))
}

block_header <- function(statement, session) {
  statement$text <- trimws(sub("\\{$", "", statement$text))
  if (!is.null(statement$positions)) {
    statement$positions <- statement$positions[seq_len(nchar(statement$text)), , drop = FALSE]
  }
  s2rparser::s2r_expand_macros(statement, session$locals, session$globals)
}

run_control_block <- function(session, statement, call, child, budget, quiet) {
  run_body <- function(body) {
    execute_nodes(session, body, child, budget, stop_on_error = TRUE, quiet = quiet)
    child$rc == 0L
  }
  if (!is.null(call$by)) {
    s2r_abort("unsupported_block_prefix", "Observation grouping cannot prefix a control block.")
  }
  if (identical(statement$kind, "if")) {
    if (control_condition(session, call)) {
      run_body(statement$body)
    } else {
      for (alternate in statement$otherwise) {
        branch <- s2rparser::s2r_parse_command(block_header(alternate, session))
        if (!nzchar(branch$args) || control_condition(session, branch, strip_if = TRUE)) {
          run_body(alternate$body)
          break
        }
      }
    }
  } else if (identical(statement$kind, "while")) {
    iterations <- 0L
    while (control_condition(session, call)) {
      if (iterations >= 10000L) {
        s2r_abort("execution_step_limit", "A while block exceeded 10000 iterations.",
                  stage = "dispatch", suggestion = "Check the condition or run a smaller loop.")
      }
      iterations <- iterations + 1L
      charge_execution_step(budget)
      if (!run_body(statement$body)) break
      call <- s2rparser::s2r_parse_command(block_header(statement, session))
    }
  } else {
    items <- if (identical(statement$kind, "foreach")) {
      foreach_items(session, call$args)
    } else {
      forvalues_items(call$args)
    }
    for (value in items$values) {
      charge_execution_step(budget)
      assign(items$name, value, envir = session$locals)
      if (!run_body(statement$body)) break
    }
  }
  invisible(NULL)
}
