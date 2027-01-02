command_reshape <- function(session, call) {
  words <- command_words(call$arguments)
  ids <- call$option_values$i
  period <- call$option_values$j
  if (length(words) < 2L || !words[[1L]] %in% c("long", "wide") ||
      is.null(ids) || is.null(period)) {
    s2r_abort("invalid_reshape_syntax", "Expected a reshape direction, stubs, i() and j().",
              suggestion = "Use reshape long or reshape wide with explicit stub, i() and j() names.")
  }
  ids <- command_words(ids)
  period <- command_words(period)
  stubs <- words[-1L]
  if (!length(ids) || length(period) != 1L ||
      !all(is_variable_name(c(ids, period, stubs))) ||
      anyDuplicated(c(ids, period, stubs))) {
    s2r_abort("invalid_reshape_variables", "Reshape requires distinct names for i(), j(), and stubs.",
              suggestion = "Use plain, distinct names and exactly one name in j().")
  }
  data <- command_data(session)
  variable_arguments(paste(ids, collapse = " "), data)
  if (!nrow(data)) {
    s2r_abort("no_observations", "There are no observations to reshape.", rc = 2000L)
  }
  grouped <- reshape_group_rows(data, ids)
  if (words[[1L]] == "long") {
    output <- reshape_long(data, grouped, ids, period, stubs)
  } else {
    output <- reshape_wide(data, grouped, ids, period, stubs)
  }
  for (attribute in setdiff(names(attributes(data)), c("names", "class", "row.names"))) {
    attr(output, attribute) <- attr(data, attribute, exact = TRUE)
  }
  update_data(session, output)
  session$e <- list()
  s2rruntime::s2r_reindex_estimates(session, rep.int(NA_integer_, nrow(output)))
  invisible(NULL)
}

reshape_payload <- function(column, name) {
  if (combination_kind(column) %in% c("unsupported", "absent")) {
    s2r_abort("unsupported_reshape_column", paste("Cannot reshape variable:", name), rc = 109L,
              suggestion = "Use plain Stata numeric or string columns, including supported date types.")
  }
  attributes(column) <- NULL
  column
}

reshape_group_rows <- function(data, ids) {
  keys <- lapply(ids, function(id) {
    values <- reshape_payload(data[[id]], id)
    missing <- if (is.character(values)) is.na(values) | values == "" else !is.finite(values)
    if (any(missing)) {
      s2r_abort("missing_reshape_id", paste("Missing value in i() variable:", id), rc = 9L,
                suggestion = "Use i() variables with a complete identifier for every observation.")
    }
    values
  })
  rows <- do.call(order, c(keys, list(method = "radix")))
  previous <- rows[-length(rows)]
  next_row <- rows[-1L]
  different <- Reduce(`|`, lapply(keys, function(key) key[previous] != key[next_row]))
  first <- c(TRUE, different)
  list(rows = rows, first = first, group = cumsum(first))
}

reshape_take <- function(column, rows, name) {
  metadata <- attributes(column)
  metadata$names <- names(column)[rows]
  values <- reshape_payload(column, name)[rows]
  if (is.character(values)) {
    values[is.na(rows)] <- ""
  }
  attributes(values) <- metadata
  values
}

reshape_frame <- function(data, names, rows) {
  columns <- lapply(names, function(name) reshape_take(data[[name]], rows, name))
  structure(columns, names = names, row.names = seq_along(rows), class = "data.frame")
}

reshape_slots <- function(data, stub) {
  matches <- names(data)[startsWith(names(data), stub)]
  suffix <- substring(matches, nchar(stub) + 1L)
  number <- grepl("^[0-9]+$", suffix)
  if (!any(number)) {
    s2r_abort("reshape_stub_not_found", paste("No variables have a numeric suffix for stub:", stub),
              rc = 111L, suggestion = "Use a stub such as score for columns score1 and score2.")
  }
  matches <- matches[number]
  suffix <- suffix[number]
  if (any(grepl("^0[0-9]", suffix)) || any(as.double(suffix) > .Machine$integer.max)) {
    s2r_abort("unsupported_reshape_period", paste("Unsupported numeric suffix for stub:", stub),
              suggestion = "Use canonical nonnegative integer suffixes through 2147483647.")
  }
  stats::setNames(as.integer(suffix), matches)
}

reshape_long_column <- function(data, slots, period_values, rows, stub) {
  sources <- names(slots)
  values <- lapply(sources, function(name) reshape_payload(data[[name]], name))
  column_types <- vapply(values, typeof, character(1L))
  kinds <- vapply(data[sources], combination_kind, character(1L))
  time_class <- lapply(data[sources], function(column) {
    if (inherits(column, c("Date", "POSIXct", "difftime"))) {
      attributes(column)[c("class", "tzone", "units")]
    }
  })
  if (length(unique(kinds)) > 1L || length(unique(time_class)) > 1L) {
    s2r_abort("reshape_type_mismatch", paste("Incompatible columns for stub:", stub), rc = 109L,
              suggestion = "Use a consistent string, numeric, date or time type across periods.")
  }
  missing <- if ("character" %in% column_types) {
    ""
  } else if ("double" %in% column_types) {
    NA_real_
  } else if ("integer" %in% column_types) {
    NA_integer_
  } else {
    NA
  }
  result <- rep.int(missing, length(rows) * length(period_values))
  for (column in seq_along(values)) {
    first <- match(slots[[column]], period_values)
    target <- seq.int(first, by = length(period_values), length.out = length(rows))
    result[target] <- values[[column]][rows]
  }
  metadata <- lapply(data[sources], function(column) {
    attrs <- attributes(column)
    attrs[["names"]] <- NULL
    if (is.double(result) && is.integer(attrs[["labels"]])) {
      labels <- attrs[["labels"]]
      attrs[["labels"]] <- stats::setNames(as.double(labels), names(labels))
    }
    if (is.double(result) && inherits(column, "haven_labelled")) {
      classes <- attrs[["class"]]
      classes[classes %in% c("logical", "integer")] <- "double"
      attrs[["class"]] <- classes
    }
    attrs
  })
  fields <- Reduce(union, lapply(metadata, names))
  shared <- vapply(fields, function(field) {
    all(vapply(metadata, function(attrs) identical(attrs[[field]], metadata[[1L]][[field]]),
               logical(1L)))
  }, logical(1L))
  if (any(!shared)) {
    warning(sprintf("Reshape omitted conflicting metadata on %s: %s.", stub,
                    paste(fields[!shared], collapse = ", ")), call. = FALSE)
  }
  attributes(result) <- metadata[[1L]][fields[shared]]
  result
}

reshape_long <- function(data, grouped, ids, period, stubs) {
  if (!all(grouped$first)) {
    s2r_abort("duplicate_reshape_id", "The i() variables do not uniquely identify observations.",
              rc = 9L, suggestion = "Use IDs that uniquely identify the wide rows.")
  }
  for (name in c(period, stubs)) {
    check_new_variable(name, data)
  }
  slots <- lapply(stubs, function(stub) reshape_slots(data, stub))
  sources <- unlist(lapply(slots, names), use.names = FALSE)
  if (anyDuplicated(sources) || length(intersect(sources, ids))) {
    s2r_abort("ambiguous_reshape_stub", "A source variable matches multiple reshape roles.",
              suggestion = "Use distinct identifiers and nonoverlapping stubs.")
  }
  period_values <- sort(unique(unlist(slots, use.names = FALSE)))
  if (as.double(nrow(data)) * length(period_values) > .Machine$integer.max) {
    s2r_abort("reshape_too_large", "Reshape would exceed the supported number of rows.",
              suggestion = "Reshape smaller subsets of the dataset.")
  }
  rows <- rep(grouped$rows, each = length(period_values))
  output <- reshape_frame(data, ids, rows)
  output[[period]] <- rep.int(period_values, nrow(data))
  for (index in seq_along(stubs)) {
    stub <- stubs[[index]]
    output[[stub]] <- reshape_long_column(data, slots[[index]], period_values, grouped$rows, stub)
  }
  remaining <- setdiff(names(data), c(ids, sources))
  output[remaining] <- reshape_frame(data, remaining, rows)
  output
}

reshape_equal <- function(left, right) {
  if (is.character(left)) {
    left[is.na(left)] <- ""
    right[is.na(right)] <- ""
    return(left == right)
  }
  left_tags <- s2rdta::s2r_missing_tag(left)
  right_tags <- s2rdta::s2r_missing_tag(right)
  present <- is.na(left_tags) & is.na(right_tags)
  same <- !is.na(left_tags) & !is.na(right_tags) & left_tags == right_tags
  same[present] <- left[present] == right[present]
  same
}

reshape_wide <- function(data, grouped, ids, period, stubs) {
  variable_arguments(paste(c(period, stubs), collapse = " "), data)
  time <- reshape_payload(data[[period]], period)
  if (combination_kind(data[[period]]) != "numeric" ||
      any(!is.finite(time) | time < 0 | time > .Machine$integer.max | time != trunc(time))) {
    s2r_abort("unsupported_reshape_period", "The j() variable must contain nonnegative integer values.",
              suggestion = "Use a numeric period variable without missing values.")
  }
  period_values <- sort(unique(as.integer(time)))
  observed <- data.frame(group = grouped$group, period = time[grouped$rows])
  if (anyDuplicated(observed)) {
    s2r_abort("duplicate_reshape_period", "The j() variable is not unique within i().", rc = 9L,
              suggestion = "Verify that the i() and j() variables together identify each observation.")
  }
  remaining <- setdiff(names(data), c(ids, period, stubs))
  first_rows <- grouped$rows[grouped$first]
  for (name in remaining) {
    values <- reshape_payload(data[[name]], name)
    if (!all(reshape_equal(values[grouped$rows], values[first_rows[grouped$group]]))) {
      s2r_abort("varying_reshape_constant", paste("Variable is not constant within i():", name),
                rc = 9L, suggestion = "Include the variable among the reshape stubs or remove it.")
    }
  }
  output_names <- as.vector(outer(stubs, period_values, paste0))
  if (anyDuplicated(output_names)) {
    s2r_abort("ambiguous_reshape_stub", "The reshape stubs produce duplicate output variable names.",
              suggestion = "Rename the stubs to avoid overlapping generated names.")
  }
  for (name in output_names) {
    check_new_variable(name, data)
  }
  output <- reshape_frame(data, ids, first_rows)
  for (value in seq_along(period_values)) {
    index <- which(observed$period == period_values[[value]])
    rows <- rep.int(NA_integer_, length(first_rows))
    rows[grouped$group[index]] <- grouped$rows[index]
    for (index in seq_along(stubs)) {
      stub <- stubs[[index]]
      name <- output_names[[(value - 1L) * length(stubs) + index]]
      output[[name]] <- reshape_take(data[[stub]], rows, stub)
    }
  }
  output[remaining] <- reshape_frame(data, remaining, first_rows)
  output
}
