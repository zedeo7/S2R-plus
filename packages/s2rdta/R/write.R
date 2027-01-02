s2r_write_dta <- function(data, path, version = 14L, overwrite = FALSE) {
  path <- local_dta_path(path)
  if (!is.numeric(version) || length(version) != 1L || is.na(version) ||
      !version %in% 8:15) {
    stop("Expected a DTA version from 8 through 15.", call. = FALSE)
  }
  if (!is.logical(overwrite) || length(overwrite) != 1L || is.na(overwrite)) {
    stop("Expected overwrite to be TRUE or FALSE.", call. = FALSE)
  }
  if (inherits(data, "s2r_data")) {
    data <- as.data.frame(data)
  }
  data <- as.data.frame(s2r_data(data))
  validate_dta_columns(data)
  validate_dta_metadata(data)
  validate_dta_version(data, version)

  parent <- dirname(path)
  if (!dir.exists(parent)) {
    stop("DTA output directory does not exist: ", parent, call. = FALSE)
  }
  if (dir.exists(path) || grepl("[/\\\\]$", path)) {
    stop("Expected a DTA filename, not a directory: ", path, call. = FALSE)
  }
  parent <- normalizePath(parent, winslash = "/", mustWork = TRUE)
  path <- file.path(parent, basename(path))
  if (file.exists(path) && !overwrite) {
    stop("DTA destination already exists: ", path, call. = FALSE)
  }

  temporary <- tempfile(".s2r-dta-", tmpdir = parent, fileext = ".dta")
  on.exit(unlink(temporary))
  haven::write_dta(data, temporary, version = as.integer(version), adjust_tz = FALSE)
  if (overwrite) {
    published <- suppressWarnings(file.rename(temporary, path))
  } else {
    # The link is exclusive, including when another writer created path after the check.
    published <- suppressWarnings(file.link(temporary, path))
  }
  if (!isTRUE(published)) {
    if (!overwrite && file.exists(path)) {
      stop("DTA destination already exists: ", path, call. = FALSE)
    }
    stop("Could not publish the DTA file safely: ", path, call. = FALSE)
  }
  invisible(path)
}

validate_dta_columns <- function(data) {
  if (!ncol(data)) {
    stop("DTA output needs at least one column.", call. = FALSE)
  }
  supported <- vapply(data, function(column) {
    typeof(column) %in% c("logical", "integer", "double", "character") &&
      is.null(dim(column)) && !inherits(column, "haven_labelled_spss")
  }, logical(1L))
  if (!all(supported)) {
    stop("DTA output cannot represent column: ", names(data)[which(!supported)[[1L]]], call. = FALSE)
  }
  infinite <- vapply(data, function(column) any(is.infinite(column)), logical(1L))
  if (any(infinite)) {
    stop("DTA output cannot represent infinite values in column: ",
         names(data)[which(infinite)[[1L]]], call. = FALSE)
  }
}

validate_dta_metadata <- function(data) {
  if (utils::packageVersion("haven") >= "2.6.0") {
    return(invisible(NULL))
  }
  modern_column_metadata <- vapply(data, function(column) {
    !is.null(attr(column, "haven_meta", exact = TRUE))
  }, logical(1L))
  if (length(attr(data, "notes", exact = TRUE)) ||
      !is.null(attr(data, "haven_meta", exact = TRUE)) || any(modern_column_metadata)) {
    stop("Writing DTA notes and structured metadata requires haven 2.6.0 or later.",
         call. = FALSE)
  }
}

validate_dta_version <- function(data, version) {
  if (version < 13L && any(vapply(data, function(column) {
    is.character(column) && any(nchar(column, type = "bytes", allowNA = TRUE) > 244L, na.rm = TRUE)
  }, logical(1)))) {
    stop("DTA versions 8 through 12 cannot preserve strings longer than 244 bytes. Use version 13 or later.",
         call. = FALSE)
  }
  if (version < 14L) {
    strings <- c(names(data), attr(data, "label", exact = TRUE), attr(data, "notes", exact = TRUE),
                 unlist(lapply(data, function(column) {
                   c(if (is.character(column)) unclass(column), levels(column),
                     attr(column, "label", exact = TRUE), names(attr(column, "labels", exact = TRUE)))
                 }), use.names = FALSE))
    if (any(nchar(enc2utf8(strings), type = "bytes", allowNA = TRUE) !=
            nchar(enc2utf8(strings), type = "chars", allowNA = TRUE), na.rm = TRUE)) {
      warning("DTA versions before 14 do not declare Unicode. For non-ASCII text, use version 14 or later.",
              call. = FALSE)
    }
  }
}
