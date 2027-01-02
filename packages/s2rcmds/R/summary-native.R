# Numeric summary helpers. The native routine is optional: every call can use
# the pure R reference implementation, and auto mode falls back to it whenever
# the compiled routine or its platform-specific SIMD path is unavailable.

s2r_summary_stats_r <- function(x) {
  values <- as.double(x)
  values <- values[is.finite(values)]
  count <- length(values)
  out <- list(N = count, sum = 0, mean = NA_real_, var = NA_real_,
              sd = NA_real_, min = NA_real_, max = NA_real_, engine = "r")
  if (count > 0L) {
    out$sum <- sum(values)
    out$mean <- mean(values)
    out$min <- min(values)
    out$max <- max(values)
  }
  if (count > 1L) {
    out$var <- stats::var(values)
    out$sd <- sqrt(out$var)
  }
  out
}

s2r_summary_stats <- function(x, engine = getOption("s2r.summary.engine", "auto")) {
  engine <- match.arg(engine, c("auto", "r", "native"))
  x <- as.double(x)
  if (engine != "r") {
    native <- tryCatch(
      .Call("s2r_summary_stats_native", x, PACKAGE = "s2rcmds"),
      error = function(error) error
    )
    if (!inherits(native, "error")) {
      native <- as.list(native)
      native$engine <- "native"
      return(native)
    }
    if (engine == "native") {
      stop(native)
    }
  }
  s2r_summary_stats_r(x)
}
