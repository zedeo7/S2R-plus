define_local_program <- function(session, statement, call) {
  name <- trimws(sub("^define[[:space:]]+", "", call$args))
  if (!grepl("^[a-z][a-z0-9_]{0,31}$", name) || !is.null(call$by) ||
      !is.null(call$if_text) || !is.null(call$in_text)) {
    s2r_abort("invalid_program_definition", "Expected one lowercase local program name.",
              suggestion = "Use program define name, optionally followed by rclass or eclass.")
  }
  kind <- call$options
  if (!kind %in% c("", "rclass", "eclass")) {
    s2r_abort("unsupported_program_class", "Use rclass or eclass for a local program that returns results.")
  }
  if (exists(name, envir = session$registry, inherits = FALSE) ||
      exists(name, envir = session$programs, inherits = FALSE) ||
      name %in% c("if", "else", "foreach", "forvalues", "while", "end")) {
    s2r_abort("program_already_defined", sprintf("Program name '%s' is already in use.", name),
              rc = 110L, suggestion = "Drop an existing local definition or choose a different name.")
  }
  assign(name, list(kind = kind, body = statement$body), envir = session$programs)
  invisible(NULL)
}

program_command <- function(session, call) {
  parts <- language_words(call$arguments)
  if (identical(parts, "list")) {
    return(ls(session$programs, all.names = TRUE))
  }
  if (length(parts) != 2L || parts[[1L]] != "drop") {
    s2r_abort("unsupported_program_command", "Use program define, program drop or program list.")
  }
  name <- parts[[2L]]
  if (name == "_all") {
    rm(list = ls(session$programs, all.names = TRUE), envir = session$programs)
  } else if (exists(name, envir = session$programs, inherits = FALSE)) {
    rm(list = name, envir = session$programs)
  } else {
    s2r_abort("program_not_found", sprintf("Local program '%s' is not defined.", name), rc = 111L)
  }
  invisible(NULL)
}

run_local_program <- function(session, call, child, budget, quiet) {
  if (!is.null(call$by)) {
    s2r_abort("unsupported_program_prefix", "Local programs do not implement byable().")
  }
  if (budget$program_depth >= 32L) {
    s2r_abort("program_nesting_limit", "Local program calls can nest at most 32 levels.",
              stage = "dispatch", suggestion = "Check for accidental recursion.")
  }
  program <- session$programs[[call$name]]
  frame <- new.env(parent = emptyenv())
  frame$call <- call
  frame$kind <- program$kind
  frame$returns <- list()
  frame$words <- language_words(call$raw_arguments)
  previous <- list(locals = session$locals, frame = session$program_frame,
                   version = session$version, active_version = session$active_version,
                   r = session$r)
  budget$program_depth <- budget$program_depth + 1L
  session$program_frame <- frame
  session$locals <- new.env(parent = emptyenv())
  session$version <- call$version
  session$active_version <- call$version
  on.exit({
    session$program_frame <- previous$frame
    session$locals <- previous$locals
    session$version <- previous$version
    session$active_version <- previous$active_version
    budget$program_depth <- budget$program_depth - 1L
    session$r <- if (child$rc == 0L && identical(program$kind, "rclass")) frame$returns else previous$r
  })
  assign("0", call$raw_arguments, envir = session$locals)
  for (i in seq_along(frame$words)) {
    assign(as.character(i), frame$words[[i]], envir = session$locals)
  }
  execute_nodes(session, program$body, child, budget, stop_on_error = TRUE, quiet = quiet)
  invisible(NULL)
}

require_program_frame <- function(session) {
  frame <- session$program_frame
  if (is.null(frame)) {
    s2r_abort("program_context_required", "This command is only available inside a local program.",
              suggestion = "Place it between program define and end.")
  }
  frame
}

program_args <- function(session, call) {
  frame <- require_program_frame(session)
  names <- language_words(call$arguments)
  if (!length(names) ||
      !all(grepl(paste0("^", language_macro_name, "$"), names)) || anyDuplicated(names)) {
    s2r_abort("invalid_args", "Specify distinct names for positional argument macros.")
  }
  values <- frame$words[seq_along(names)]
  values[is.na(values)] <- ""
  list2env(stats::setNames(as.list(values), names), envir = session$locals)
  invisible(NULL)
}

parse_syntax_options <- function(text, optional) {
  options <- list()
  while (nzchar(text)) {
    match <- regmatches(text, regexec(
      "^([A-Za-z][A-Za-z0-9_]*)(?:\\(([^()]+)\\))?(?:[[:space:]]+|$)", text, perl = TRUE
    ))[[1L]]
    if (!length(match)) {
      s2r_abort("unsupported_syntax_option", "Expected a flag or a typed option in syntax.")
    }
    name <- tolower(match[[2L]])
    extraction <- language_words(match[[3L]])
    type <- if (length(extraction)) extraction[[1L]] else "flag"
    if (length(extraction) > 2L || !type %in% c("flag", "integer", "real", "string") ||
        (!optional && length(extraction) == 2L) || name %in% names(options)) {
      s2r_abort("unsupported_syntax_option", sprintf("Unsupported syntax declaration for '%s'.", name),
                suggestion = "Use a flag or a string, integer or real option with an optional default.")
    }
    value <- if (length(extraction) == 2L) extraction[[2L]] else ""
    if (nzchar(value)) value <- syntax_option_value(type, value)
    options[[name]] <- list(type = type, default = value)
    text <- substring(text, nchar(match[[1L]]) + 1L)
  }
  options
}

syntax_option_value <- function(type, value) {
  if (type == "string") {
    return(sub('^"(.*)"$', "\\1", value))
  }
  if (type == "flag") {
    return(value)
  }
  number <- suppressWarnings(as.numeric(value))
  if (!is.finite(number) || (type == "integer" && number != trunc(number))) {
    s2r_abort("invalid_program_option", sprintf("The option requires a valid %s value.", type))
  }
  loop_number_text(number)
}

syntax_varlist <- function(session, invocation, declaration) {
  vars <- language_words(invocation$args)
  if (is.null(declaration)) {
    if (length(vars)) s2r_abort("unexpected_program_arguments", "Unexpected positional program arguments.")
    return(list())
  }
  if (identical(declaration[[3L]], "anything")) {
    if (!length(vars) && !nzchar(declaration[[2L]])) {
      s2r_abort("missing_program_arguments", "The program requires an argument.")
    }
    return(list(anything = invocation$args))
  }
  specs <- language_words(declaration[[4L]])
  if (any(!grepl("^(min=[0-9]+|max=[0-9]+|numeric|string|default=none)$", specs))) {
    s2r_abort("unsupported_syntax_varlist", "Use plain varlist bounds and numeric or string restrictions.")
  }
  min_rule <- grep("^min=", specs, value = TRUE)
  max_rule <- grep("^max=", specs, value = TRUE)
  minimum <- if (length(min_rule)) as.double(sub("^min=", "", min_rule[[1L]])) else 1
  maximum <- if (length(max_rule)) as.double(sub("^max=", "", max_rule[[1L]])) else 800
  if (declaration[[3L]] == "varname") maximum <- min(maximum, 1)
  if (length(min_rule) > 1L || length(max_rule) > 1L || minimum > maximum ||
      anyDuplicated(specs) || all(c("numeric", "string") %in% specs)) {
    s2r_abort("invalid_syntax_varlist", "The syntax varlist restrictions conflict.")
  }
  data <- if (!is.null(session$data)) as.data.frame(session$data)
  optional <- nzchar(declaration[[2L]])
  if (!length(vars) && optional && !"default=none" %in% specs) {
    vars <- names(data)
  }
  if ((!optional || length(vars)) && (length(vars) < minimum || length(vars) > maximum)) {
    s2r_abort("invalid_program_varlist", "The supplied number of variables is outside the declared range.")
  }
  if (!all(vars %in% names(data))) {
    s2r_abort("unknown_program_variable", "A program variable was not found.", rc = 111L,
              suggestion = "Use exact names of existing variables.")
  }
  if (("numeric" %in% specs && any(!vapply(data[vars], is.numeric, logical(1)))) ||
      ("string" %in% specs && any(!vapply(data[vars], is.character, logical(1))))) {
    s2r_abort("invalid_program_variable_type", "A variable did not match the program's declared type.",
              rc = 109L)
  }
  list(varlist = paste(vars, collapse = " "))
}

program_syntax <- function(session, call) {
  frame <- require_program_frame(session)
  invocation <- frame$call
  rest <- call$arguments
  leading <- regmatches(rest, regexec(
    "^(\\[)?(varlist|varname|anything)(?:\\(([^()]+)\\))?(\\])?(?:[[:space:]]+|$)", rest, perl = TRUE
  ))[[1L]]
  if (length(leading)) {
    if (nzchar(leading[[2L]]) != nzchar(leading[[5L]]) ||
        (leading[[3L]] == "anything" && nzchar(leading[[4L]]))) {
      s2r_abort("unsupported_syntax_varlist", "Use a complete varlist, varname or anything declaration.")
    }
    rest <- substring(rest, nchar(leading[[1L]]) + 1L)
  }
  macros <- syntax_varlist(session, invocation, if (length(leading)) leading)
  for (qualifier in c("if", "in")) {
    declared <- startsWith(rest, paste0("[", qualifier, "]"))
    value <- invocation[[paste0(qualifier, "_text")]]
    if (!declared && !is.null(value)) {
      s2r_abort("unsupported_program_qualifier", sprintf("The program syntax does not allow %s.", qualifier))
    }
    if (declared) {
      macros[[qualifier]] <- if (is.null(value)) "" else paste(qualifier, value)
      rest <- trimws(substring(rest, nchar(qualifier) + 3L))
    }
  }
  optional <- grepl("^\\[[[:space:]]*,.*\\]$", rest)
  if (optional) {
    rest <- trimws(sub("^\\[[[:space:]]*,", "", sub("\\]$", "", rest)))
  } else if (startsWith(rest, ",")) {
    rest <- trimws(substring(rest, 2L))
  } else if (nzchar(rest)) {
    s2r_abort("unsupported_syntax_declaration", "This syntax declaration is outside the implemented subset.",
              suggestion = "Declare a plain varlist, optional if/in and typed options.")
  }
  options <- parse_syntax_options(rest, optional)
  if (length(intersect(names(macros), names(options)))) {
    s2r_abort("invalid_program_syntax", "An option conflicts with the name of an argument macro.")
  }
  argument_names <- names(Filter(function(option) option$type != "flag", options))
  supplied <- parse_options(invocation$options, list(options = names(options),
                            option_arguments = argument_names), invocation$name)
  for (name in names(options)) {
    option <- options[[name]]
    present <- name %in% supplied$names
    if (!present && !optional) {
      s2r_abort("required_program_option", sprintf("The program requires option '%s'.", name))
    }
    macros[[name]] <- if (!present) option$default else if (option$type == "flag") name else
      syntax_option_value(option$type, supplied$values[[name]])
  }
  if (length(macros)) list2env(macros, envir = session$locals)
  invisible(NULL)
}

program_return <- function(session, call, result_class) {
  text <- call$arguments
  if (identical(text, "list")) return(session[[result_class]])
  frame <- require_program_frame(session)
  if (frame$kind != paste0(result_class, "class")) {
    s2r_abort("invalid_program_return_class", sprintf("Declare the program %sclass first.", result_class))
  }
  if (text == "clear" || (text == "post" && result_class == "e")) {
    if (result_class == "r") frame$returns <- list() else session$e <- list()
    return(invisible(NULL))
  }
  if (text == "add" && result_class == "r") {
    frame$returns <- c(frame$returns, session$r[setdiff(names(session$r), names(frame$returns))])
    return(invisible(NULL))
  }
  assignment <- regmatches(text, regexec(
    paste0("^(scalar|local)[[:space:]]+(", language_macro_name, ")(.*)$"),
    text, perl = TRUE
  ))[[1L]]
  if (!length(assignment)) {
    s2r_abort("unsupported_program_return", "Use a scalar or local result in this program subset.")
  }
  result_type <- assignment[[2L]]
  name <- assignment[[3L]]
  payload <- trimws(assignment[[4L]])
  expression <- startsWith(payload, "=")
  if (result_type == "scalar" && !expression) {
    s2r_abort("invalid_program_return", "Use '=' followed by a scalar expression.")
  }
  if (expression) {
    value <- s2r_eval(trimws(substring(payload, 2L)), session, scalar_rows(session),
                      call$arguments_span, call$macros)
    if (length(value) != 1L || (result_type == "scalar" && !is.numeric(value))) {
      s2r_abort("invalid_program_return", "The return expression did not produce the requested scalar result.")
    }
    if (result_type == "local" && is.numeric(value)) {
      value <- if (is.na(value)) paste0(".", s2rdta::s2r_missing_tag(value)) else loop_number_text(value)
    }
  } else {
    value <- if (grepl('^"[^"]*"$', payload)) sub('^"(.*)"$', "\\1", payload) else
      paste(language_words(payload), collapse = " ")
  }
  if (result_class == "r") {
    frame$returns[[name]] <- value
  } else {
    if (name %in% c("b", "V", "sample", "Cns")) {
      s2r_abort("reserved_estimation_result", "Estimation matrices and samples require a post operation.")
    }
    session$e[[name]] <- value
  }
  invisible(NULL)
}
