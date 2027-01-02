command_append <- function(session, call) {
  words <- command_words(call$arguments)
  if (length(words) < 2L || words[[1L]] != "using") {
    s2r_abort("invalid_append_syntax", "Append expects one or more local DTA filenames after using.",
              suggestion = "Use append using file1.dta, or quote paths that contain spaces.")
  }

  paths <- words[-1L]
  data <- if (is.null(session$data)) NULL else as.data.frame(session$data)
  master_size <- if (is.null(data)) 0L else nrow(data)
  sizes <- integer(length(paths))
  for (i in seq_along(paths)) {
    incoming <- as.data.frame(read_using_dta(paths[[i]]))
    sizes[[i]] <- nrow(incoming)
    data <- if (is.null(data)) incoming else append_frames(data, incoming)
  }

  source_name <- call$option_values$generate
  if (!is.null(source_name)) {
    check_new_variable(source_name, data)
    data[[source_name]] <- rep.int(seq.int(0L, length(paths)), c(master_size, sizes))
  }
  estimate <- session$e
  if (!is.null(estimate$sample)) {
    estimate$sample <- c(estimate$sample, rep.int(FALSE, sum(sizes)))
  }
  update_data(session, data)
  session$e <- estimate
  invisible(NULL)
}

append_frames <- function(master, incoming) {
  columns <- union(names(master), names(incoming))
  left_rows <- c(seq_len(nrow(master)), rep.int(NA_integer_, nrow(incoming)))
  right_rows <- c(rep.int(NA_integer_, nrow(master)), seq_len(nrow(incoming)))
  values <- lapply(columns, function(column) {
    align_column(master[[column]], incoming[[column]], left_rows, right_rows, column)
  })
  names(values) <- columns
  result <- structure(values, class = "data.frame", row.names = seq_along(left_rows))
  combined_dataset_metadata(result, master, list(incoming))
}
