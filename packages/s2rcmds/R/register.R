s2r_register_commands <- function(session) {
  s2r_register(session, "use", command_use, options = "clear", select_rows = FALSE)
  s2r_register(session, "save", command_save, options = "replace", select_rows = FALSE)
  s2r_register(session, "describe", command_describe, options = c("short", "varlist"), select_rows = FALSE)
  s2r_register(session, "list", command_list, options = "noobs")
  s2r_register(session, "frame", command_frame, options = "replace", select_rows = FALSE,
               version = c(16, 20))
  s2r_register(session, "log", command_log, options = c("text", "replace"), select_rows = FALSE)
  s2r_register(session, "file", command_file, options = c("write", "text", "replace"),
               select_rows = FALSE)
  s2r_register(session, "postfile", command_postfile, options = c("double", "replace"),
               select_rows = FALSE)
  s2r_register(session, "post", command_post, select_rows = FALSE)
  s2r_register(session, "postclose", command_postclose, select_rows = FALSE)
  s2r_register(session, "append", command_append, options = "generate",
               select_rows = FALSE, option_arguments = "generate")
  s2r_register(session, "merge", command_merge, options = c("generate", "keep", "nogenerate"),
               select_rows = FALSE, option_arguments = c("generate", "keep"))
  s2r_register(session, "reshape", command_reshape, options = c("i", "j"),
               select_rows = FALSE, option_arguments = c("i", "j"))
  s2r_register(session, "sort", command_sort, select_rows = FALSE)
  s2r_register(session, "keep", command_keep, select_rows = TRUE)
  s2r_register(session, "drop", command_drop, select_rows = TRUE)
  s2r_register(session, "count", command_count, select_rows = TRUE)
  s2r_register(session, "generate", command_generate, allow_by = TRUE)
  s2r_register(session, "replace", command_replace, allow_by = TRUE)
  s2r_register(session, "rename", command_rename, select_rows = FALSE)
  s2r_register(session, "recode", command_recode, options = c("generate", "copyrest"),
               option_arguments = "generate")
  s2r_register(session, "egen", command_egen, options = c("by", "missing"),
               allow_by = TRUE, option_arguments = "by")
  s2r_register(session, "summarize", command_summarize, allow_by = TRUE)
  s2r_register(session, "regress", command_regress, options = "noconstant", allow_by = TRUE)
  s2r_register(session, "logit", command_logit, options = "noconstant", allow_by = TRUE)
  s2r_register(session, "ttest", command_ttest,
               options = c("by", "level", "unequal", "welch", "unpaired", "reverse"),
               option_arguments = c("by", "level"), allow_by = TRUE)
  s2r_register(session, "tabulate", command_tabulate,
               options = c("missing", "chi2", "row", "column", "cell"), allow_by = TRUE)
  s2r_register(session, "predict", command_predict, options = c("xb", "residuals", "pr"))
  s2r_register(session, "estimates", command_estimates, options = "nocopy", select_rows = FALSE)
  s2r_register(session, "test", command_test, select_rows = FALSE)
  s2r_register(session, "lincom", command_lincom, options = "level", select_rows = FALSE,
               option_arguments = "level")
  invisible(session)
}

command_data <- function(session) {
  if (is.null(session$data)) {
    s2r_abort("no_data", "No dataset is loaded.", rc = 3L,
              suggestion = "Load a local dataset with use.")
  }
  as.data.frame(session$data)
}

is_variable_name <- function(x) {
  grepl("^[A-Za-z_][A-Za-z_0-9]{0,31}$", x)
}

variable_arguments <- function(arguments, data) {
  variables <- strsplit(trimws(arguments), "[[:space:]]+")[[1L]]
  if (any(!is_variable_name(variables))) {
    s2r_abort("unsupported_varlist", "Expected a list of plain variable names.",
              suggestion = "Use exact names separated by spaces.")
  }
  missing <- setdiff(variables, names(data))
  if (length(missing)) {
    s2r_abort("variable_not_found", paste("Variable not found:", missing[[1L]]),
              rc = 111L, suggestion = "Check the column names in the current dataset.")
  }
  variables
}

check_new_variable <- function(name, data, existing_group_column = FALSE) {
  reserved <- c("_all", "_b", "_coef", "_cons", "_n", "_N", "_pi", "_rc")
  if (!is_variable_name(name) || name %in% reserved) {
    s2r_abort("invalid_variable_name", paste("Invalid variable name:", name),
              suggestion = "Use an unreserved name of up to 32 ASCII letters, digits or underscores.")
  }
  if (name %in% names(data) && !existing_group_column) {
    s2r_abort("variable_already_defined", paste("Variable already defined:", name),
              rc = 110L, suggestion = "Use a new variable name or replace the existing variable.")
  }
}

is_numeric_column <- function(value) {
  (is.numeric(value) || is.logical(value)) && !is.complex(value) && is.null(dim(value))
}

update_data <- function(session, data) {
  session$data <- s2r_data(data)
  session$data_changed <- TRUE
  invisible(NULL)
}
