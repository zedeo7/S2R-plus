group_for_call <- function(session, call, frame) {
  all_rows <- seq_len(nrow(frame) %or% 0L)
  if (is.null(call$by)) {
    return(list(rows = list(all_rows), names = character()))
  }
  keys <- strsplit(call$by, "[[:space:]]+")[[1L]]
  if (!length(keys) || !all(grepl("^[A-Za-z_][A-Za-z0-9_]*$", keys)) ||
      anyDuplicated(keys)) {
    s2r_abort("unsupported_by_syntax", "This by clause is outside the implemented subset.",
              stage = "dispatch", suggestion = "Use by or bysort with a list of distinct variable names.")
  }
  unknown <- setdiff(keys, names(frame))
  if (length(unknown)) {
    s2r_abort("unknown_by_variable", sprintf("Grouping variable '%s' was not found.", unknown[[1L]]),
              rc = 111L, stage = "dispatch", suggestion = "Check the grouping variable names.")
  }
  if (!length(all_rows)) {
    s2r_abort("no_observations", "No observations are available for grouping.",
              rc = 2000L, stage = "dispatch", suggestion = "Load data with observations.")
  }
  ordering <- do.call(order, c(unname(lapply(frame[keys], sort_key)), list(method = "radix")))
  if (!identical(ordering, all_rows)) {
    if (!isTRUE(call$by_sort)) {
      s2r_abort("not_sorted", "The data are not sorted by the grouping variables.", rc = 5L,
                stage = "dispatch", suggestion = "Use bysort with these grouping variables.")
    }
    reordered <- frame[ordering, , drop = FALSE]
    metadata <- s2rdta::s2r_data_metadata(session$data)$dataset
    for (name in names(metadata)) {
      attr(reordered, name) <- metadata[[name]]
    }
    session$data <- s2rdta::s2r_data(reordered)
    if (length(session$e$sample) == length(all_rows)) {
      session$e$sample <- session$e$sample[ordering]
    }
    session$data_changed <- TRUE
    frame <- as.data.frame(session$data)
  }
  first <- all_rows[-length(all_rows)]
  second <- all_rows[-1L]
  different <- lapply(frame[keys], function(values) {
    values <- expression_value(values)
    compare_values(values[first], values[second]) != 0L
  })
  group_ids <- cumsum(c(TRUE, Reduce(`|`, different)))
  list(rows = unname(split(all_rows, group_ids)), names = keys)
}

sort_key <- function(values) {
  values <- expression_value(values)
  if (is.numeric(values)) {
    ranks <- missing_rank(values)
    known <- values[!is.na(values)]
    levels <- sort(unique(known))
    key <- match(values, levels)
    key[ranks > 0L] <- length(levels) + ranks[ranks > 0L]
    return(key)
  }
  enc2utf8(values)
}

qualify_rows <- function(session, call, base_rows) {
  rows <- base_rows
  if (!is.null(call$in_text)) {
    rows <- in_range(base_rows, call$in_text)
  }
  if (!is.null(call$if_text)) {
    selected <- truth(s2r_eval(call$if_text, session, rows, call$if_span,
                               call$macros, call$if_positions))
    rows <- rows[rep_len(selected, length(rows))]
  }
  rows
}

in_range <- function(rows, qualifier) {
  bounds <- regmatches(qualifier, regexec(
    "^([fFlL]|-?[0-9]+)(?:[[:space:]]*/[[:space:]]*([fFlL]|-?[0-9]+))?$",
    trimws(qualifier), perl = TRUE
  ))[[1L]]
  count <- length(rows)
  invalid_range <- function() {
    s2r_abort("invalid_observation_range", "The in qualifier specifies an invalid observation range.",
              stage = "dispatch", suggestion = "Use existing observation numbers or a range such as f/l.")
  }
  if (!length(bounds)) {
    invalid_range()
  }
  bounds <- bounds[-1L]
  if (!nzchar(bounds[[2L]])) {
    bounds[[2L]] <- bounds[[1L]]
  }
  bounds <- vapply(tolower(bounds), function(bound) {
    if (bound == "f") {
      return(1)
    }
    if (bound == "l") {
      return(as.double(count))
    }
    index <- as.double(bound)
    if (index < 0) count + 1 + index else index
  }, numeric(1L), USE.NAMES = FALSE)
  if (bounds[[1L]] < 1L || bounds[[2L]] > count || bounds[[1L]] > bounds[[2L]]) {
    invalid_range()
  }
  rows[seq.int(bounds[[1L]], bounds[[2L]])]
}
