# Run from the repository root with haven and testthat installed.
main <- function() {
  packages <- c("s2rparser", "s2rdta", "s2rruntime", "s2rcmds", "s2r")
  allowed <- list(
    s2rparser = character(),
    s2rdta = character(),
    s2rruntime = c("s2rparser", "s2rdta"),
    s2rcmds = c("s2rruntime", "s2rdta"),
    s2r = c("s2rruntime", "s2rcmds")
  )
  package_dir <- normalizePath("packages", winslash = "/", mustWork = TRUE)
  root <- getwd()
  work <- tempfile("s2r-check-")
  dir.create(work)
  on.exit({
    setwd(root)
    unlink(work, recursive = TRUE)
  })
  lib <- file.path(work, "library")
  dir.create(lib)
  library_path <- unique(c(lib, .libPaths()))
  Sys.setenv(R_LIBS = paste(library_path, collapse = .Platform$path.sep))
  r <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "R.exe" else "R")
  setwd(work)

  run <- function(...) {
    status <- system2(r, c("CMD", ...))
    if (status != 0L) stop("R CMD failed with status ", status, call. = FALSE)
  }

  for (package in packages) {
    path <- file.path(package_dir, package)
    description <- read.dcf(file.path(path, "DESCRIPTION"))[1L, ]
    fields <- intersect(c("Depends", "Imports", "LinkingTo"), names(description))
    requires <- trimws(unlist(strsplit(description[fields], ",", fixed = TRUE)))
    requires <- sub("[[:space:]]*\\(.*$", "", requires)
    internal <- requires[grepl("^s2r", requires)]
    if (length(setdiff(internal, allowed[[package]]))) {
      stop("Unexpected internal dependency for ", package, call. = FALSE)
    }
    if (!identical(unname(description["Package"]), package)) {
      stop("Package name does not match directory ", package, call. = FALSE)
    }

    run("build", "--no-build-vignettes", shQuote(path))
    archive <- paste0(package, "_", description[["Version"]], ".tar.gz")
    run("check", "--no-manual", shQuote(archive))
    check_log <- file.path(paste0(package, ".Rcheck"), "00check.log")
    if (any(grepl("^Status:.*(WARNING|ERROR)", readLines(check_log)))) {
      stop("R CMD check reported failures for ", package, call. = FALSE)
    }
    run("INSTALL", "-l", shQuote(lib), shQuote(archive))
  }
  if ("--workbench" %in% commandArgs(trailingOnly = TRUE)) {
    setwd(root)
    rscript <- file.path(R.home("bin"), if (.Platform$OS.type == "windows") "Rscript.exe" else "Rscript")
    status <- system2(rscript, "apps/workbench/tests/workbench.R")
    if (status != 0L) stop("Workbench checks failed with status ", status, call. = FALSE)
  }
}

main()
