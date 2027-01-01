command_spec <- function(session, call) {
  spec <- session$registry[[call$name]]
  if (is.null(spec)) {
    unsupported_command(call$name)
  }
  if (call$version < spec$version[[1L]] || call$version > spec$version[[2L]]) {
    s2r_abort(
      "unsupported_command_version",
      sprintf("The command '%s' is unavailable under version %s.", call$name, call$version),
      stage = "dispatch", suggestion = "Check the command's supported versions."
    )
  }
  if (!is.null(call$by) && !spec$allow_by) {
    s2r_abort("by_not_allowed", sprintf("The command '%s' does not accept by in this runtime.", call$name),
              stage = "dispatch", suggestion = "Run the command outside a by prefix.")
  }
  if (!is.null(call$in_text) && !is.null(call$by)) {
    s2r_abort("in_with_by", "The in qualifier cannot follow the by prefix.",
              rc = 190L, stage = "dispatch", suggestion = "Use an if condition to filter within groups.")
  }
  if (!spec$select_rows && (!is.null(call$if_text) || !is.null(call$in_text))) {
    s2r_abort("qualifier_not_allowed", sprintf("The command '%s' does not accept if or in.", call$name),
              stage = "dispatch", suggestion = "Remove the observation qualifier.")
  }
  spec
}

unsupported_command <- function(name) {
  dependency <- switch(name,
    plugin = "binary_plugin",
    mata = "mata",
    java = "java",
    javacall = "java",
    shell = "external_process",
    winexec = "external_process",
    "command"
  )
  hard_boundary <- identical(dependency, "binary_plugin")
  suggestion <- switch(dependency,
    binary_plugin = "Provide a pure source implementation or replace this step in R.",
    external_process = "Run authorized external operations separately from the script.",
    "Check the supported command subset or replace this step in R."
  )
  s2r_abort("unsupported_command", sprintf("Command '%s' is outside the implemented subset.", name),
            rc = 199L, stage = "dispatch", dependency = dependency,
            suggestion = suggestion, hard_boundary = hard_boundary)
}

parse_options <- function(raw, spec, name) {
  options <- character()
  if (nzchar(raw)) {
    options <- strsplit(tolower(raw), "[[:space:]]+")[[1L]]
  }
  unknown <- setdiff(options, spec$options)
  if (length(unknown)) {
    s2r_abort("unsupported_option", sprintf("Option '%s' is unsupported for '%s'.", unknown[[1L]], name),
              stage = "dispatch", suggestion = "Check the implemented options for this command.")
  }
  if (anyDuplicated(options)) {
    s2r_abort("duplicate_option", "A command option was repeated.", stage = "dispatch",
              suggestion = "Specify each option once.")
  }
  options
}

dispatch_command <- function(session, call) {
  spec <- command_spec(session, call)
  call$arguments <- call$args
  call$options <- parse_options(call$options, spec, call$name)
  session$active_version <- call$version
  on.exit({
    session$active_version <- session$version
    session$group_rows <- NULL
  })
  if (!spec$select_rows) {
    return(spec$handler(session, call))
  }
  frame <- if (is.null(session$data)) NULL else as.data.frame(session$data)
  grouping <- group_for_call(session, call, frame)
  grouped <- length(grouping$names) > 0L
  results <- lapply(seq_along(grouping$rows), function(i) {
    base_rows <- grouping$rows[[i]]
    session$group_rows <- if (grouped) base_rows else NULL
    call$group_rows <- base_rows
    call$group_index <- if (grouped) i else NULL
    if (grouped) {
      frame <- as.data.frame(session$data)
      call$group <- as.list(frame[base_rows[[1L]], grouping$names, drop = FALSE])
    }
    call$rows <- qualify_rows(session, call, base_rows)
    value <- spec$handler(session, call)
    if (grouped) list(group = call$group, output = value) else value
  })
  if (grouped) results else results[[1L]]
}
