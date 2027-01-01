script_result <- function(session, diagnostics, log, rc) {
  structure(list(
    ok = rc == 0L,
    rc = rc,
    capture_rc = session$capture_rc,
    data = session$data,
    r = session$r,
    e = session$e,
    diagnostics = diagnostics,
    log = log,
    version = session$version,
    settings = session$settings
  ), class = "s2r_result")
}

file_statement <- function(path) {
  list(span = list(file = path, line = 1L, column = 1L, end_line = 1L, end_column = 1L))
}

s2r_execute_file <- function(session, path, stop_on_error = TRUE) {
  stopifnot(inherits(session, "s2r_session"), is.character(path),
            length(path) == 1L, !is.na(path), nzchar(path))
  source <- tryCatch({
    if (startsWith(path, "//") || startsWith(path, "\\\\") ||
        grepl("^[A-Za-z][A-Za-z0-9+.-]*://", path) ||
        !file.exists(path) || dir.exists(path)) {
      s2r_abort("script_not_found", "The local script file was not found.", rc = 601L,
                stage = "frontend", dependency = "file", suggestion = "Check the local .do file path.")
    }
    size <- file.size(path)
    bytes <- withCallingHandlers(
      readBin(path, what = "raw", n = size + 1),
      warning = function(warning) stop(conditionMessage(warning), call. = FALSE)
    )
    if (length(bytes) != size) {
      s2r_abort("script_read_failed", "The script size changed while it was being read.", rc = 603L,
                stage = "frontend", dependency = "file", suggestion = "Read the script after saving it.")
    }
    if (any(bytes == as.raw(0L))) {
      s2r_abort("script_contains_nul", "The script contains an embedded NUL byte.", rc = 198L,
                stage = "frontend", dependency = "file", suggestion = "Save the script as UTF-8 text.")
    }
    text <- rawToChar(bytes)
    if (!validUTF8(text)) {
      s2r_abort("invalid_script_encoding", "The script is not valid UTF-8 text.", rc = 198L,
                stage = "frontend", dependency = "file", suggestion = "Save the script as UTF-8 text.")
    }
    Encoding(text) <- "UTF-8"
    text
  }, s2r_runtime_error = identity, error = function(error) {
    structure(list(message = conditionMessage(error), call = NULL, reason = "script_read_failed",
                   rc = 603L, stage = "frontend", dependency = "file",
                   suggestion = "Check that the local script is readable as UTF-8."),
              class = c("s2r_runtime_error", "error", "condition"))
  })
  if (inherits(source, "condition")) {
    failure <- diagnostic(source, file_statement(path), session)
    session$rc <- failure$rc
    return(script_result(session, list(failure), list(), failure$rc))
  }
  s2r_execute(session, source, path, stop_on_error)
}

s2r_execute <- function(session, lines, file = "<text>", stop_on_error = TRUE) {
  stopifnot(inherits(session, "s2r_session"), is.logical(stop_on_error),
            length(stop_on_error) == 1L, !is.na(stop_on_error))
  statements <- tryCatch(s2rparser::s2r_parse_script(lines, file), s2r_parse_error = identity)
  if (inherits(statements, "s2r_parse_error")) {
    failure <- diagnostic(statements, file_statement(file), session)
    session$rc <- failure$rc
    return(script_result(session, list(failure), list(), failure$rc))
  }
  outer_locals <- session$locals
  outer_version <- session$version
  outer_active_version <- session$active_version
  session$locals <- new.env(parent = emptyenv())
  on.exit({
    session$locals <- outer_locals
    session$version <- outer_version
    session$active_version <- outer_active_version
  })
  diagnostics <- list()
  log <- list()
  status <- 0L
  for (statement in statements) {
    event <- execute_statement(session, statement)
    if (is.null(event)) {
      next
    }
    log[[length(log) + 1L]] <- event$log
    session$rc <- event$log$rc
    if (!is.null(event$diagnostic)) {
      diagnostics[[length(diagnostics) + 1L]] <- event$diagnostic
      if (!event$diagnostic$captured) {
        if (status == 0L) {
          status <- event$diagnostic$rc
        }
        if (stop_on_error) {
          break
        }
      }
    }
  }
  script_result(session, diagnostics, log, status)
}

execute_statement <- function(session, statement) {
  expanded <- statement
  call <- NULL
  warnings <- character()
  outcome <- tryCatch(
    withCallingHandlers({
      expanded <- s2rparser::s2r_expand_macros(statement, session$locals, session$globals)
      call <- s2rparser::s2r_parse_command(expanded)
      if (is.null(call)) {
        return(NULL)
      }
      call$version <- call$version %or% session$version
      validate_version(call$version)
      dispatch_command(session, call)
    }, warning = function(warning) {
      warnings <<- c(warnings, conditionMessage(warning))
      invokeRestart("muffleWarning")
    }),
    error = identity
  )
  failure <- NULL
  prefixes <- call$prefixes %or% if (inherits(outcome, "s2r_parse_error")) outcome$prefixes
  capture <- "capture" %in% prefixes
  quiet <- capture || "quietly" %in% prefixes
  raw_rc <- 0L
  if (inherits(outcome, "error")) {
    captured <- capture && inherits(outcome, c("s2r_runtime_error", "s2r_parse_error"))
    failure <- diagnostic(outcome, call %or% expanded, session, captured)
    raw_rc <- failure$rc
  }
  if (capture) {
    session$capture_rc <- raw_rc
  }
  version <- call$version %or% session$version
  list(
    diagnostic = failure,
    log = list(
      name = call$name,
      span = call$span %or% statement$span,
      macros = call$macros %or% expanded$macros %or% list(),
      version = version,
      quiet = quiet,
      captured = !is.null(failure) && failure$captured,
      command_rc = raw_rc,
      rc = if (!is.null(failure) && !failure$captured) raw_rc else 0L,
      warnings = if (!quiet) warnings else character(),
      output = if (!quiet && is.null(failure)) outcome
    )
  )
}

print.s2r_result <- function(x, ...) {
  if (x$ok) {
    cat(sprintf("S2R+ script completed (%d statements).\n", length(x$log)))
  } else {
    failure <- Filter(function(issue) !issue$captured, x$diagnostics)[[1L]]
    span <- failure$span
    cat(sprintf("S2R+ script failed at %s:%s:%s (r(%d)): %s\n",
                span$file, span$line, span$column, failure$rc, failure$message))
  }
  invisible(x)
}
