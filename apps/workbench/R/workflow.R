workbench_demo <- function() {
  data.frame(
    hours = c(1:8, 4, 9),
    score = c(6, 6, 12, 14, 17, 20, 23, 26, 14, NA),
    group = c("A", "A", "A", "B", "B", "B", "C", "C", "B", "C")
  )
}

workbench_max_bytes <- 20 * 1024^2

workbench_import <- function(path, filename) {
  extension <- tolower(tools::file_ext(filename))
  if (!extension %in% c("csv", "dta")) {
    stop("file_type", call. = FALSE)
  }
  info <- file.info(path)
  if (is.na(info$size) || isTRUE(info$isdir)) {
    stop("import_failed", call. = FALSE)
  }
  if (info$size > workbench_max_bytes) {
    stop("file_size", call. = FALSE)
  }

  data <- tryCatch({
    if (extension == "dta") {
      as.data.frame(s2rdta::s2r_read_dta(path))
    } else {
      bytes <- readBin(path, "raw", n = info$size)
      if (any(bytes == as.raw(0L)) || !validUTF8(rawToChar(bytes))) {
        stop("CSV must be UTF-8 text.")
      }
      csv <- suppressWarnings(readr::read_csv(
        path, show_col_types = FALSE, name_repair = "minimal",
        guess_max = Inf, progress = FALSE, num_threads = 1L
      ))
      if (nrow(readr::problems(csv))) {
        stop("CSV contains a malformed row.")
      }
      as.data.frame(csv)
    }
  }, error = function(error) stop("import_failed", call. = FALSE))
  if (!nrow(data) || !ncol(data)) {
    stop("empty_dataset", call. = FALSE)
  }
  if (anyNA(names(data)) || any(!nzchar(trimws(names(data)))) || anyDuplicated(names(data))) {
    stop("invalid_headers", call. = FALSE)
  }
  s2rdta::s2r_data(data)
}

workbench_numeric <- function(value) {
  is.numeric(value) && !is.complex(value) && is.null(dim(value)) &&
    !inherits(value, c("Date", "POSIXt", "difftime"))
}

workbench_columns <- function(data) names(data)[vapply(data, workbench_numeric, logical(1))]

workbench_groupable <- function(value) {
  !inherits(value, c("Date", "POSIXt", "difftime")) && is.atomic(value) && is.null(dim(value))
}

workbench_group_columns <- function(data) names(data)[vapply(data, workbench_groupable, logical(1))]

workbench_predictor_choices <- function(data, compare = FALSE) {
  available <- if (isTRUE(compare)) workbench_group_columns(data) else workbench_columns(data)
  c("—" = "", stats::setNames(available, available))
}

workbench_default_predictor <- function(data, outcome = "", compare = FALSE) {
  available <- if (isTRUE(compare)) workbench_group_columns(data) else workbench_columns(data)
  available <- setdiff(available, outcome)
  preferred <- if (isTRUE(compare)) "group" else "hours"
  if (preferred %in% available) {
    return(preferred)
  }
  if (length(available)) available[[1L]] else ""
}

workbench_schema <- function(data) {
  data.frame(
    variable = names(data),
    type = vapply(data, function(value) {
      if (inherits(value, "Date")) "date" else if (inherits(value, "POSIXt")) {
        "datetime"
      } else if (inherits(value, "difftime")) {
        "time"
      } else if (workbench_numeric(value)) {
        "numeric"
      } else if (is.logical(value)) {
        "logical"
      } else {
        "text"
      }
    }, character(1), USE.NAMES = FALSE),
    missing = vapply(data, function(value) sum(is.na(value)), integer(1), USE.NAMES = FALSE),
    label = vapply(data, function(value) {
      label <- attr(value, "label", exact = TRUE)
      if (is.null(label)) "" else as.character(label)[[1L]]
    }, character(1), USE.NAMES = FALSE)
  )
}

workbench_bound <- function(value) {
  value <- trimws(value)
  if (!nzchar(value)) {
    return(NA_real_)
  }
  parsed <- suppressWarnings(as.double(value))
  if (!is.finite(parsed)) {
    stop("invalid_bound", call. = FALSE)
  }
  parsed
}

workbench_clean <- function(data, deduplicate = FALSE, complete = FALSE, column = "",
                            lower = "", upper = "") {
  counts <- c(before = nrow(data), duplicate = 0L, missing = 0L, filter = 0L)
  rows <- seq_len(nrow(data))
  minimum <- workbench_bound(lower)
  maximum <- workbench_bound(upper)
  active_filter <- !is.na(minimum) || !is.na(maximum)
  if (active_filter && (!column %in% workbench_columns(data) ||
      (!is.na(minimum) && !is.na(maximum) && minimum > maximum))) {
    stop("invalid_filter", call. = FALSE)
  }

  if (deduplicate) {
    # Include each extended missing tag in row equality without altering the output data.
    keys <- as.list(data)
    for (value in data) {
      if (is.double(value) && anyNA(value)) {
        keys[[length(keys) + 1L]] <- s2rdta::s2r_missing_tag(value)
      }
    }
    groups <- vctrs::vec_duplicate_id(structure(
      keys, class = "data.frame", names = paste0("column", seq_along(keys)),
      row.names = rows
    ))
    unique_rows <- groups == rows
    counts[["duplicate"]] <- sum(!unique_rows)
    rows <- rows[unique_rows]
  }
  if (complete) {
    valid <- stats::complete.cases(data)[rows]
    counts[["missing"]] <- sum(!valid)
    rows <- rows[valid]
  }
  if (active_filter) {
    values <- as.double(data[[column]][rows])
    selected <- is.finite(values)
    if (!is.na(minimum)) selected <- selected & values >= minimum
    if (!is.na(maximum)) selected <- selected & values <= maximum
    counts[["filter"]] <- sum(!selected)
    rows <- rows[selected]
  }
  cleaned <- data[rows, , drop = FALSE]
  row.names(cleaned) <- NULL
  metadata <- s2rdta::s2r_data_metadata(s2rdta::s2r_data(data))$dataset
  for (name in names(metadata)) {
    attr(cleaned, name) <- metadata[[name]]
  }
  list(data = cleaned, counts = c(counts, after = nrow(cleaned)),
       options = list(deduplicate = deduplicate, complete = complete,
                      column = if (active_filter) column else "",
                      lower = lower, upper = upper))
}

workbench_analyze <- function(data, outcome, predictor = "", compare = FALSE) {
  compare <- isTRUE(compare)
  numeric <- workbench_columns(data)
  if (!outcome %in% numeric || (nzchar(predictor) && identical(outcome, predictor))) {
    stop("invalid_variables", call. = FALSE)
  }
  if (compare) {
    if (!nzchar(predictor) || !predictor %in% names(data) ||
        !workbench_groupable(data[[predictor]])) {
      stop("invalid_variables", call. = FALSE)
    }
  } else if (nzchar(predictor) && !predictor %in% numeric) {
    stop("invalid_variables", call. = FALSE)
  }
  y <- as.double(data[[outcome]])
  if (!any(is.finite(y))) {
    stop("no_numeric_values", call. = FALSE)
  }
  fitting <- nzchar(predictor) && !compare
  x <- if (fitting) as.double(data[[predictor]])
  dataset <- data.frame(outcome = y)
  dataset$outcome[!is.finite(y)] <- NA_real_
  statements <- "quietly summarize outcome"
  if (fitting) {
    dataset$predictor <- x
    statements <- c(statements, "quietly regress outcome predictor")
  }

  session <- s2rruntime::s2r_session()
  s2rcmds::s2r_register_commands(session)
  session$data <- s2rdta::s2r_data(dataset)
  run <- s2rruntime::s2r_execute(session, statements, file = "<workbench>")
  if (!run$ok) {
    stop(run$diagnostics[[1L]]$reason, call. = FALSE)
  }

  coefficients <- NULL
  estimate <- if (fitting) run$e
  if (fitting) {
    standard_error <- sqrt(diag(estimate$V))
    margin <- stats::qt(.975, df = estimate$df_r) * standard_error
    coefficients <- data.frame(
      term = c(predictor, "_cons"), estimate = unname(estimate$b),
      se = unname(standard_error), lower = unname(estimate$b - margin),
      upper = unname(estimate$b + margin)
    )
  }

  groups <- NULL
  test <- NULL
  comparison_data <- NULL
  if (compare) {
    raw_group <- data[[predictor]]
    if (workbench_numeric(raw_group)) {
      numeric_group <- as.double(raw_group)
      labels <- ifelse(is.finite(numeric_group), as.character(numeric_group), NA_character_)
    } else {
      labels <- trimws(as.character(raw_group))
    }
    valid <- is.finite(y) & !is.na(labels) & nzchar(labels)
    present <- unique(labels[valid])
    present <- present[order(present, method = "radix")]
    if (length(present) != 2L) {
      stop("two_groups", call. = FALSE)
    }
    values <- lapply(present, function(label) y[valid & labels == label])
    names(values) <- present
    if (any(lengths(values) < 2L)) {
      stop("insufficient_groups", call. = FALSE)
    }
    if (all(stats::var(values[[1L]]) == 0, stats::var(values[[2L]]) == 0)) {
      stop("constant_groups", call. = FALSE)
    }
    fitted <- tryCatch(
      stats::t.test(values[[1L]], values[[2L]], alternative = "two.sided",
                    var.equal = FALSE, conf.level = 0.95),
      error = function(error) stop("test_failed", call. = FALSE)
    )
    groups <- data.frame(
      label = present,
      N = c(length(values[[1L]]), length(values[[2L]])),
      mean = c(mean(values[[1L]]), mean(values[[2L]])),
      sd = c(stats::sd(values[[1L]]), stats::sd(values[[2L]])),
      stringsAsFactors = FALSE
    )
    test <- list(
      method = "Welch two-sample t test",
      group1 = present[[1L]], group2 = present[[2L]],
      n1 = groups$N[[1L]], n2 = groups$N[[2L]], n_used = sum(valid),
      diff = unname(fitted$estimate[[1L]] - fitted$estimate[[2L]]),
      statistic = unname(fitted$statistic), df = unname(fitted$parameter),
      p_value = fitted$p.value,
      conf_low = as.numeric(fitted$conf.int[[1L]]), conf_high = as.numeric(fitted$conf.int[[2L]]),
      conf_level = 0.95, alternative = "two.sided"
    )
    comparison_data <- data.frame(
      label = factor(labels[valid], levels = present),
      value = y[valid]
    )
  }

  list(outcome = outcome, predictor = predictor, compare = compare,
       summary = run$r, estimate = estimate, coefficients = coefficients,
       groups = groups, test = test, comparison_data = comparison_data,
       x = x, y = y, total = nrow(data))
}

workbench_draw <- function(analysis, language = "zh") {
  previous <- graphics::par(mar = c(4.2, 4.4, 1.1, 1.4), las = 1, bty = "l",
                            col.axis = "#53647d", col.lab = "#1e314f", fg = "#b9c6d8")
  on.exit(graphics::par(previous))
  if (!is.null(analysis$test)) {
    graphics::boxplot(value ~ label, data = analysis$comparison_data,
                      col = c("#92ded0", "#b7cdf1"), border = "#117866",
                      outpch = 19, outcol = "#53647d", boxwex = 0.55,
                      xlab = analysis$predictor, ylab = analysis$outcome)
  } else if (is.null(analysis$estimate)) {
    graphics::hist(analysis$y[is.finite(analysis$y)], main = "", xlab = analysis$outcome,
                   ylab = if (language == "en") "Count" else "Frequency",
                   col = "#92ded0", border = "white")
  } else {
    use <- analysis$estimate$sample
    graphics::plot(analysis$x[use], analysis$y[use], pch = 19, cex = 1.28,
                   col = "#117866", xlab = analysis$predictor, ylab = analysis$outcome)
    graphics::abline(analysis$estimate$b[["_cons"]],
                     analysis$estimate$b[["predictor"]], col = "#2956b6", lwd = 2)
  }
}
