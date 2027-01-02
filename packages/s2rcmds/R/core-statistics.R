command_logit <- function(session, call) {
  data <- command_data(session)
  variables <- variable_arguments(call$arguments, data)
  if (!length(variables)) {
    s2r_abort("missing_dependent_variable", "Expected a dependent variable.",
              suggestion = "Use logit followed by an outcome and optional predictors.")
  }
  dependent <- variables[[1L]]
  predictors <- variables[-1L]
  constant <- !"noconstant" %in% call$options
  if (!constant && !length(predictors)) {
    s2r_abort("empty_model", "A model without an intercept needs a predictor.",
              suggestion = "Specify a predictor or omit the noconstant option.")
  }
  outcome <- model_column(data, dependent, call$rows)
  design <- model_matrix(data, predictors, call$rows, constant)
  complete <- is.finite(outcome) & rowSums(!is.finite(design)) == 0L
  size <- sum(complete)
  if (!size) {
    s2r_abort("no_observations", "No complete observations remain for logit.",
              rc = 2000L, stage = "estimation", suggestion = "Check the sample and missing values.")
  }
  outcome <- as.integer(outcome[complete] != 0)
  design <- design[complete, , drop = FALSE]
  if (all(outcome == outcome[[1L]])) {
    s2r_abort("outcome_does_not_vary", "The outcome has only one observed class.",
              rc = 2000L, stage = "estimation", suggestion = "Include both zero and nonzero outcomes.")
  }
  if (size <= ncol(design) || qr(design)$rank < ncol(design)) {
    s2r_abort("rank_deficient_model", "Logit requires a full-rank design with more rows than parameters.",
              stage = "estimation", suggestion = "Remove dependent predictors or increase the sample.")
  }

  unstable <- FALSE
  fit <- tryCatch(withCallingHandlers(
    stats::glm.fit(design, outcome, family = stats::binomial(), intercept = constant,
                   control = stats::glm.control(epsilon = 1e-12, maxit = 100L)),
    warning = function(warning) {
      unstable <<- TRUE
      invokeRestart("muffleWarning")
    }
  ), error = function(error) NULL)
  separating_fit <- FALSE
  if (!is.null(fit)) {
    margins <- (2L * outcome - 1L) * fit$linear.predictors
    # A finite result can be reported when IWLS stops after the deviance becomes tiny.
    separating_fit <- all(is.finite(margins) & margins >= 0) && any(margins > 1e-8)
  }
  if (unstable || is.null(fit) || !fit$converged || fit$boundary || separating_fit) {
    s2r_abort("unstable_logit", "Logit did not find a stable finite solution.",
              rc = 430L, stage = "estimation",
              suggestion = "Check for perfectly predicting variables or rescale predictors.")
  }
  probability <- fit$fitted.values
  precision <- qr(design * sqrt(probability * (1 - probability)))
  if (precision$rank < ncol(design)) {
    s2r_abort("unstable_logit", "Logit information matrix is rank deficient.",
              rc = 430L, stage = "estimation", suggestion = "Check for separation or rescale predictors.")
  }
  coefficients <- colnames(design)
  covariance <- matrix(NA_real_, length(coefficients), length(coefficients),
                       dimnames = list(coefficients, coefficients))
  covariance[precision$pivot, precision$pivot] <- chol2inv(qr.R(precision))
  sample <- rep.int(FALSE, nrow(data))
  sample[call$rows[complete]] <- TRUE
  fitted_ll <- -fit$deviance / 2
  null_ll <- if (constant) sum(stats::dbinom(outcome, 1, mean(outcome), log = TRUE)) else NA_real_
  model_df <- length(coefficients) - as.integer(constant)
  likelihood_ratio <- if (constant && model_df > 0L) max(0, 2 * (fitted_ll - null_ll)) else NA_real_
  p <- if (is.na(likelihood_ratio)) NA_real_ else
    stats::pchisq(likelihood_ratio, df = model_df, lower.tail = FALSE)
  estimate <- structure(list(
    cmd = "logit", depvar = dependent, predictors = predictors, constant = constant,
    b = fit$coefficients, V = covariance, sample = sample, N = size,
    ll = fitted_ll, ll_0 = null_ll, r2_p = 1 - fitted_ll / null_ll, chi2 = likelihood_ratio,
    df_m = model_df, rank = precision$rank, p = p, converged = 1L, ic = fit$iter
  ), class = "s2r_est")
  session$e <- estimate
  estimate
}

ttest_level <- function(call, session) {
  level <- call$option_values$level
  if (!is.null(level)) {
    number <- suppressWarnings(as.double(level))
    if (!grepl("^[0-9]+(?:[.][0-9]{1,2})?$", level, perl = TRUE) ||
        !is.finite(number) || number < 10 || number > 99.99) {
      s2r_abort("invalid_confidence_level", "Confidence level must be between 10 and 99.99.",
                suggestion = "Use level(95), or another percentage with at most two decimal places.")
    }
    return(number)
  }
  if (is.null(session$settings$level)) 95 else session$settings$level
}

ttest_inputs <- function(call, data) {
  group <- call$option_values$by
  if (!is.null(group)) {
    if (!is_variable_name(group) || !is_variable_name(call$arguments) ||
        "unpaired" %in% call$options) {
      s2r_abort("invalid_ttest_syntax", "Grouped ttest needs one outcome and one numeric group variable.",
                suggestion = "Use ttest outcome, by(group).")
    }
    x <- model_column(data, call$arguments, call$rows)
    g <- model_column(data, group, call$rows)
    complete <- is.finite(x) & is.finite(g)
    levels <- sort(unique(g[complete]))
    if (length(levels) != 2L) {
      s2r_abort("invalid_ttest_groups", "Grouped ttest requires exactly two observed groups.",
                rc = 420L, suggestion = "Select two nonmissing groups with valid outcome values.")
    }
    if ("reverse" %in% call$options) {
      levels <- rev(levels)
    }
    return(list(
      x = x[complete & g == levels[[1L]]],
      y = x[complete & g == levels[[2L]]],
      groups = levels, null = 0, paired = FALSE
    ))
  }

  parts <- regmatches(call$arguments, regexec(
    "^([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*==[[:space:]]*(.+)$", call$arguments
  ))[[1L]]
  if (!length(parts) || "reverse" %in% call$options) {
    s2r_abort("invalid_ttest_syntax", "Expected ttest variable == number or ttest variable == variable.",
              suggestion = "Use reverse only with by(group), or specify a comparison after ==.")
  }
  x <- model_column(data, parts[[2L]], call$rows)
  rhs <- trimws(parts[[3L]])
  if (grepl("^[+-]?(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[Ee][+-]?[0-9]+)?$", rhs, perl = TRUE)) {
    null <- as.double(rhs)
    if (!is.finite(null) || any(call$options %in% c("unpaired", "unequal", "welch"))) {
      s2r_abort("invalid_ttest_syntax", "One-sample ttest needs a finite null mean and one sample.",
                suggestion = "Use a finite constant after == and omit two-sample options.")
    }
    return(list(x = x[is.finite(x)], y = NULL, null = null, paired = FALSE))
  }
  if (!is_variable_name(rhs)) {
    s2r_abort("invalid_ttest_syntax", "The comparison must be a number or variable name.",
              suggestion = "Specify one finite numeric constant or an existing numeric variable.")
  }
  y <- model_column(data, rhs, call$rows)
  if ("unpaired" %in% call$options) {
    return(list(x = x[is.finite(x)], y = y[is.finite(y)], null = 0, paired = FALSE))
  }
  if (any(call$options %in% c("welch", "unequal"))) {
    s2r_abort("invalid_ttest_syntax", "Unequal variance options require an unpaired comparison.",
              suggestion = "Specify unpaired or remove the unequal variance option.")
  }
  complete <- is.finite(x) & is.finite(y)
  list(x = x[complete], y = y[complete], null = 0, paired = TRUE)
}

ttest_summary <- function(values) {
  if (length(values) < 2L) {
    s2r_abort("insufficient_observations", "A t test needs at least two observations per sample.",
              rc = 2001L, suggestion = "Check the sample, groups and missing values.")
  }
  list(N = length(values), mu = mean(values), sd = stats::sd(values))
}

ttest_interval <- function(mean, se, df, level) {
  mean + c(-1, 1) * stats::qt((100 + level) / 200, df) * se
}

ttest_group_return <- function(summary, suffix, level) {
  se <- summary$sd / sqrt(summary$N)
  interval <- ttest_interval(summary$mu, se, summary$N - 1L, level)
  stats::setNames(
    list(summary$N, summary$mu, summary$sd, se, interval[[1L]], interval[[2L]]),
    paste0(c("N_", "mu_", "sd_", "se_", "lb_", "ub_"), suffix)
  )
}

ttest_independent_se <- function(first, second, options) {
  n <- c(first$N, second$N)
  variances <- c(first$sd, second$sd)^2
  if (!any(options %in% c("unequal", "welch"))) {
    df <- sum(n) - 2L
    return(list(se = sqrt(sum((n - 1L) * variances) * sum(1 / n) / df), df = df))
  }
  components <- variances / n
  total <- sum(components)
  # Stata's welch uses a different degrees-of-freedom approximation than unequal.
  proportions <- components / total
  df <- if ("welch" %in% options) {
    1 / sum(proportions^2 / (n + 1L)) - 2
  } else {
    1 / sum(proportions^2 / (n - 1L))
  }
  list(se = sqrt(total), df = df)
}

command_ttest <- function(session, call) {
  data <- command_data(session)
  level <- ttest_level(call, session)
  input <- ttest_inputs(call, data)
  first <- ttest_summary(input$x)
  result <- ttest_group_return(first, "1", level)
  effect <- first$mu
  se <- result$se_1
  df <- first$N - 1L
  if (!is.null(input$y)) {
    second <- ttest_summary(input$y)
    result <- c(result, ttest_group_return(second, "2", level))
    effect <- first$mu - second$mu
    if (input$paired) {
      differences <- ttest_summary(input$x - input$y)
      se <- differences$sd / sqrt(differences$N)
      result$sd_diff <- differences$sd
    } else {
      pooled <- ttest_independent_se(first, second, call$options)
      se <- pooled$se
      df <- pooled$df
      result <- c(result, ttest_group_return(ttest_summary(c(input$x, input$y)), "combined", level))
      result$sd <- result$sd_combined
    }
    interval <- ttest_interval(effect, se, df, level)
    result$mu_diff <- effect
    result$lb_diff <- interval[[1L]]
    result$ub_diff <- interval[[2L]]
  }
  if (!is.finite(effect) || !is.finite(se) || se <= 0 || !is.finite(df) || df <= 0) {
    s2r_abort("undefined_ttest", "The sample does not give a finite positive standard error.",
              suggestion = "Check for constant differences or rescale extreme values.")
  }
  t <- (effect - input$null) / se
  result <- c(result, list(
    se = se, t = t, df_t = df, level = level,
    p_l = stats::pt(t, df), p_u = stats::pt(t, df, lower.tail = FALSE),
    p = 2 * stats::pt(-abs(t), df), null = input$null
  ))
  if (!is.null(input$groups)) {
    result$groups <- input$groups
  }
  session$r <- result
  result
}

tabulate_column <- function(name, data, rows) {
  values <- data[[name]]
  if (is.character(values) && is.null(dim(values))) {
    text <- enc2utf8(as.character(values[rows]))
    text[is.na(text)] <- ""
    return(list(text = text, valid = nzchar(text), labels = attr(values, "labels", exact = TRUE)))
  }
  if (!is_numeric_column(values)) {
    s2r_abort("type_mismatch", sprintf("'%s' is neither numeric nor string.", name),
              rc = 109L, suggestion = "Use plain numeric or string categories.")
  }
  numbers <- as.double(values[rows])
  if (any(is.infinite(numbers))) {
    s2r_abort("invalid_category_value", "Infinite values are outside the Stata category domain.",
              suggestion = "Remove infinite values or convert them to numeric missing values.")
  }
  list(numbers = numbers, valid = !is.na(numbers), labels = attr(values, "labels", exact = TRUE))
}

tabulate_axis <- function(column, keep) {
  if (!is.null(column$text)) {
    value <- column$text[keep]
    levels <- sort(unique(value), method = "radix")
    codes <- levels
    index <- match(value, levels)
  } else {
    value <- column$numbers[keep]
    finite <- !is.na(value)
    numbers <- sort(unique(value[finite]))
    tags <- s2rdta::s2r_missing_tag(value[!finite])
    levels <- c("", letters)
    missing_levels <- levels[levels %in% tags]
    codes <- c(sprintf("%.17g", numbers), paste0(".", missing_levels, recycle0 = TRUE))
    index <- integer(length(value))
    index[finite] <- match(value[finite], numbers)
    index[!finite] <- length(numbers) + match(tags, missing_levels)
    missing_values <- rep.int(NA_real_, length(missing_levels))
    marked <- nzchar(missing_levels)
    if (any(marked)) {
      missing_values[marked] <- s2rdta::s2r_tagged_missing(missing_levels[marked])
    }
    levels <- c(numbers, missing_values)
  }
  label_values <- unname(column$labels)
  match_labels <- match(levels, label_values)
  if (is.double(levels) && anyNA(levels) && is.numeric(label_values)) {
    target <- which(is.na(levels))
    matches <- match(s2rdta::s2r_missing_tag(levels[target]),
                     s2rdta::s2r_missing_tag(label_values[is.na(label_values)]))
    match_labels[target] <- which(is.na(label_values))[matches]
  }
  display <- codes
  if (length(names(column$labels))) {
    labeled <- !is.na(match_labels)
    display[labeled] <- names(column$labels)[match_labels[labeled]]
  }
  list(index = index, codes = codes, values = levels, labels = display)
}

command_tabulate <- function(session, call) {
  data <- command_data(session)
  variables <- variable_arguments(call$arguments, data)
  if (!length(variables) || length(variables) > 2L) {
    s2r_abort("invalid_tabulate_syntax", "Tabulate needs one or two category variables.",
              suggestion = "Use tabulate variable or tabulate rowvar colvar.")
  }
  two_way <- length(variables) == 2L
  if (!two_way && any(call$options != "missing")) {
    s2r_abort("invalid_tabulate_option", "Row, column, cell and chi2 require a two-way table.",
              suggestion = "Specify two variables or omit the two-way table options.")
  }
  columns <- lapply(variables, tabulate_column, data = data, rows = call$rows)
  keep <- if ("missing" %in% call$options) rep.int(TRUE, length(call$rows)) else
    Reduce(`&`, lapply(columns, function(column) column$valid))
  size <- sum(keep)
  if (!size) {
    s2r_abort("no_observations", "No observations remain for tabulate.",
              rc = 2000L, suggestion = "Check the sample, or include categories with missing values.")
  }
  axes <- lapply(columns, tabulate_axis, keep = keep)
  row_axis <- axes[[1L]]
  rows <- length(row_axis$codes)
  result <- list(N = size, r = rows)
  if (!two_way) {
    if (rows > 12000L) {
      s2r_abort("tabulate_too_many_categories", "A one-way table supports up to 12,000 categories.",
                suggestion = "Group values into fewer categories before tabulating.")
    }
    counts <- tabulate(row_axis$index, nbins = rows)
    percent <- 100 * counts / size
    result$table <- data.frame(value = row_axis$values, code = row_axis$codes,
                               label = row_axis$labels, frequency = counts, percent = percent,
                               cumulative = cumsum(percent), stringsAsFactors = FALSE)
  } else {
    col_axis <- axes[[2L]]
    cols <- length(col_axis$codes)
    if (rows > 1200L || cols > 80L) {
      s2r_abort("tabulate_too_many_categories", "A two-way table supports up to 1,200 rows and 80 columns.",
                suggestion = "Group values into fewer categories before tabulating.")
    }
    ids <- row_axis$index + rows * (col_axis$index - 1L)
    counts <- matrix(tabulate(ids, nbins = rows * cols), rows, cols,
                     dimnames = stats::setNames(list(row_axis$codes, col_axis$codes), variables))
    result$c <- cols
    result$table <- counts
    result$row_values <- row_axis$values
    result$col_values <- col_axis$values
    result$row_labels <- row_axis$labels
    result$col_labels <- col_axis$labels
    if ("row" %in% call$options) {
      result$row_percent <- 100 * sweep(counts, 1L, rowSums(counts), "/")
    }
    if ("column" %in% call$options) {
      result$column_percent <- 100 * sweep(counts, 2L, colSums(counts), "/")
    }
    if ("cell" %in% call$options) {
      result$cell_percent <- 100 * counts / size
    }
    if ("chi2" %in% call$options) {
      df <- (rows - 1L) * (cols - 1L)
      if (!df) {
        s2r_abort("undefined_chi2", "Pearson chi-squared needs at least two rows and two columns.",
                  suggestion = "Omit chi2 or select columns with more categories.")
      }
      expected <- outer(rowSums(counts), colSums(counts)) / size
      result$chi2 <- sum((counts - expected)^2 / expected)
      result$p <- stats::pchisq(result$chi2, df, lower.tail = FALSE)
    }
  }
  session$r <- result
  result
}
