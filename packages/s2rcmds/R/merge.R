command_merge <- function(session, call) {
  arguments <- command_words(call$arguments)
  count <- length(arguments)
  if (count < 4L || arguments[[count - 1L]] != "using") {
    s2r_abort("invalid_merge_syntax", "Expected a merge type, key variables and one using file.",
              suggestion = "Use merge 1:1 key using filename.")
  }
  type <- arguments[[1L]]
  keys <- arguments[seq.int(2L, count - 2L)]
  if (!type %in% c("1:1", "1:m", "m:1") || "_n" %in% keys) {
    s2r_abort("unsupported_merge_type", "This runtime implements keyed 1:1, 1:m and m:1 merges.",
              suggestion = "Use one or more explicit key variables.")
  }
  if (!all(is_variable_name(keys)) || anyDuplicated(keys)) {
    s2r_abort("invalid_merge_keys", "Merge keys must be distinct variable names.",
              suggestion = "Specify exact names for the keys present in both datasets.")
  }

  master <- command_data(session)
  using <- as.data.frame(read_using_dta(arguments[[count]]))
  absent <- setdiff(keys, intersect(names(master), names(using)))
  if (length(absent)) {
    s2r_abort("variable_not_found",
              sprintf("Merge key '%s' is missing from one of the datasets.", absent[[1L]]),
              rc = 111L, suggestion = "Use key variables present in both datasets.")
  }
  marker <- merge_marker(call, master, using)
  selected <- merge_keep_codes(call$option_values$keep)
  key <- merge_keys(master, using, keys)
  rows <- merge_row_indices(key$master, key$using, type)
  codes <- rep.int(3L, length(rows$master))
  codes[is.na(rows$using)] <- 1L
  codes[is.na(rows$master)] <- 2L
  keep <- codes %in% selected
  rows <- lapply(rows, `[`, keep)
  codes <- codes[keep]

  variables <- union(names(master), names(using))
  columns <- lapply(variables, function(variable) {
    align_column(master[[variable]], using[[variable]], rows$master, rows$using, variable)
  })
  names(columns) <- variables
  output <- structure(columns, class = "data.frame", row.names = seq_along(codes))
  label <- c("Master only (1)", "Using only (2)", "Matched (3)")
  if (!is.null(marker)) {
    output[[marker]] <- structure(codes, label = "Matching result from merge",
                                  labels = stats::setNames(seq_len(3L), label))
  }
  output <- combined_dataset_metadata(output, master, list(using))

  sample <- session$e$sample
  if (!is.null(sample)) {
    sample <- sample[rows$master]
    sample[is.na(sample)] <- FALSE
  }
  update_data(session, output)
  if (!is.null(sample)) {
    session$e$sample <- sample
  }
  data.frame(result = label, N = tabulate(codes, nbins = 3L), stringsAsFactors = FALSE)
}

merge_marker <- function(call, master, using) {
  marker <- call$option_values$generate
  if ("nogenerate" %in% call$options) {
    if (!is.null(marker)) {
      s2r_abort("conflicting_merge_options", "generate() and nogenerate cannot be used together.",
                suggestion = "Specify at most one option for the match marker.")
    }
    return(NULL)
  }
  if (is.null(marker)) {
    marker <- "_merge"
  }
  check_new_variable(marker, master)
  check_new_variable(marker, using)
  marker
}

merge_keep_codes <- function(option) {
  if (is.null(option)) {
    return(seq_len(3L))
  }
  words <- strsplit(tolower(trimws(option)), "[[:space:]]+")[[1L]]
  codes <- c("1" = 1L, master = 1L, masters = 1L,
             "2" = 2L, using = 2L, usings = 2L,
             "3" = 3L, match = 3L, matches = 3L, matched = 3L)
  if (!length(words) || any(!words %in% names(codes))) {
    s2r_abort("invalid_merge_keep", "keep() accepts only master, using, match or their numeric codes.",
              suggestion = "For example, use keep(master match) or keep(1 3).")
  }
  unname(codes[words])
}

merge_key_type <- function(value, variable) {
  type <- combination_kind(value)
  if (type == "string") {
    meta <- attr(value, "haven_meta", exact = TRUE)
    if (identical(attr(meta, "type", exact = TRUE), "strL") ||
        any(nchar(enc2utf8(value), type = "bytes") > 2045L, na.rm = TRUE)) {
      s2r_abort("unsupported_merge_key", sprintf("Merge key '%s' is a long string.", variable),
                suggestion = "Use short string or numeric key variables.")
    }
  }
  if (!type %in% c("numeric", "string", "date", "datetime", "time")) {
    s2r_abort("unsupported_merge_key", sprintf("Unsupported type for merge key '%s'.", variable),
              suggestion = "Use short string or numeric key variables.")
  }
  type
}

merge_key_ids <- function(master, using, variable) {
  type <- merge_key_type(master, variable)
  if (type != merge_key_type(using, variable)) {
    s2r_abort("type_mismatch", sprintf("Merge key '%s' has incompatible types.", variable),
              rc = 106L, suggestion = "Use the same kind of key variable in both datasets.")
  }
  if (type == "string") {
    values <- enc2utf8(c(as.character(master), as.character(using)))
    values[is.na(values)] <- ""
    return(match(values, unique(values)))
  }
  values <- c(as.double(master), as.double(using))
  if (any(is.infinite(values))) {
    s2r_abort("unsupported_merge_key", sprintf("Merge key '%s' contains an infinite value.", variable),
              suggestion = "Use finite values or Stata missing values as keys.")
  }
  distinct <- unique(values)
  ids <- match(values, distinct)
  missing <- is.na(values)
  # Base R matching does not distinguish Stata's extended missing values.
  tags <- s2rdta::s2r_missing_tag(values[missing])
  ids[missing] <- length(distinct) + match(tags, c("", letters))
  ids
}

merge_keys <- function(master, using, keys) {
  ids <- lapply(keys, function(key) merge_key_ids(master[[key]], using[[key]], key))
  # Delimit integer identities, not the original string or numeric data.
  ids <- if (length(ids) == 1L || !length(ids[[1L]])) ids[[1L]] else
    do.call(paste, c(ids, list(sep = ":")))
  list(master = ids[seq_len(nrow(master))],
       using = ids[nrow(master) + seq_len(nrow(using))])
}

merge_row_indices <- function(master, using, type) {
  if (type != "m:1" && anyDuplicated(master)) {
    s2r_abort("merge_duplicate_master_keys", "The merge keys do not identify unique master rows.",
              rc = 459L, suggestion = "Resolve duplicate master keys or use m:1 with unique using keys.")
  }
  if (type != "1:m" && anyDuplicated(using)) {
    s2r_abort("merge_duplicate_using_keys", "The merge keys do not identify unique using rows.",
              rc = 459L, suggestion = "Resolve duplicate using keys or use 1:m with unique master keys.")
  }
  first_using <- match(master, using)
  master_for_using <- match(using, master)
  extra <- if (type == "1:m") setdiff(seq_along(using), first_using) else
    which(is.na(master_for_using))
  list(master = c(seq_along(master), master_for_using[extra]),
       using = c(first_using, extra))
}
