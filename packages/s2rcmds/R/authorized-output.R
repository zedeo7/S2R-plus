authorized_output_path <- function(session, name, extension) {
  directory <- session$output_dir
  if (is.null(directory)) {
    s2r_abort("output_not_authorized", "This session has no authorized output directory.",
              dependency = "file", suggestion = "Set output_dir to a trusted local directory in R.")
  }
  # A single filename excludes directory traversal, drives, UNC paths and NTFS streams.
  if (!grepl("^[^/\\\\:<>\"|?*[:cntrl:]]+$", name) ||
      name %in% c(".", "..") || grepl("[. ]$", name)) {
    s2r_abort("invalid_output_filename", "Use a single filename inside the authorized output directory.",
              dependency = "file", suggestion = "Supply a filename without any directory or drive prefix.")
  }
  if (!nzchar(tools::file_ext(name))) {
    name <- paste0(name, extension)
  }
  if (grepl("^(CON|PRN|AUX|NUL|COM[1-9\u00b9\u00b2\u00b3]|LPT[1-9\u00b9\u00b2\u00b3])([.]|$)",
            toupper(name), perl = TRUE)) {
    s2r_abort("invalid_output_filename", "The filename is reserved on Windows.", dependency = "file")
  }
  path <- file.path(directory, name)
  if (!dir.exists(directory) || !identical(normalizePath(directory, winslash = "/", mustWork = FALSE), directory) ||
      isTRUE(nzchar(Sys.readlink(path), keepNA = TRUE)) || dir.exists(path)) {
    s2r_abort("invalid_output_destination", "The authorized output location is unavailable or is a link.",
              dependency = "file", suggestion = "Use an existing ordinary directory and an ordinary filename.")
  }
  path
}

publish_text_output <- function(path, text, replace) {
  if (!replace && file.exists(path)) {
    s2r_abort("output_already_exists", "The output file already exists.", rc = 602L,
              dependency = "file", suggestion = "Use a new filename or explicitly request replace.")
  }
  temporary <- tempfile(".s2r-text-", tmpdir = dirname(path))
  on.exit(unlink(temporary))
  published <- tryCatch({
    writeBin(charToRaw(enc2utf8(paste0(text, collapse = ""))), temporary)
    if (replace) suppressWarnings(file.rename(temporary, path)) else
      suppressWarnings(file.link(temporary, path))
  }, error = function(error) FALSE)
  if (!isTRUE(published)) {
    s2r_abort("output_publish_failed", "Could not publish the complete text file.",
              dependency = "file", suggestion = "Check directory permissions, file locks and hard-link support.")
  }
  invisible(path)
}
