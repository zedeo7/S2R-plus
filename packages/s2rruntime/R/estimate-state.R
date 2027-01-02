estimate_frame <- function(session) session$frame_name %or% "default"

s2r_reindex_estimates <- function(session, rows) {
  align <- function(estimate) {
    if (is.logical(estimate$sample)) {
      selected <- estimate$sample[rows]
      selected[is.na(selected)] <- FALSE
      estimate$sample <- selected
    }
    estimate
  }
  session$e <- align(session$e)
  stored <- session$stored_estimates
  for (name in names(stored)) {
    if (identical(stored[[name]]$frame, estimate_frame(session))) {
      stored[[name]]$estimate <- align(stored[[name]]$estimate)
    }
  }
  session$stored_estimates <- stored
  invisible(NULL)
}
