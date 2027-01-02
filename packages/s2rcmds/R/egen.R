egen_missing <- function(values) {
  missing <- is.na(values)
  if (is.character(values)) missing <- missing | values == ""
  missing
}

egen_group_ids <- function(data, rows, variables) {
  if (!length(rows)) return(integer())
  keys <- lapply(data[variables], function(column) {
    if (!is_numeric_column(column) && !is.character(column)) {
      s2r_abort("type_mismatch", "egen group keys must be numeric or string variables.", rc = 109L)
    }
    stata_sort_key(column[rows])
  })
  order_rows <- do.call(order, c(unname(keys), list(method = "radix")))
  before <- order_rows[-length(order_rows)]
  after <- order_rows[-1L]
  edges <- Reduce(`|`, lapply(keys, function(key) key[before] != key[after]))
  groups <- integer(length(rows))
  groups[order_rows] <- cumsum(c(TRUE, edges))
  groups
}

egen_aggregate <- function(name, values, keep_missing) {
  valid <- values[!egen_missing(values)]
  if (name == "count") return(length(valid))
  if (!is_numeric_column(values)) {
    s2r_abort("type_mismatch", paste("Expected a numeric expression for", name), rc = 109L)
  }
  valid <- as.double(valid)
  if (!length(valid)) {
    if (name == "total" && !keep_missing) return(0)
    return(NA_real_)
  }
  switch(name, mean = mean(valid), total = sum(valid), min = min(valid),
         max = max(valid), median = stats::median(valid), sd = stats::sd(valid))
}

egen_rowwise <- function(name, data, variables, rows, keep_missing) {
  columns <- lapply(data[variables], function(column) {
    if (!is_numeric_column(column)) {
      s2r_abort("type_mismatch", "These egen row functions require numeric variables.", rc = 109L)
    }
    as.double(column[rows])
  })
  matrix <- do.call(cbind, columns)
  nonmissing <- rowSums(!is.na(matrix))
  switch(name,
    rowmean = {
      result <- rowMeans(matrix, na.rm = TRUE)
      result[nonmissing == 0L] <- NA_real_
      result
    },
    rowtotal = {
      result <- rowSums(matrix, na.rm = TRUE)
      if (keep_missing) result[nonmissing == 0L] <- NA_real_
      result
    },
    rowmin = do.call(pmin, c(unname(columns), na.rm = TRUE)),
    rowmax = do.call(pmax, c(unname(columns), na.rm = TRUE)),
    rownonmiss = nonmissing,
    rowmiss = ncol(matrix) - nonmissing
  )
}

command_egen <- function(session, call) {
  data <- command_data(session)
  assignment <- assignment_parts(call$arguments)
  target <- column_target(assignment$target)
  following_group <- !is.null(call$group_index) && call$group_index > 1L
  check_new_variable(target$name, data, existing_group_column = following_group)
  if (identical(target$storage, "str")) {
    s2r_abort("unsupported_storage", "These egen functions produce numeric columns.")
  }
  captures <- regexec("^([a-z][a-z0-9_]*)[[:space:]]*\\((.*)\\)$", assignment$expression)
  parts <- regmatches(assignment$expression, captures)[[1L]]
  if (!length(parts) || !nzchar(trimws(parts[[3L]]))) {
    s2r_abort("invalid_egen_syntax", "egen requires a function with an argument.",
              suggestion = "Use egen newvar = function(expression).")
  }
  name <- parts[[2L]]
  argument <- parts[[3L]]
  aggregates <- c("mean", "total", "min", "max", "count", "median", "sd")
  row_functions <- c("rowmean", "rowtotal", "rowmin", "rowmax", "rownonmiss", "rowmiss")
  if (!name %in% c(aggregates, row_functions, "group")) {
    s2r_abort("unsupported_egen_function", sprintf("egen function '%s' is outside this subset.", name),
              suggestion = "Choose a supported aggregate, row function or group().")
  }
  grouping <- call$option_values$by
  grouped <- !is.null(grouping) || !is.null(call$by)
  if ((grouped && !name %in% aggregates) || (!is.null(grouping) && !is.null(call$by))) {
    s2r_abort("unsupported_egen_grouping", "Use either by() or a by prefix with an aggregate egen function.")
  }
  keep_missing <- "missing" %in% call$options
  if (keep_missing && !name %in% c("total", "rowtotal", "group")) {
    s2r_abort("unsupported_egen_missing", "missing is available with total(), rowtotal() and group().")
  }

  rows <- call$rows
  if (name == "group") {
    variables <- variable_arguments(argument, data)
    eligible <- if (keep_missing) rep(TRUE, length(rows)) else {
      !Reduce(`|`, lapply(data[variables], function(column) egen_missing(column[rows])))
    }
    values <- rep(NA_real_, length(rows))
    values[eligible] <- egen_group_ids(data, rows[eligible], variables)
  } else if (name %in% row_functions) {
    values <- egen_rowwise(name, data, variable_arguments(argument, data), rows, keep_missing)
  } else {
    positions <- call$arguments_positions
    if (!is.null(positions)) {
      characters <- seq.int(captures[[1L]][[3L]], length.out = nchar(argument))
      positions <- positions[assignment$characters[characters], , drop = FALSE]
    }
    evaluated <- s2r_eval(argument, session, rows = rows, span = call$arguments_span,
                         macros = call$macros, positions = positions)
    if (!length(evaluated) %in% c(1L, length(rows))) {
      s2r_abort("assignment_length", "The egen expression did not return a scalar or one value per row.")
    }
    evaluated <- rep_len(evaluated, length(rows))
    groups <- if (is.null(grouping)) rep.int(1L, length(rows)) else {
      egen_group_ids(data, rows, variable_arguments(grouping, data))
    }
    values <- numeric(length(rows))
    for (indices in split(seq_along(rows), groups)) {
      values[indices] <- egen_aggregate(name, evaluated[indices], keep_missing)
    }
  }

  if (following_group) {
    data[[target$name]] <- replace_column(data[[target$name]], values, rows)
  } else {
    storage <- if (is.null(target$storage)) session$settings$type else target$storage
    data[[target$name]] <- new_column(values, rows, nrow(data), storage)
  }
  update_data(session, data)
}
