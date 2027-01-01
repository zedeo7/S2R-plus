s2r_data <- function(data) {
  if (!is.data.frame(data)) {
    stop("Expected a data frame.", call. = FALSE)
  }
  if (anyNA(names(data)) || any(!nzchar(names(data))) || anyDuplicated(names(data))) {
    stop("Data frame column names must be present and unique.", call. = FALSE)
  }
  # Remove subclasses such as tibble while retaining file and column attributes.
  class(data) <- "data.frame"
  structure(list(data = data), class = "s2r_data")
}

as.data.frame.s2r_data <- function(x, row.names = NULL, optional = FALSE, ...) {
  data <- x$data
  if (!is.null(row.names)) {
    row.names(data) <- row.names
  }
  data
}

s2r_data_metadata <- function(data) {
  if (!inherits(data, "s2r_data")) {
    stop("Expected an s2r_data object.", call. = FALSE)
  }
  data <- as.data.frame(data)
  dataset <- attributes(data)
  dataset[c("names", "class", "row.names")] <- NULL
  list(dataset = dataset, columns = lapply(data, attributes))
}
