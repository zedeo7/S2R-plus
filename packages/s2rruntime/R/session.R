s2r_session <- function(version = 19, output_dir = NULL) {
  validate_version(version)
  if (!is.null(output_dir)) {
    stopifnot(is.character(output_dir), length(output_dir) == 1L,
              !is.na(output_dir), nzchar(output_dir),
              !startsWith(output_dir, "//"), !startsWith(output_dir, "\\\\"),
              !grepl("^[A-Za-z][A-Za-z0-9+.-]*://", output_dir), dir.exists(output_dir))
    output_dir <- normalizePath(output_dir, winslash = "/", mustWork = TRUE)
    if (startsWith(output_dir, "//")) {
      stop("output_dir must be a local directory.", call. = FALSE)
    }
  }
  session <- new.env(parent = emptyenv())
  session$data <- NULL
  session$data_changed <- FALSE
  session$r <- list()
  session$e <- list()
  session$locals <- new.env(parent = emptyenv())
  session$globals <- new.env(parent = emptyenv())
  session$registry <- new.env(parent = emptyenv())
  session$programs <- new.env(parent = emptyenv())
  session$program_frame <- NULL
  session$version <- version
  session$active_version <- version
  session$settings <- list(type = "float", more = TRUE, level = 95)
  session$output_dir <- output_dir
  session$rc <- 0L
  session$capture_rc <- 0L
  session$group_rows <- NULL
  register_language_commands(session)
  class(session) <- "s2r_session"
  session
}

validate_version <- function(version) {
  if (!is.numeric(version) || length(version) != 1L || !is.finite(version) ||
      version < 1 || version >= 20) {
    s2r_abort("unsupported_version", "The requested Stata version is outside the runtime range.",
              stage = "dispatch", suggestion = "Use a version number from 1 up to 19.x.")
  }
  invisible(version)
}

s2r_register <- function(session, name, handler, options = character(),
                         allow_by = FALSE, select_rows = TRUE, version = c(1, 20),
                         option_arguments = character()) {
  stopifnot(is.environment(session), is.character(name), length(name) == 1L,
            grepl("^[a-z][a-z0-9_]*$", name), is.function(handler),
            is.character(options), !anyNA(options), !anyDuplicated(options),
            all(grepl("^[a-z][a-z0-9_]*$", options)),
            is.character(option_arguments), !anyDuplicated(option_arguments),
            all(option_arguments %in% options),
            is.logical(allow_by), length(allow_by) == 1L, !is.na(allow_by),
            is.logical(select_rows), length(select_rows) == 1L, !is.na(select_rows),
            !allow_by || select_rows, is.numeric(version), length(version) == 2L,
            all(is.finite(version)), version[1L] <= version[2L])
  if (exists(name, envir = session$registry, inherits = FALSE)) {
    stop(sprintf("Command '%s' is already registered.", name), call. = FALSE)
  }
  assign(name, list(handler = handler, options = options, allow_by = allow_by,
                    option_arguments = option_arguments,
                    select_rows = select_rows, version = version), envir = session$registry)
  invisible(session)
}

register_language_commands <- function(session) {
  s2r_register(session, "local", function(session, call) set_macro(session, call, FALSE),
               select_rows = FALSE)
  s2r_register(session, "global", function(session, call) set_macro(session, call, TRUE),
               select_rows = FALSE)
  s2r_register(session, "version", function(session, call) {
    set_version(session, call$arguments)
  }, select_rows = FALSE)
  s2r_register(session, "set", set_setting, select_rows = FALSE)
  s2r_register(session, "display", display_expression, select_rows = FALSE)
  s2r_register(session, "program", program_command, select_rows = FALSE)
  s2r_register(session, "args", program_args, select_rows = FALSE)
  s2r_register(session, "syntax", program_syntax, select_rows = FALSE)
  s2r_register(session, "return", function(session, call) program_return(session, call, "r"),
               select_rows = FALSE)
  s2r_register(session, "ereturn", function(session, call) program_return(session, call, "e"),
               select_rows = FALSE)
}

scalar_rows <- function(session) {
  if (is.null(session$data) || nrow(as.data.frame(session$data)) == 0L) integer() else 1L
}

display_expression <- function(session, call) {
  value <- s2r_eval(call$arguments, session, scalar_rows(session),
                    call$arguments_span, call$macros, call$arguments_positions)
  if (length(value) != 1L) {
    s2r_abort("non_scalar_display", "Display requires one scalar value.",
              suggestion = "Use a literal, returned scalar or a variable with at least one observation.")
  }
  value
}

set_version <- function(session, text) {
  if (!grepl("^[0-9]+(?:[.][0-9]+)?$", text, perl = TRUE)) {
    s2r_abort("invalid_version", "Expected a numeric Stata version.",
              suggestion = "Specify a version number, for example version 17.")
  }
  version <- as.numeric(text)
  validate_version(version)
  session$version <- version
  invisible(NULL)
}

set_setting <- function(session, call) {
  parts <- strsplit(trimws(call$arguments), "[[:space:]]+")[[1L]]
  if (length(parts) != 2L) {
    s2r_abort("invalid_setting", "Expected a setting name and one value.",
              suggestion = "Use set more on/off, set type float/double, set level # or set version #.")
  }
  name <- parts[[1L]]
  value <- parts[[2L]]
  if (name == "version") {
    return(set_version(session, value))
  }
  if (name == "level") {
    if (!grepl("^[0-9]+([.][0-9]{1,2})?$", value) ||
        as.numeric(value) < 10 || as.numeric(value) > 99.99) {
      s2r_abort("invalid_level", "Confidence level must be from 10 through 99.99.",
                suggestion = "Use up to two decimal places, for example set level 95.")
    }
    session$settings$level <- as.numeric(value)
    return(invisible(NULL))
  }
  if (name == "more" && value %in% c("on", "off")) {
    session$settings$more <- value == "on"
  } else if (name == "type" && value %in% c("float", "double")) {
    session$settings$type <- value
  } else {
    s2r_abort("unsupported_setting", sprintf("Setting '%s %s' is outside the implemented subset.", name, value),
              suggestion = "Use set more on/off, set type float/double, set level # or set version #.")
  }
  invisible(NULL)
}

set_macro <- function(session, call, global) {
  assignment <- regmatches(call$arguments, regexec(
    "^([A-Za-z_][A-Za-z0-9_]*)(.*)$", call$arguments, perl = TRUE
  ))[[1L]]
  if (length(assignment) == 0L) {
    s2r_abort("invalid_macro_name", "Expected a macro name.",
              suggestion = "Use a simple name starting with a letter or underscore.")
  }
  value <- trimws(assignment[[3L]])
  if (nzchar(assignment[[3L]]) && !grepl("^[[:space:]=:]", assignment[[3L]])) {
    s2r_abort("invalid_macro_assignment", "Expected whitespace or an assignment after the macro name.")
  }
  if (startsWith(value, ":")) {
    value <- s2rparser::s2r_macro_function(substring(value, 2L), session$locals, session$globals,
                                         call$span, call$macros)
  } else if (startsWith(value, "=")) {
    evaluated <- s2r_eval(trimws(substring(value, 2L)), session, scalar_rows(session),
                          macros = call$macros)
    if (length(evaluated) != 1L) {
      s2r_abort("non_scalar_macro_expression", "A macro expression must produce one scalar value.",
                suggestion = "Use a literal or a scalar returned result in the macro expression.")
    }
    value <- if (is.numeric(evaluated) && is.na(evaluated)) {
      paste0(".", s2rdta::s2r_missing_tag(evaluated))
    } else if (is.numeric(evaluated)) {
      format(evaluated, digits = 16L, trim = TRUE, decimal.mark = ".")
    } else {
      evaluated
    }
  } else if (grepl('^"[^"]*"$', value)) {
    value <- substring(value, 2L, nchar(value) - 1L)
  } else if (startsWith(value, '`"') && endsWith(value, "\"'")) {
    expression <- s2rparser::s2r_parse_expression(value, macros = call$macros)
    if (!identical(expression$type, "literal") || !is.character(expression$value)) {
      s2r_abort("invalid_macro_assignment", "Expected one compound-quoted string.")
    }
    value <- expression$value
  }
  scope <- if (global) session$globals else session$locals
  assign(assignment[[2L]], value, envir = scope)
  invisible(NULL)
}
