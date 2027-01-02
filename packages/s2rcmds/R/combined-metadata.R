dataset_notes <- function(data) {
  meta <- attr(data, "haven_meta", exact = TRUE)
  c(attr(meta, "notes", exact = TRUE), attr(data, "notes", exact = TRUE))
}

combined_dataset_metadata <- function(data, master, using) {
  metadata <- attributes(master)
  metadata[c("names", "class", "row.names")] <- NULL
  for (name in names(metadata)) {
    attr(data, name) <- metadata[[name]]
  }

  notes <- unique(c(dataset_notes(master), unlist(lapply(using, dataset_notes), use.names = FALSE)))
  if (length(notes)) {
    meta <- metadata[["haven_meta"]]
    if (!is.null(meta)) {
      attr(meta, "notes") <- notes
      attr(data, "haven_meta") <- meta
    }
    if (is.null(meta) || !is.null(metadata[["notes"]])) {
      attr(data, "notes") <- notes
    }
  }
  data
}
