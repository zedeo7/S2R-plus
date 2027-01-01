command_use <- function(session, call) {
  path <- trimws(call$arguments)
  if (grepl('^"[^"]+"$', path)) {
    path <- substring(path, 2L, nchar(path) - 1L)
  } else if (!nzchar(path) || grepl('[[:space:]"]', path)) {
    s2r_abort("invalid_use_path", "Expected one local DTA filename.",
              suggestion = "Quote the filename if it contains spaces.")
  }
  if (grepl("^[A-Za-z][A-Za-z0-9+.-]*://", path) ||
      startsWith(path, "//") || startsWith(path, "\\\\")) {
    s2r_abort("remote_data_unsupported", "use accepts local DTA filenames.",
              dependency = "file", suggestion = "Use a local copy of the dataset.")
  }
  if (isTRUE(session$data_changed) && !"clear" %in% call$options) {
    s2r_abort("unsaved_data", "The current dataset has unsaved changes.", rc = 4L,
              suggestion = "Add the clear option if the changes can be discarded.")
  }
  if (!nzchar(tools::file_ext(path))) {
    path <- paste0(path, ".dta")
  }
  if (!file.exists(path) || dir.exists(path)) {
    s2r_abort("file_not_found", paste("DTA file not found:", path), rc = 601L,
              dependency = "file", suggestion = "Check the filename and working directory.")
  }
  data <- tryCatch(s2r_read_dta(path), error = function(error) {
    s2r_abort("invalid_dta", conditionMessage(error), rc = 610L, dependency = "file",
              suggestion = "Check that the file is a DTA version supported by haven.")
  })
  session$data <- data
  session$data_changed <- FALSE
  if (!is.null(session$e$sample)) {
    session$e$sample <- rep.int(FALSE, nrow(as.data.frame(data)))
  }
  invisible(NULL)
}

assignment_parts <- function(arguments) {
  captures <- regexec("^([^=]+)=(.*)$", arguments)
  match <- regmatches(arguments, captures)[[1L]]
  if (!length(match) || !nzchar(trimws(match[[3L]]))) {
    s2r_abort("invalid_assignment", "Expected a variable name and an expression.",
              suggestion = "Use the form variable = expression.")
  }
  right <- match[[3L]]
  leading_space <- nchar(right) - nchar(trimws(right, which = "left"))
  expression <- trimws(right)
  start <- captures[[1L]][[3L]] + leading_space
  list(target = strsplit(trimws(match[[2L]]), "[[:space:]]+")[[1L]],
       expression = expression, characters = seq.int(start, length.out = nchar(expression)))
}

column_target <- function(target, allow_type = TRUE) {
  if (length(target) == 1L) {
    return(list(name = target, storage = NULL))
  }
  if (allow_type && length(target) == 2L && target[[1L]] %in% c("float", "double", "str")) {
    return(list(name = target[[2L]], storage = target[[1L]]))
  }
  s2r_abort("unsupported_storage", "Unsupported variable storage or assignment target.",
            suggestion = "Use a plain name or the float, double or str storage type for generate.")
}

assignment_values <- function(assignment, session, call) {
  positions <- call$arguments_positions
  if (!is.null(positions)) {
    positions <- positions[assignment$characters, , drop = FALSE]
  }
  values <- s2r_eval(assignment$expression, session, rows = call$rows,
                     span = call$arguments_span, macros = call$macros, positions = positions)
  if (length(values) == 1L) {
    return(rep(values, length(call$rows)))
  }
  if (length(values) != length(call$rows)) {
    s2r_abort("assignment_length", "The expression did not return a value per selected row.",
              suggestion = "Use a scalar or a column expression.")
  }
  values
}

numeric_storage <- function(values, storage) {
  values <- as.double(values)
  values[is.infinite(values) | is.nan(values)] <- NA_real_
  if (identical(storage, "float")) {
    # Stata reserves the upper positive IEEE float range for its missing values.
    keep <- !is.na(values) & abs(values) <= 1.7014117331926443e38
    values[!keep & !is.na(values)] <- NA_real_
    if (any(keep)) {
      values[keep] <- readBin(writeBin(values[keep], raw(), size = 4L),
                              double(), n = sum(keep), size = 4L)
    }
  }
  values
}

new_column <- function(values, rows, size, storage) {
  if (is.null(storage)) {
    storage <- if (is.character(values)) "str" else "float"
  }
  if (identical(is.character(values), storage == "str") &&
      (is.character(values) || is_numeric_column(values))) {
    if (storage == "str") {
      column <- rep.int("", size)
      values[is.na(values)] <- ""
      column[rows] <- values
    } else {
      column <- rep.int(NA_real_, size)
      column[rows] <- numeric_storage(values, storage)
    }
    attr(column, "s2r_storage") <- storage
    return(column)
  }
  s2r_abort("type_mismatch", "Expression values do not match the target storage type.",
            rc = 109L, suggestion = "Match the expression's numeric or string type to the target.")
}

replace_column <- function(column, values, rows) {
  string_pair <- is.character(column) && is.character(values)
  numeric_pair <- is_numeric_column(column) && is_numeric_column(values)
  if (!string_pair && !numeric_pair) {
    s2r_abort("type_mismatch", "Expression values do not match the existing column type.",
              rc = 109L, suggestion = "Use an expression of the column's numeric or string type.")
  }
  metadata <- attributes(column)
  attributes(column) <- NULL
  if (string_pair) {
    values[is.na(values)] <- ""
  } else {
    values <- numeric_storage(values, metadata[["s2r_storage"]])
    if (is.integer(column)) {
      missing_tags <- s2rdta::s2r_missing_tag(values)
      fits_integer <- is.na(values) | (abs(values) <= .Machine$integer.max & values == trunc(values))
      if (all(fits_integer) && !any(nzchar(missing_tags, keepNA = TRUE), na.rm = TRUE)) {
        values <- as.integer(values)
      }
    }
  }
  column[rows] <- values
  if (is.double(column) && is.integer(metadata[["labels"]])) {
    metadata[["labels"]] <- stats::setNames(as.double(metadata[["labels"]]),
                                          names(metadata[["labels"]]))
  }
  attributes(column) <- metadata
  column
}

command_generate <- function(session, call) {
  data <- command_data(session)
  assignment <- assignment_parts(call$arguments)
  target <- column_target(assignment$target)
  subsequent_group <- !is.null(call$group_index) && call$group_index > 1L
  check_new_variable(target$name, data, existing_group_column = subsequent_group)
  values <- assignment_values(assignment, session, call)
  if (subsequent_group) {
    data[[target$name]] <- replace_column(data[[target$name]], values, call$rows)
  } else {
    storage <- target$storage
    if (is.null(storage) && !is.character(values)) {
      storage <- session$settings$type
    }
    data[[target$name]] <- new_column(values, call$rows, nrow(data), storage)
  }
  update_data(session, data)
}

command_replace <- function(session, call) {
  data <- command_data(session)
  assignment <- assignment_parts(call$arguments)
  target <- column_target(assignment$target, allow_type = FALSE)
  variable_arguments(target$name, data)
  values <- assignment_values(assignment, session, call)
  data[[target$name]] <- replace_column(data[[target$name]], values, call$rows)
  update_data(session, data)
}

command_summarize <- function(session, call) {
  data <- command_data(session)
  variables <- if (call$arguments %in% c("", "_all")) names(data) else
    variable_arguments(call$arguments, data)
  missing <- rep.int(NA_real_, length(variables))
  summary <- data.frame(variable = variables, N = integer(length(variables)),
                        sum_w = numeric(length(variables)), mean = missing,
                        sd = missing, Var = missing, min = missing, max = missing,
                        sum = missing, stringsAsFactors = FALSE)
  for (i in seq_along(variables)) {
    values <- data[[variables[[i]]]]
    if (!is_numeric_column(values)) {
      next
    }
    values <- as.double(values[call$rows])
    values <- values[is.finite(values)]
    count <- length(values)
    summary$N[[i]] <- count
    summary$sum_w[[i]] <- count
    summary$sum[[i]] <- sum(values)
    if (count > 0L) {
      summary$mean[[i]] <- mean(values)
      summary$min[[i]] <- min(values)
      summary$max[[i]] <- max(values)
    }
    if (count > 1L) {
      summary$Var[[i]] <- stats::var(values)
      summary$sd[[i]] <- sqrt(summary$Var[[i]])
    }
  }
  scalars <- if (length(variables)) as.list(summary[length(variables), -1L]) else list()
  session$r <- c(scalars, list(summary = summary))
  summary
}
