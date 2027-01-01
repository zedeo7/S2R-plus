local_dta_path <- function(path) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    stop("Expected a single path to a local DTA file.", call. = FALSE)
  }
  path <- path.expand(path)
  if (grepl("^[A-Za-z][A-Za-z0-9+.-]*://", path) ||
      startsWith(path, "//") || startsWith(path, "\\\\")) {
    stop("Only local DTA file paths are supported.", call. = FALSE)
  }
  path
}

s2r_read_dta <- function(path, encoding = NULL) {
  path <- local_dta_path(path)
  if (!file.exists(path) || dir.exists(path)) {
    stop("Local DTA file not found: ", path, call. = FALSE)
  }
  path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  s2r_data(haven::read_dta(path, encoding = encoding, .name_repair = "check_unique"))
}

s2r_missing_tag <- function(x) {
  tags <- rep.int(NA_character_, length(x))
  missing <- is.na(x)
  tags[missing] <- ""
  if (is.double(x)) {
    extended <- haven::na_tag(x)
    tagged <- !is.na(extended)
    tags[tagged] <- extended[tagged]
  }
  tags
}

s2r_tagged_missing <- function(tag) {
  if (!is.character(tag) || anyNA(tag) || any(!grepl("^[a-z]$", tag))) {
    stop("Missing-value tags must be lowercase letters a through z.", call. = FALSE)
  }
  haven::tagged_na(tag)
}
