s2r_abort <- function(reason, message, rc = 198L, stage = "command",
                      dependency = "runtime", suggestion = "Check the command syntax.",
                      hard_boundary = FALSE) {
  stop(structure(
    list(
      message = message,
      call = NULL,
      reason = reason,
      rc = as.integer(rc),
      stage = stage,
      dependency = dependency,
      suggestion = suggestion,
      hard_boundary = hard_boundary
    ),
    class = c("s2r_runtime_error", "error", "condition")
  ))
}

diagnostic <- function(error, statement, session, captured = FALSE) {
  parser_error <- inherits(error, "s2r_parse_error")
  runtime_error <- inherits(error, "s2r_runtime_error")
  phase <- if (parser_error) error$phase else error$stage
  reason <- if (parser_error) error$code else error$reason
  list(
    reason = if (is.null(reason)) "internal_error" else reason,
    stage = if (is.null(phase)) "runtime" else phase,
    dependency = if (parser_error) "language" else error$dependency %or% "runtime",
    span = error$span %or% statement$span,
    macros = error$macros %or% statement$macros %or% list(),
    version = statement$version %or% session$version,
    rc = error$rc %or% if (parser_error || runtime_error) 198L else 1L,
    captured = captured,
    hard_boundary = isTRUE(error$hard_boundary),
    message = conditionMessage(error),
    suggestion = error$suggestion %or% if (parser_error) {
      "Check the syntax and macro expansion at the source location."
    } else {
      "Review the runtime error and the command's supported syntax."
    }
  )
}

`%or%` <- function(value, fallback) {
  if (is.null(value)) fallback else value
}
