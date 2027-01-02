command_words <- function(text) {
  remaining <- trimws(text)
  words <- character()
  while (nzchar(remaining)) {
    match <- regmatches(remaining, regexec(
      '^("[^"]+"|[^[:space:]"]+)(?:[[:space:]]+|$)', remaining, perl = TRUE
    ))[[1L]]
    if (!length(match)) {
      s2r_abort("invalid_command_arguments", "Expected space-separated arguments.",
                suggestion = "Enclose each path containing spaces in double quotes.")
    }
    word <- match[[2L]]
    if (startsWith(word, '"')) {
      word <- substring(word, 2L, nchar(word) - 1L)
    }
    words <- c(words, word)
    remaining <- substring(remaining, nchar(match[[1L]]) + 1L)
  }
  words
}

check_local_dta_path <- function(path) {
  if (grepl("^[A-Za-z][A-Za-z0-9+.-]*://", path) ||
      startsWith(path, "//") || startsWith(path, "\\\\")) {
    s2r_abort("remote_data_unsupported", "This command accepts local DTA filenames.",
              dependency = "file", suggestion = "Use a local copy of the dataset.")
  }
}

read_using_dta <- function(path) {
  check_local_dta_path(path)
  if (!nzchar(tools::file_ext(path))) {
    path <- paste0(path, ".dta")
  }
  if (!file.exists(path) || dir.exists(path)) {
    s2r_abort("file_not_found", paste("DTA file not found:", path), rc = 601L,
              dependency = "file", suggestion = "Check the filename and working directory.")
  }
  tryCatch(s2r_read_dta(path), error = function(error) {
    s2r_abort("invalid_dta", conditionMessage(error), rc = 610L, dependency = "file",
              suggestion = "Check that the file is a DTA version supported by haven.")
  })
}

combination_kind <- function(values) {
  if (is.null(values)) {
    return("absent")
  }
  if (!is.null(dim(values)) || inherits(values, "haven_labelled_spss")) {
    return("unsupported")
  }
  if (inherits(values, "Date")) {
    return("date")
  }
  if (inherits(values, "POSIXct")) {
    return("datetime")
  }
  if (inherits(values, "hms")) {
    return("time")
  }
  if (is.object(values) && !inherits(values, "haven_labelled")) {
    return("unsupported")
  }
  if (is.character(values)) {
    return("string")
  }
  if (typeof(values) %in% c("logical", "integer", "double")) {
    return("numeric")
  }
  "unsupported"
}

align_column <- function(left, right, left_rows, right_rows, variable) {
  kinds <- vapply(list(left, right), combination_kind, character(1))
  present <- unique(kinds[kinds != "absent"])
  if ("unsupported" %in% present) {
    s2r_abort("unsupported_column_type", sprintf("Unsupported column type for '%s'.", variable),
              suggestion = "Use a numeric, string, or supported time column.")
  }
  if (length(present) != 1L) {
    s2r_abort("type_mismatch", sprintf("Column '%s' has incompatible types.", variable),
              rc = 106L, suggestion = "Make the shared column types agree before combining datasets.")
  }
  template <- if (is.null(left)) right else left
  metadata <- attributes(template)
  metadata[["names"]] <- NULL
  if (!is.null(left) && !is.null(right)) {
    units <- function(x) attr(x, "units", exact = TRUE)
    if (present == "time" && !identical(units(left), units(right))) {
      s2r_abort("time_unit_mismatch", sprintf("Time units differ for column '%s'.", variable),
                suggestion = "Convert the time column to the same units before combining datasets.")
    }
  }
  mode <- if (present == "string") "character" else if (is.double(left) || is.double(right)) {
    "double"
  } else if (is.integer(left) || is.integer(right)) {
    "integer"
  } else {
    "logical"
  }
  values <- vector(mode, length(left_rows))
  values[] <- if (mode == "character") "" else NA

  take_left <- !is.null(left) & !is.na(left_rows)
  take_right <- !is.null(right) & !take_left & !is.na(right_rows)
  if (any(take_left)) {
    attributes(left) <- NULL
    values[take_left] <- left[left_rows[take_left]]
  }
  if (any(take_right)) {
    attributes(right) <- NULL
    values[take_right] <- right[right_rows[take_right]]
  }
  if (mode == "character") {
    values[is.na(values)] <- ""
  }
  if (identical(metadata[["s2r_storage"]], "float") && any(take_right)) {
    incoming <- values[take_right]
    if (!identical(as.double(incoming), numeric_storage(incoming, "float"))) {
      metadata[["s2r_storage"]] <- "double"
    }
  }
  if (mode == "double" && is.integer(metadata[["labels"]])) {
    labels <- metadata[["labels"]]
    metadata[["labels"]] <- stats::setNames(as.double(labels), names(labels))
  }
  if (mode == "double" && inherits(template, "haven_labelled")) {
    classes <- metadata[["class"]]
    classes[classes %in% c("logical", "integer")] <- "double"
    metadata[["class"]] <- classes
  }
  attributes(values) <- metadata
  values
}
