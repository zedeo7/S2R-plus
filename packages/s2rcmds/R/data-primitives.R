command_save <- function(session, call) {
  words <- command_words(call$arguments)
  if (length(words) != 1L) {
    s2r_abort("invalid_save_syntax", "save needs one output filename.",
              suggestion = "Use save filename, with replace only to overwrite an existing file.")
  }
  command_data(session)
  path <- authorized_output_path(session, words[[1L]], ".dta")
  overwrite <- "replace" %in% call$options
  if (!overwrite && file.exists(path) && !dir.exists(path)) {
    s2r_abort("file_already_exists", "The DTA output file already exists.", rc = 602L,
              dependency = "file", suggestion = "Choose a new name or use replace.")
  }
  tryCatch(s2rdta::s2r_write_dta(session$data, path, version = 14L, overwrite = overwrite),
           error = function(error) {
             s2r_abort("save_failed", conditionMessage(error), rc = 603L,
                       dependency = "file", suggestion = "Check the output filename and directory permissions.")
           })
  session$data_changed <- FALSE
  invisible(NULL)
}

description_value <- function(column, field, fallback = "") {
  value <- attr(column, field, exact = TRUE)
  if (is.null(value)) fallback else value
}

describe_columns <- function(data, selected) {
  columns <- data[selected]
  storage_type <- function(column) {
    metadata <- attr(column, "haven_meta", exact = TRUE)
    type <- attr(metadata, "type", exact = TRUE)
    if (!is.null(type)) return(as.character(type))
    description_value(column, "s2r_storage", typeof(column))
  }
  display_format <- function(column) {
    metadata <- attr(column, "haven_meta", exact = TRUE)
    format <- attr(metadata, "format", exact = TRUE)
    if (!is.null(format)) return(as.character(format))
    description_value(column, "format.stata")
  }
  out <- data.frame(
    variable = selected,
    storage = vapply(columns, storage_type, character(1), USE.NAMES = FALSE),
    format = vapply(columns, display_format, character(1), USE.NAMES = FALSE),
    label = vapply(columns, description_value, character(1), field = "label", USE.NAMES = FALSE),
    stringsAsFactors = FALSE
  )
  out$value_labels <- lapply(columns, attr, which = "labels", exact = TRUE)
  out
}

command_describe <- function(session, call) {
  words <- command_words(call$arguments)
  count <- length(words)
  using <- count >= 2L && identical(words[[count - 1L]], "using")
  data <- if (using) {
    as.data.frame(read_using_dta(words[[count]]))
  } else {
    command_data(session)
  }
  if (using) {
    words <- words[seq_len(count - 2L)]
  }
  selected <- if (!length(words) || identical(words, "_all")) {
    names(data)
  } else {
    unique(variable_arguments(paste(words, collapse = " "), data))
  }
  info <- list(N = as.double(nrow(data)), k = as.double(ncol(data)),
               datalabel = description_value(data, "label"),
               changed = as.double(!using && isTRUE(session$data_changed)))
  if ("varlist" %in% call$options) {
    info$varlist <- paste(names(data), collapse = " ")
  }
  session$r <- info
  if (!"short" %in% call$options) {
    info$variables <- describe_columns(data, selected)
  }
  info
}

command_list <- function(session, call) {
  data <- command_data(session)
  variables <- if (call$arguments %in% c("", "_all")) {
    names(data)
  } else {
    unique(variable_arguments(call$arguments, data))
  }
  subset <- data[call$rows, variables, drop = FALSE]
  row.names(subset) <- if ("noobs" %in% call$options) NULL else call$rows
  subset
}

command_rename <- function(session, call) {
  data <- command_data(session)
  groups <- regmatches(call$arguments, regexec(
    "^\\(([^()]+)\\)[[:space:]]*\\(([^()]+)\\)$", call$arguments
  ))[[1L]]
  if (length(groups)) {
    old <- command_words(trimws(groups[[2L]]))
    new <- command_words(trimws(groups[[3L]]))
  } else {
    arguments <- command_words(call$arguments)
    old <- arguments[seq_len(min(1L, length(arguments)))]
    new <- arguments[-1L]
  }
  if (!length(old) || length(new) != length(old) ||
      anyDuplicated(old) || anyDuplicated(new)) {
    s2r_abort("invalid_rename_syntax", "rename needs equally sized distinct lists of names.",
              suggestion = "Specify rename old new or rename (old1 old2) (new1 new2).")
  }
  variable_arguments(paste(old, collapse = " "), data)
  unchanged <- data[setdiff(names(data), old)]
  for (name in new) {
    check_new_variable(name, unchanged)
  }
  if (!identical(old, new)) {
    names(data)[match(old, names(data))] <- new
    update_data(session, data)
    rename_estimate_variables(session, stats::setNames(new, old))
  }
  invisible(NULL)
}
