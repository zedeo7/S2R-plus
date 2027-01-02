s2r_eval <- function(expression, session, rows = NULL, span = NULL, macros = list(),
                     positions = NULL) {
  if (is.character(expression)) {
    expression <- s2rparser::s2r_parse_expression(expression, span, macros, positions = positions,
                                                  version = session$active_version)
  }
  frame <- if (is.null(session$data)) NULL else as.data.frame(session$data)
  all_rows <- seq_len(nrow(frame) %or% 0L)
  rows <- rows %or% all_rows
  group <- session$group_rows %or% all_rows
  tryCatch(
    evaluate_node(expression, session, frame, rows, group),
    s2r_runtime_error = function(error) {
      error$span <- expression$span
      error$macros <- expression$macros
      stop(error)
    }
  )
}

evaluation_error <- function(reason, message, rc = 198L,
                             suggestion = "Check the types and values in the expression.") {
  s2r_abort(reason, message, rc = rc, stage = "evaluation", dependency = "language",
            suggestion = suggestion)
}

expression_value <- function(value) {
  if (inherits(value, "Date")) {
    return(as.double(value) + stata_epoch_offset)
  }
  if (inherits(value, "POSIXct")) {
    return((as.double(value) + stata_epoch_offset * 86400) * 1000)
  }
  if (is.character(value)) {
    value <- as.character(value)
    return(replace(value, is.na(value), ""))
  }
  if (is.numeric(value) || is.logical(value)) {
    return(as.double(value))
  }
  evaluation_error("expression_type_mismatch", "Expected a numeric or string expression.", 109L)
}

evaluate_node <- function(node, session, frame, rows, group) {
  switch(node$type,
    literal = expression_value(node$value),
    missing = if (identical(node$tag, "")) NA_real_ else s2rdta::s2r_tagged_missing(node$tag),
    coefficient = {
      value <- session$e$b[node$name]
      if (length(value) != 1L || is.na(value)) {
        evaluation_error("unknown_coefficient", sprintf("Coefficient '%s' was not found.", node$name),
                         111L, "Run estimation and use an exact coefficient name.")
      }
      unname(value)
    },
    variable = {
      value <- switch(node$name,
        "_n" = match(rows, group),
        "_N" = length(group),
        "_rc" = session$capture_rc,
        {
          column <- frame[[node$name]]
          if (is.null(column)) {
            evaluation_error("unknown_variable", sprintf("Variable '%s' was not found.", node$name),
                             111L, "Check the variable's exact name and whether the data are loaded.")
          }
          column[rows]
        }
      )
      expression_value(value)
    },
    unary = {
      value <- evaluate_node(node$operand, session, frame, rows, group)
      if (node$op %in% c("!", "~")) {
        as.double(!truth(value))
      } else {
        value <- numeric_value(value)
        value[is.na(value)] <- NA_real_
        if (node$op == "-") -value else value
      }
    },
    binary = {
      left <- evaluate_node(node$left, session, frame, rows, group)
      right <- evaluate_node(node$right, session, frame, rows, group)
      evaluate_binary(node$op, left, right)
    },
    call = {
      if (node$name %in% c("r", "e")) {
        returned_value(node, session, rows)
      } else {
        arguments <- lapply(node$args, evaluate_node,
                            session = session, frame = frame, rows = rows, group = group)
        evaluate_function(node$name, arguments)
      }
    },
    evaluation_error("unsupported_expression", "This expression node is outside the implemented subset.")
  )
}

returned_value <- function(node, session, rows) {
  args <- node$args
  if (length(args) != 1L || !identical(args[[1L]]$type, "variable")) {
    evaluation_error("invalid_return_reference", "Expected the name of a returned scalar.")
  }
  name <- args[[1L]]$name
  value <- session[[node$name]][[name]]
  if (node$name == "e" && name == "sample" && is.logical(value)) {
    return(as.double(value[rows]))
  }
  if (length(value) != 1L || !is.null(dim(value))) {
    evaluation_error("unknown_return_scalar", sprintf("Returned scalar %s(%s) was not found.", node$name, name),
                     111L, "Run the command that creates the scalar before referencing it.")
  }
  expression_value(value)
}

numeric_value <- function(value) {
  if (!is.numeric(value)) {
    evaluation_error("expression_type_mismatch", "Expected a numeric value.", 109L)
  }
  value
}

truth <- function(value) {
  value <- numeric_value(value)
  is.na(value) | value != 0
}

expression_missing <- function(value) {
  if (is.character(value)) value == "" else is.na(value)
}

missing_rank <- function(value) {
  match(s2rdta::s2r_missing_tag(value), c("", letters), nomatch = 0L)
}

compare_values <- function(left, right) {
  if (is.character(left) != is.character(right)) {
    evaluation_error("expression_type_mismatch", "Cannot compare numeric and string values.", 109L)
  }
  if (length(left) == 0L || length(right) == 0L) {
    return(integer())
  }
  if (is.character(left)) {
    levels <- sort(unique(enc2utf8(c(left, right))), method = "radix")
    left <- match(enc2utf8(left), levels)
    right <- match(enc2utf8(right), levels)
    return(sign(left - right))
  }
  left_rank <- missing_rank(left)
  right_rank <- missing_rank(right)
  missing <- left_rank > 0L | right_rank > 0L
  result <- as.integer(left > right) - as.integer(left < right)
  rank_comparison <- sign(left_rank - right_rank)
  result[missing] <- rank_comparison[missing]
  result
}

arithmetic <- function(op, left, right) {
  left <- numeric_value(left)
  right <- numeric_value(right)
  missing <- is.na(left) | is.na(right)
  value <- suppressWarnings(switch(op,
    "+" = left + right,
    "-" = left - right,
    "*" = left * right,
    "/" = left / right,
    "^" = left ^ right
  ))
  value[missing | !is.finite(value)] <- NA_real_
  value
}

evaluate_binary <- function(op, left, right) {
  if (op == "+" && is.character(left) && is.character(right)) {
    return(paste0(left, right, recycle0 = TRUE))
  }
  if (op %in% c("+", "-", "*", "/", "^")) {
    return(arithmetic(op, left, right))
  }
  if (op %in% c("&", "|")) {
    left <- truth(left)
    right <- truth(right)
    return(as.double(if (op == "&") left & right else left | right))
  }
  cmp <- compare_values(left, right)
  as.double(switch(op,
    "==" = cmp == 0L,
    "!=" = cmp != 0L,
    "~=" = cmp != 0L,
    "<" = cmp < 0L,
    "<=" = cmp <= 0L,
    ">" = cmp > 0L,
    ">=" = cmp >= 0L,
    evaluation_error("unsupported_operator", sprintf("Unsupported operator '%s'.", op))
  ))
}

require_arity <- function(name, arguments, minimum, maximum = minimum) {
  if (length(arguments) < minimum || length(arguments) > maximum) {
    evaluation_error("invalid_function_arity", sprintf("Incorrect number of arguments for '%s()'.", name))
  }
}

evaluate_function <- function(name, arguments) {
  if (name %in% c("date", "daily", "mdy", "mdyhms", "year", "month", "day", "dow", "cofd", "dofc")) {
    return(evaluate_datetime(name, arguments))
  }
  if (name %in% c("strlen", "ustrlen", "lower", "upper", "strtrim", "real", "substr")) {
    return(evaluate_string(name, arguments))
  }
  if (name == "missing") {
    require_arity(name, arguments, 1L, Inf)
    return(as.double(Reduce(`|`, lapply(arguments, expression_missing))))
  }
  if (name == "inlist") {
    require_arity(name, arguments, 2L, Inf)
    matches <- lapply(arguments[-1L], function(item) compare_values(arguments[[1L]], item) == 0L)
    return(as.double(Reduce(`|`, matches)))
  }
  if (name == "inrange") {
    require_arity(name, arguments, 3L)
    x <- arguments[[1L]]
    lower <- arguments[[2L]]
    upper <- arguments[[3L]]
    above <- compare_values(x, lower) >= 0L | expression_missing(lower)
    below <- compare_values(x, upper) <= 0L | expression_missing(upper)
    return(as.double(!expression_missing(x) & above & below))
  }
  fn <- switch(name, abs = abs, exp = exp, int = trunc, ln = log, log = log,
               log10 = log10, sqrt = sqrt, floor = floor, ceil = ceiling,
               invlogit = stats::plogis)
  if (is.null(fn)) {
    evaluation_error("unsupported_function", sprintf("Function '%s()' is outside the implemented subset.", name),
                     suggestion = "Use an implemented expression function or compute this value in R.")
  }
  require_arity(name, arguments, 1L)
  value <- suppressWarnings(fn(numeric_value(arguments[[1L]])))
  value[!is.finite(value)] <- NA_real_
  value
}
