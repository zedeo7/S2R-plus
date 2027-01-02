invalid_recode_rule <- function() {
  s2r_abort("invalid_recode_rule", "Expected parenthesized numeric recode rules.",
            suggestion = "Use rules such as (1 3 = 0), (4/9 = 1), and (missing = .a).")
}

recode_tokens <- function(text) {
  text <- gsub("[[:space:]]*/[[:space:]]*", "/", trimws(text))
  strsplit(text, "[[:space:]]+")[[1L]]
}

parse_recode_rule <- function(text) {
  sides <- regmatches(text, regexec("^([^=]+)=([^=]+)$", text))[[1L]]
  if (!length(sides)) invalid_recode_rule()

  source <- recode_tokens(sides[[2L]])
  target <- trimws(sides[[3L]])
  keyword <- length(source) == 1L && source %in% c("missing", "nonmissing", "else")
  number <- "[+-]?(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[eE][+-]?[0-9]+)?"
  finite <- paste0("(?:", number, "|min|max)")
  literal <- paste0("(?:", finite, "|[.][a-z]?)")
  from <- paste0("^(?:", literal, "|", finite, "/", finite, ")$")
  if ((!keyword && (!length(source) || !all(grepl(from, source, perl = TRUE)))) ||
      !grepl(paste0("^", literal, "$"), target, perl = TRUE)) {
    invalid_recode_rule()
  }
  list(source = source, target = target, keyword = keyword)
}

recode_scalar <- function(token, endpoints) {
  if (token %in% c("min", "max")) return(endpoints[[token]])
  if (identical(token, ".")) return(NA_real_)
  if (grepl("^[.][a-z]$", token)) {
    return(s2rdta::s2r_tagged_missing(substring(token, 2L)))
  }
  number <- as.double(token)
  if (!is.finite(number)) invalid_recode_rule()
  number
}

recode_match <- function(values, tags, source, endpoints) {
  matches <- rep(FALSE, length(values))
  for (token in source) {
    if (grepl("/", token, fixed = TRUE)) {
      parts <- strsplit(token, "/", fixed = TRUE)[[1L]]
      bounds <- vapply(parts, recode_scalar, numeric(1), endpoints = endpoints)
      if (anyNA(bounds)) next
      if (bounds[[1L]] > bounds[[2L]]) {
        s2r_abort("invalid_recode_range", "A recode range must begin at or below its end.",
                  suggestion = "Use a lower/upper range in ascending order.")
      }
      matches <- matches | (!is.na(values) & values >= bounds[[1L]] & values <= bounds[[2L]])
    } else if (grepl("^[.][a-z]?$", token)) {
      matches <- matches | (!is.na(tags) & tags == substring(token, 2L))
    } else {
      value <- recode_scalar(token, endpoints)
      if (!is.na(value)) matches <- matches | (!is.na(values) & values == value)
    }
  }
  matches
}

recode_values <- function(values, rules) {
  values <- as.double(values)
  known <- values[is.finite(values)]
  endpoints <- if (length(known)) {
    c(min = min(known), max = max(known))
  } else {
    c(min = NA_real_, max = NA_real_)
  }
  missing <- is.na(values)
  tags <- s2rdta::s2r_missing_tag(values)
  available <- rep(TRUE, length(values))
  result <- values
  for (rule in rules) {
    selected <- if (rule$keyword) {
      switch(rule$source, missing = missing, nonmissing = !missing, `else` = rep(TRUE, length(values)))
    } else {
      recode_match(values, tags, rule$source, endpoints)
    }
    selected <- selected & available
    result[selected] <- recode_scalar(rule$target, endpoints)
    available[selected] <- FALSE
  }
  result
}

command_recode <- function(session, call) {
  data <- command_data(session)
  start <- regexpr("(", call$arguments, fixed = TRUE)[[1L]]
  if (start < 2L) invalid_recode_rule()
  variables <- variable_arguments(substr(call$arguments, 1L, start - 1L), data)
  if (!length(variables) || anyDuplicated(variables)) invalid_recode_rule()
  rule_text <- substring(call$arguments, start)
  matches <- regmatches(rule_text, gregexpr("\\([^()]+\\)", rule_text))[[1L]]
  if (!length(matches) || nzchar(trimws(gsub("\\([^()]+\\)", "", rule_text)))) {
    invalid_recode_rule()
  }
  rules <- lapply(substring(matches, 2L, nchar(matches) - 1L), parse_recode_rule)
  otherwise <- vapply(rules, `[[`, logical(1), "keyword")
  if (any(otherwise)) {
    keywords <- vapply(rules[otherwise], `[[`, character(1), "source")
    if (!all(otherwise[seq.int(which(otherwise)[[1L]], length(rules))]) ||
        anyDuplicated(keywords) || ("else" %in% keywords && length(keywords) > 1L)) {
      invalid_recode_rule()
    }
  }

  target_names <- call$option_values$generate
  generate <- !is.null(target_names)
  targets <- if (generate) recode_tokens(target_names) else variables
  if (length(targets) != length(variables) || anyDuplicated(targets)) {
    s2r_abort("invalid_recode_targets", "generate() needs one distinct name per source column.")
  }
  if (generate) {
    for (target in targets) check_new_variable(target, data)
  }
  selected <- call$rows
  for (i in seq_along(variables)) {
    name <- variables[[i]]
    column <- data[[name]]
    if (!is_numeric_column(column)) {
      s2r_abort("type_mismatch", paste("Expected a numeric variable:", name), rc = 109L)
    }
    values <- recode_values(column[selected], rules)
    if (generate) {
      result <- if ("copyrest" %in% call$options) as.double(column) else rep(NA_real_, nrow(data))
      result[selected] <- values
      label <- attr(column, "label", exact = TRUE)
      attr(result, "label") <- if (is.null(label) || !nzchar(label)) {
        paste("RECODE of", name)
      } else {
        sprintf("RECODE of %s (%s)", name, label)
      }
    } else {
      result <- replace_column(column, values, selected)
      if (is.double(result) && inherits(result, "haven_labelled")) {
        classes <- class(result)
        classes[classes %in% c("logical", "integer")] <- "double"
        class(result) <- classes
      }
    }
    data[[targets[[i]]]] <- result
  }
  update_data(session, data)
}
