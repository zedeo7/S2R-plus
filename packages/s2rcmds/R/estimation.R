model_column <- function(data, variable, rows) {
  column <- data[[variable]]
  if (is.null(column)) {
    s2r_abort("variable_not_found", paste("Variable not found:", variable),
              rc = 111L, suggestion = "Use the dataset containing the model variables.")
  }
  if (!is_numeric_column(column)) {
    s2r_abort("type_mismatch", paste("Expected a numeric variable:", variable),
              rc = 109L, suggestion = "Use a numeric column.")
  }
  as.double(column[rows])
}

model_matrix <- function(data, predictors, rows, constant) {
  columns <- vapply(predictors, function(variable) model_column(data, variable, rows),
                    numeric(length(rows)), USE.NAMES = FALSE)
  design <- matrix(columns, nrow = length(rows), ncol = length(predictors),
                   dimnames = list(NULL, predictors))
  if (constant) {
    design <- cbind(design, `_cons` = rep.int(1, length(rows)))
  }
  design
}

command_regress <- function(session, call) {
  data <- command_data(session)
  variables <- variable_arguments(call$arguments, data)
  if (!length(variables)) {
    s2r_abort("missing_dependent_variable", "Expected a dependent variable.",
              suggestion = "Use regress followed by the outcome and optional predictors.")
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
  observations <- sum(complete)
  if (!observations) {
    s2r_abort("no_observations", "No complete observations remain for regression.",
              rc = 2000L, stage = "estimation", suggestion = "Check the sample and missing values.")
  }
  if (observations <= ncol(design)) {
    s2r_abort("insufficient_observations", "The model has no residual degrees of freedom.",
              rc = 2001L, stage = "estimation", suggestion = "Increase the sample or use fewer predictors.")
  }

  outcome <- outcome[complete]
  design <- design[complete, , drop = FALSE]
  fit <- stats::lm.fit(design, outcome)
  if (fit$rank < ncol(design)) {
    s2r_abort("rank_deficient_model", "Collinear predictors are outside this regression subset.",
              stage = "estimation", suggestion = "Remove collinear predictors and rerun regress.")
  }
  residual_ss <- sum(fit$residuals^2)
  total_ss <- if (constant) sum((outcome - mean(outcome))^2) else sum(outcome^2)
  variance <- residual_ss / fit$df.residual
  coefficients <- colnames(design)
  covariance <- matrix(NA_real_, length(coefficients), length(coefficients),
                       dimnames = list(coefficients, coefficients))
  covariance[fit$qr$pivot, fit$qr$pivot] <- chol2inv(qr.R(fit$qr)) * variance
  sample <- rep.int(FALSE, nrow(data))
  sample[call$rows[complete]] <- TRUE
  estimate <- structure(list(
    cmd = "regress", depvar = dependent, predictors = predictors, constant = constant,
    b = fit$coefficients, V = covariance, sample = sample, N = observations,
    df_r = fit$df.residual, df_m = fit$rank - as.integer(constant),
    rss = residual_ss, mss = total_ss - residual_ss,
    r2 = if (total_ss > 0) 1 - residual_ss / total_ss else NA_real_,
    rmse = sqrt(variance)
  ), class = "s2r_est")
  session$e <- estimate
  estimate
}

command_predict <- function(session, call) {
  data <- command_data(session)
  estimate <- session$e
  if (length(estimate$cmd) != 1L || !estimate$cmd %in% c("regress", "logit")) {
    s2r_abort("estimates_not_found", "No active regress or logit estimate is available.",
              rc = 301L, stage = "postestimation", suggestion = "Fit a supported model before predict.")
  }
  if (length(call$options) > 1L) {
    s2r_abort("conflicting_prediction_options", "Choose one prediction statistic.",
              stage = "postestimation", suggestion = "Use one statistic supported by the active model.")
  }
  logit <- estimate$cmd == "logit"
  supported <- if (logit) c("pr", "xb") else c("xb", "residuals")
  statistic <- if (length(call$options)) call$options[[1L]] else supported[[1L]]
  if (!statistic %in% supported) {
    s2r_abort("unsupported_prediction_statistic",
              sprintf("The %s model does not support predict, %s.", estimate$cmd, statistic),
              stage = "postestimation", suggestion = paste("Use", paste(supported, collapse = " or ")))
  }
  words <- strsplit(trimws(call$arguments), "[[:space:]]+")[[1L]]
  if (!length(words)) {
    s2r_abort("missing_prediction_variable", "Expected the new prediction variable name.",
              stage = "postestimation", suggestion = "Use predict followed by a new variable name.")
  }
  target <- column_target(words)
  check_new_variable(target$name, data)
  if (identical(target$storage, "str")) {
    s2r_abort("type_mismatch", "Prediction requires numeric storage.", rc = 109L,
              stage = "postestimation", suggestion = "Choose float or double storage.")
  }
  predictors <- if (is.null(estimate$predict_variables)) estimate$predictors else estimate$predict_variables
  design <- model_matrix(data, predictors, call$rows, estimate$constant)
  values <- as.vector(design %*% estimate$b)
  if (statistic == "residuals") {
    outcome <- if (is.null(estimate$predict_outcome)) estimate$depvar else estimate$predict_outcome
    values <- model_column(data, outcome, call$rows) - values
  } else if (statistic == "pr") {
    values[!is.finite(values)] <- NA_real_
    values <- stats::plogis(values)
  }
  data[[target$name]] <- new_column(values, call$rows, nrow(data), target$storage)
  update_data(session, data)
}
