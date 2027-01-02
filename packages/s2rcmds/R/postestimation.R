active_estimate <- function(session) {
  estimate <- session$e
  if (!inherits(estimate, "s2r_est") || !length(estimate$b) || !is.matrix(estimate$V)) {
    s2r_abort("estimates_not_found", "No usable estimation results are active.", rc = 301L,
              stage = "postestimation", suggestion = "Fit or restore an estimation result first.")
  }
  estimate
}

current_frame <- function(session) {
  if (is.null(session$frame_name)) "default" else session$frame_name
}

rename_estimate_variables <- function(session, mapping) {
  rename <- function(estimate) {
    change <- function(values) {
      hit <- match(values, names(mapping))
      values[!is.na(hit)] <- unname(mapping[hit[!is.na(hit)]])
      values
    }
    if (inherits(estimate, "s2r_est")) {
      predictors <- estimate$predict_variables
      if (is.null(predictors)) predictors <- estimate$predictors
      outcome <- estimate$predict_outcome
      if (is.null(outcome)) outcome <- estimate$depvar
      estimate$predict_variables <- change(predictors)
      estimate$predict_outcome <- change(outcome)
    }
    estimate
  }
  session$e <- rename(session$e)
  stored <- session$stored_estimates
  for (name in names(stored)) {
    if (identical(stored[[name]]$frame, current_frame(session))) {
      stored[[name]]$estimate <- rename(stored[[name]]$estimate)
    }
  }
  session$stored_estimates <- stored
  invisible(NULL)
}

command_estimates <- function(session, call) {
  words <- command_words(call$arguments)
  action <- if (length(words)) words[[1L]] else ""
  stored <- session$stored_estimates
  names_used <- words[-1L]
  if (length(call$options) && action != "store") {
    s2r_abort("unsupported_estimates_option", "nocopy is available only for estimates store.")
  }
  if (action %in% c("store", "restore") && length(names_used) == 1L &&
      is_variable_name(names_used)) {
    key <- names_used[[1L]]
    if (action == "store") {
      stored[[key]] <- list(estimate = active_estimate(session), frame = current_frame(session))
      session$stored_estimates <- stored
      if ("nocopy" %in% call$options) session$e <- list()
    } else {
      entry <- stored[[key]]
      if (is.null(entry)) {
        s2r_abort("stored_estimates_not_found", sprintf("Stored estimates '%s' were not found.", key),
                  rc = 111L, stage = "postestimation", suggestion = "List stored models with estimates dir.")
      }
      estimate <- entry$estimate
      if (!identical(entry$frame, current_frame(session))) {
        n <- if (is.null(session$data)) 0L else nrow(as.data.frame(session$data))
        estimate$sample <- rep.int(FALSE, n)
      }
      session$e <- estimate
    }
    return(invisible(NULL))
  }
  if (action == "dir" && !length(names_used)) {
    names <- names(stored)
    session$r <- list(names = paste(names, collapse = " "))
    return(data.frame(name = if (is.null(names)) character() else names,
                      command = vapply(stored, function(entry) entry$estimate$cmd, character(1))))
  }
  if ((action == "clear" && !length(names_used)) ||
      (action == "drop" && identical(names_used, "all"))) {
    session$stored_estimates <- list()
    return(invisible(NULL))
  }
  if (action == "drop" && length(names_used) && all(names_used %in% names(stored))) {
    session$stored_estimates <- stored[setdiff(names(stored), names_used)]
    return(invisible(NULL))
  }
  s2r_abort("unsupported_estimates_syntax", "Use estimates store, restore, dir, drop or clear.",
            stage = "postestimation", suggestion = "Specify known stored model names for restore or drop.")
}

linear_terms <- function(text, estimate, call) {
  s2rruntime::s2r_linear_expression(text, names(estimate$b), span = call$arguments_span,
                                   macros = call$macros, version = call$version)
}

model_residual_df <- function(estimate) {
  df <- estimate$df_r
  if (is.null(df) || is.na(df) || df <= 0) Inf else df
}

command_lincom <- function(session, call) {
  estimate <- active_estimate(session)
  contrast <- linear_terms(call$arguments, estimate, call)
  level <- call$option_values$level
  if (is.null(level)) level <- session$settings$level
  if (is.null(level)) level <- 95
  level <- suppressWarnings(as.double(level))
  if (!is.finite(level) || level < 10 || level > 99.99) {
    s2r_abort("invalid_confidence_level", "Confidence level must be between 10 and 99.99.",
              stage = "postestimation", suggestion = "Use level(95) or set level 95.")
  }
  weights <- contrast$weights
  point <- as.double(crossprod(weights, estimate$b)) + contrast$constant
  variance <- as.double(crossprod(weights, estimate$V %*% weights))
  if (!is.finite(point) || !is.finite(variance) || variance <= 0) {
    s2r_abort("contrast_not_estimable", "This contrast has no positive estimable variance.",
              stage = "postestimation", suggestion = "Choose a nonzero estimable contrast.")
  }
  error <- sqrt(variance)
  df <- model_residual_df(estimate)
  statistic <- point / error
  critical <- stats::qt((1 + level / 100) / 2, df)
  result <- list(estimate = point, se = error, p = 2 * stats::pt(-abs(statistic), df),
                 lb = point - critical * error, ub = point + critical * error, level = level)
  if (is.finite(df)) {
    result$df <- df
    result$t <- statistic
  } else {
    result$z <- statistic
  }
  session$r <- result
  result
}

command_test <- function(session, call) {
  estimate <- active_estimate(session)
  arguments <- call$arguments
  if (grepl("=", arguments, fixed = TRUE)) {
    pieces <- strsplit(arguments, "==?", perl = TRUE)[[1L]]
    if (length(pieces) != 2L || endsWith(arguments, "=") || any(!nzchar(trimws(pieces)))) {
      s2r_abort("invalid_test_hypothesis", "Supply one equality or a list of coefficient names.",
                stage = "postestimation")
    }
    left <- linear_terms(trimws(pieces[[1L]]), estimate, call)
    right <- linear_terms(trimws(pieces[[2L]]), estimate, call)
    weights <- matrix(left$weights - right$weights, nrow = 1L)
    constant <- left$constant - right$constant
  } else {
    terms <- command_words(arguments)
    indices <- match(terms, names(estimate$b))
    if (!length(indices) || anyNA(indices) || anyDuplicated(indices)) {
      s2r_abort("invalid_test_hypothesis", "Use distinct coefficient names or one linear equality.",
                stage = "postestimation")
    }
    weights <- diag(length(estimate$b))[indices, , drop = FALSE]
    constant <- rep.int(0, length(indices))
  }
  differences <- as.vector(weights %*% estimate$b) + constant
  covariance <- weights %*% estimate$V %*% t(weights)
  factor <- tryCatch(chol(covariance), error = function(error) NULL)
  if (is.null(factor) || any(!is.finite(differences))) {
    s2r_abort("contrast_not_estimable", "The hypothesis covariance is singular or invalid.",
              stage = "postestimation", suggestion = "Choose independent estimable restrictions.")
  }
  statistic <- sum(forwardsolve(t(factor), differences)^2)
  rows <- nrow(weights)
  df <- model_residual_df(estimate)
  result <- if (is.finite(df)) {
    list(F = statistic / rows, df = rows, df_r = df,
         p = stats::pf(statistic / rows, rows, df, lower.tail = FALSE))
  } else {
    list(chi2 = statistic, df = rows, p = stats::pchisq(statistic, rows, lower.tail = FALSE))
  }
  session$r <- result
  result
}
