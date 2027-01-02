#!/usr/bin/env Rscript
# Reproducible benchmark for the optional native numeric summary kernel.
#
# Run from the repository root after installing the five S2R+ packages:
#   Rscript tools/benchmark_summary.R
#
# The script forces each engine (never relies on system load to choose one),
# checks that both engines return the same statistics, and reports adaptive
# repeated timings for the kernel and for `quietly summarize x`.

benchmark_elapsed <- function(fun, min_time = 0.2, batches = 7L) {
  force(fun)
  fun()
  reps <- 1L
  repeat {
    start <- proc.time()[["elapsed"]]
    for (i in seq_len(reps)) fun()
    elapsed <- proc.time()[["elapsed"]] - start
    if (elapsed >= min_time || reps >= 1048576L) break
    reps <- min(reps * 2L, 1048576L)
  }
  times <- numeric(batches)
  for (j in seq_len(batches)) {
    start <- proc.time()[["elapsed"]]
    for (i in seq_len(reps)) fun()
    times[[j]] <- (proc.time()[["elapsed"]] - start) / reps
  }
  list(seconds = stats::median(times), reps = reps)
}

benchmark_cpu_label <- function() {
  label <- Sys.getenv("PROCESSOR_IDENTIFIER", unset = "")
  info <- "/proc/cpuinfo"
  if (!nzchar(label) && file.exists(info)) {
    lines <- grep("^model name", readLines(info, warn = FALSE), value = TRUE)
    if (length(lines)) label <- trimws(sub("^[^:]+:", "", lines[[1L]]))
  }
  if (!nzchar(label)) "unknown" else label
}

benchmark_summary <- function() {
  packages <- c("s2rdta", "s2rruntime", "s2rcmds")
  missing <- packages[!vapply(packages, requireNamespace, logical(1), quietly = TRUE)]
  if (length(missing)) {
    stop("Install the S2R+ packages first: ", paste(missing, collapse = ", "), call. = FALSE)
  }
  summary_stats <- getFromNamespace("s2r_summary_stats", "s2rcmds")
  register_commands <- getFromNamespace("s2r_register_commands", "s2rcmds")

  probe <- tryCatch(summary_stats(c(1, 2, 3), engine = "native"),
                    error = function(error) NULL)
  if (is.null(probe) || !identical(probe$engine, "native")) {
    stop("The native summary kernel is unavailable in this installation.", call. = FALSE)
  }

  sizes <- c(10L, 100L, 1000L, 10000L, 100000L, 1000000L, 5000000L)
  keys <- c("N", "sum", "mean", "var", "sd", "min", "max")
  set.seed(20270102)
  versions <- vapply(c("s2rcmds", "s2rruntime", "s2rdta"),
                     function(package) as.character(utils::packageVersion(package)), character(1))

  cat("# Numeric summary kernel benchmark\n\n")
  cat("- R: ", R.version.string, "\n", sep = "")
  cat("- Recorded: ", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), "\n", sep = "")
  cat("- Platform: ", R.version$platform, "\n", sep = "")
  cat("- CPU: ", benchmark_cpu_label(), "\n", sep = "")
  cat("- Packages: ", paste(names(versions), versions, sep = " ", collapse = ", "), "\n", sep = "")
  cat("- Data: `rnorm(n) * 1e3 + 1e8`, with NA at row 100 when n >= 100 and Inf at row 200 when n >= 200\n")
  cat("- Timings: median of 7 batches; batch size chosen adaptively so each batch takes at least 0.2 s\n")
  cat("- Units: milliseconds per call\n\n")

  kernel_rows <- character(length(sizes))
  end_rows <- character(length(sizes))
  for (index in seq_along(sizes)) {
    n <- sizes[[index]]
    x <- stats::rnorm(n) * 1e3 + 1e8
    if (n >= 100L) x[[100L]] <- NA_real_
    if (n >= 200L) x[[200L]] <- Inf

    native <- summary_stats(x, engine = "native")
    reference <- summary_stats(x, engine = "r")
    if (!isTRUE(all.equal(unname(as.numeric(unlist(native[keys]))),
                          unname(as.numeric(unlist(reference[keys]))),
                          tolerance = 1e-9))) {
      stop("Native and R summary kernels disagree at n = ", n, call. = FALSE)
    }
    kernel_native <- benchmark_elapsed(function() summary_stats(x, engine = "native"))
    kernel_r <- benchmark_elapsed(function() summary_stats(x, engine = "r"))
    kernel_rows[[index]] <- sprintf("| %s | %.3f | %.3f | %.2f× |",
      format(n, big.mark = ",", scientific = FALSE),
      kernel_native$seconds * 1000, kernel_r$seconds * 1000,
      kernel_r$seconds / kernel_native$seconds)

    make_session <- function() {
      session <- s2rruntime::s2r_session()
      register_commands(session)
      session$data <- s2rdta::s2r_data(data.frame(x = x))
      session
    }
    session_native <- make_session()
    session_r <- make_session()
    run_summarize <- function(session, engine) {
      old <- options(s2r.summary.engine = engine)
      on.exit(options(old), add = TRUE)
      s2rruntime::s2r_execute(session, "quietly summarize x", file = "<benchmark>")
    }
    end_native <- run_summarize(session_native, "native")
    end_r <- run_summarize(session_r, "r")
    if (!isTRUE(all.equal(end_native$r$mean, reference$mean, tolerance = 1e-9)) ||
        !isTRUE(all.equal(end_r$r$mean, reference$mean, tolerance = 1e-9))) {
      stop("End-to-end summarize disagrees with the kernel at n = ", n, call. = FALSE)
    }
    command_native <- benchmark_elapsed(function() run_summarize(session_native, "native"))
    command_r <- benchmark_elapsed(function() run_summarize(session_r, "r"))
    end_rows[[index]] <- sprintf("| %s | %.3f | %.3f | %.2f× |",
      format(n, big.mark = ",", scientific = FALSE),
      command_native$seconds * 1000, command_r$seconds * 1000,
      command_r$seconds / command_native$seconds)
  }
  cat("## Kernel: `s2r_summary_stats()`\n\n")
  cat("| Rows | Native (ms) | R (ms) | Speedup |\n| ---: | ---: | ---: | ---: |\n")
  cat(kernel_rows, sep = "\n")
  cat("\n\n## End-to-end: `quietly summarize x`\n\n")
  cat("| Rows | Native engine (ms) | R engine (ms) | Speedup |\n| ---: | ---: | ---: | ---: |\n")
  cat(end_rows, sep = "\n")
  cat("\nThe kernel comparison isolates the statistics call; the end-to-end comparison adds parser, dispatch and command overhead.\n")
  cat("Results depend on hardware, compiler flags and machine load; treat them as evidence for this environment, not a universal promise.\n")
  invisible(NULL)
}

main <- function() {
  benchmark_summary()
}

if (sys.nframe() == 0L) {
  main()
}
