record_log_entry <- function(session, event, diagnostic) {
  log <- session$text_log
  if (!isTRUE(log$enabled) || is.null(event$name) || identical(event$name, "log")) return(invisible(NULL))
  output <- if (is.null(event$output)) character() else utils::capture.output(print(event$output))
  summary <- c(sprintf(". %s (%s:%s)", event$name, basename(event$span$file), event$span$line),
               output, event$warnings)
  if (!is.null(diagnostic) && !isTRUE(diagnostic$captured)) {
    summary <- c(summary, diagnostic$message, sprintf("r(%s)", diagnostic$rc))
  }
  log$lines[[length(log$lines) + 1L]] <- paste0(paste(summary, collapse = "\n"), "\n")
  session$text_log <- log
  invisible(NULL)
}

command_log <- function(session, call) {
  words <- command_words(call$arguments)
  action <- if (length(words)) words[[1L]] else ""
  log <- session$text_log
  if (action == "using" && length(words) == 2L) {
    if (!is.null(log)) {
      s2r_abort("log_already_open", "Close the current log before opening another.", rc = 604L,
                dependency = "file")
    }
    path <- authorized_output_path(session, words[[2L]], ".log")
    if (!"text" %in% call$options && tolower(tools::file_ext(path)) == "smcl") {
      s2r_abort("unsupported_log_format", "SMCL is outside this log subset.",
                dependency = "file", suggestion = "Use a .log filename for plain UTF-8 output.")
    }
    replace <- "replace" %in% call$options
    if (!replace && file.exists(path)) {
      s2r_abort("output_already_exists", "The log filename already exists.", rc = 602L,
                dependency = "file", suggestion = "Use a new filename or the replace option.")
    }
    session$text_log <- list(filename = words[[2L]], enabled = TRUE, replace = replace, lines = list())
    session$log_sink <- record_log_entry
  } else if (length(words) == 1L && action %in% c("on", "off", "close") && !length(call$options)) {
    if (is.null(log)) {
      s2r_abort("log_not_open", "There is no open log.", rc = 606L, dependency = "file")
    }
    if (action == "close") {
      path <- authorized_output_path(session, log$filename, ".log")
      publish_text_output(path, unlist(log$lines, use.names = FALSE), log$replace)
      session$text_log <- NULL
      session$log_sink <- NULL
    } else {
      session$text_log$enabled <- action == "on"
    }
  } else {
    s2r_abort("unsupported_log_syntax", "Use log using filename, log on, log off, or log close.",
              dependency = "file", suggestion = "Choose plain text and an authorized local output directory.")
  }
  invisible(NULL)
}
