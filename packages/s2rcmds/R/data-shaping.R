# Additional data shaping commands: sort, keep, drop and count.

stata_sort_key <- function(values) {
  if (is.numeric(values) || is.logical(values)) {
    values <- as.double(values)
    ranks <- match(s2rdta::s2r_missing_tag(values), c("", letters), nomatch = 0L)
    known <- values[!is.na(values)]
    levels <- sort(unique(known))
    key <- match(values, levels)
    key[ranks > 0L] <- length(levels) + ranks[ranks > 0L]
    return(key)
  }
  values <- as.character(values)
  enc2utf8(replace(values, is.na(values), ""))
}

subset_data_columns <- function(session, columns) {
  data <- command_data(session)
  metadata <- s2rdta::s2r_data_metadata(s2rdta::s2r_data(data))$dataset
  subset <- data[, columns, drop = FALSE]
  row.names(subset) <- row.names(data)
  for (name in names(metadata)) {
    attr(subset, name) <- metadata[[name]]
  }
  session$data <- s2rdta::s2r_data(subset)
  session$data_changed <- TRUE
  invisible(NULL)
}

subset_data_rows <- function(session, rows) {
  data <- command_data(session)
  snapshot <- s2rdta::s2r_data_metadata(s2rdta::s2r_data(data))
  metadata <- snapshot$dataset
  subset <- data[rows, , drop = FALSE]
  row.names(subset) <- NULL
  for (name in names(metadata)) {
    attr(subset, name) <- metadata[[name]]
  }
  for (name in names(subset)) {
    column_attributes <- snapshot$columns[[name]]
    if (!is.null(column_attributes)) {
      column_attributes[["names"]] <- NULL
      attributes(subset[[name]]) <- column_attributes
    }
  }
  if (!is.null(session$e$sample) && length(session$e$sample) == nrow(data)) {
    session$e$sample <- session$e$sample[rows]
  }
  session$data <- s2rdta::s2r_data(subset)
  session$data_changed <- TRUE
  invisible(NULL)
}

row_qualification <- function(call) {
  !is.null(call$if_text) || !is.null(call$in_text)
}

command_sort <- function(session, call) {
  data <- command_data(session)
  variables <- variable_arguments(call$arguments, data)
  if (!length(variables)) {
    s2r_abort("missing_sort_variables", "sort needs at least one variable.",
              suggestion = "Use sort followed by one or more variable names.")
  }
  if (anyDuplicated(variables)) {
    s2r_abort("duplicate_sort_variable", "Sort variables must be distinct.",
              suggestion = "List each sort variable once, in the desired priority order.")
  }
  keys <- lapply(data[variables], stata_sort_key)
  ordering <- do.call(order, c(unname(keys), list(method = "radix")))
  if (!identical(ordering, seq_len(nrow(data)))) {
    subset_data_rows(session, ordering)
  }
  invisible(NULL)
}

command_keep <- function(session, call) {
  data <- command_data(session)
  arguments <- trimws(call$arguments)
  if (row_qualification(call)) {
    if (nzchar(arguments)) {
      s2r_abort("unsupported_keep_syntax", "keep cannot combine a variable list with if or in in this subset.",
                suggestion = "Use either keep varlist or keep if/in.")
    }
    subset_data_rows(session, call$rows)
    return(invisible(NULL))
  }
  if (!nzchar(arguments)) {
    s2r_abort("missing_keep_variables", "keep needs a variable list or an if/in condition.",
              suggestion = "Use keep varlist for columns or keep if condition for rows.")
  }
  variables <- unique(variable_arguments(arguments, data))
  subset_data_columns(session, names(data)[names(data) %in% variables])
  invisible(NULL)
}

command_drop <- function(session, call) {
  data <- command_data(session)
  arguments <- trimws(call$arguments)
  if (row_qualification(call)) {
    if (nzchar(arguments)) {
      s2r_abort("unsupported_drop_syntax", "drop cannot combine a variable list with if or in in this subset.",
                suggestion = "Use either drop varlist or drop if/in.")
    }
    kept <- setdiff(seq_len(nrow(data)), call$rows)
    subset_data_rows(session, kept)
    return(invisible(NULL))
  }
  if (!nzchar(arguments)) {
    s2r_abort("missing_drop_variables", "drop needs a variable list or an if/in condition.",
              suggestion = "Use drop varlist for columns or drop if condition for rows.")
  }
  variables <- unique(variable_arguments(arguments, data))
  kept <- setdiff(names(data), variables)
  if (!length(kept)) {
    s2r_abort("cannot_drop_all_variables", "drop cannot remove every variable from the dataset.",
              suggestion = "Leave at least one variable in the dataset.")
  }
  subset_data_columns(session, kept)
  invisible(NULL)
}

command_count <- function(session, call) {
  data <- command_data(session)
  if (nzchar(trimws(call$arguments))) {
    s2r_abort("unsupported_count_syntax", "count accepts only if/in qualifiers in this subset.",
              suggestion = "Use count, count if condition or count in range.")
  }
  count <- length(call$rows)
  session$r <- list(N = as.double(count))
  count
}
