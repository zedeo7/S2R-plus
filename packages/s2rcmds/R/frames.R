current_frame_snapshot <- function(session) {
  list(data = session$data, changed = session$data_changed, estimate = session$e)
}

frame_target <- function(name, frames, current, must_exist = TRUE) {
  available <- name %in% c(current, names(frames))
  if (must_exist && !available) {
    s2r_abort("frame_not_found", sprintf("Frame '%s' was not found.", name), rc = 111L,
              suggestion = "Use frame dir to see the available frames.")
  }
  available
}

command_frame <- function(session, call) {
  words <- command_words(call$arguments)
  action <- if (length(words)) words[[1L]] else ""
  arguments <- words[-1L]
  arities <- c(create = 1L, change = 1L, copy = 2L, rename = 2L, drop = 1L, dir = 0L)
  if (!action %in% names(arities) || length(arguments) != arities[[action]] ||
      !all(is_variable_name(arguments)) || ("replace" %in% call$options && action != "copy")) {
    s2r_abort("unsupported_frame_syntax", "Use frame create, change, copy, rename, drop, or dir.",
              suggestion = "Use explicit frame names. Only frame copy accepts replace.")
  }

  current <- current_frame(session)
  frames <- session$frames
  if (action == "dir") {
    frames[[current]] <- current_frame_snapshot(session)
    return(data.frame(frame = names(frames),
                      current = names(frames) == current,
                      observations = vapply(frames, function(item) {
                        if (is.null(item$data)) 0L else nrow(as.data.frame(item$data))
                      }, integer(1), USE.NAMES = FALSE)))
  }
  from <- arguments[[1L]]
  if (action == "create") {
    if (frame_target(from, frames, current, must_exist = FALSE)) {
      s2r_abort("frame_exists", sprintf("Frame '%s' already exists.", from), rc = 110L,
                suggestion = "Choose an unused frame name.")
    }
    frames[[from]] <- list(data = NULL, changed = FALSE, estimate = list())
  } else {
    frame_target(from, frames, current)
    if (action == "change") {
      if (identical(from, current)) return(invisible(NULL))
      next_frame <- frames[[from]]
      frames[[current]] <- current_frame_snapshot(session)
      frames[[from]] <- NULL
      session$data <- next_frame$data
      session$data_changed <- next_frame$changed
      session$e <- next_frame$estimate
      session$frame_name <- from
    } else if (action == "drop") {
      if (identical(from, current)) {
        s2r_abort("cannot_drop_current_frame", "Change to another frame before dropping this one.")
      }
      frames[[from]] <- NULL
      change_estimate_frame(session, from, NA_character_)
    } else {
      to <- arguments[[2L]]
      exists <- frame_target(to, frames, current, must_exist = FALSE)
      if (identical(from, to) || (exists && !"replace" %in% call$options)) {
        s2r_abort("frame_exists", sprintf("Frame '%s' already exists.", to), rc = 110L,
                  suggestion = "Choose a different destination, or use copy with replace.")
      }
      if (action == "rename") {
        if (identical(from, current)) {
          session$frame_name <- to
        } else {
          names(frames)[match(from, names(frames))] <- to
        }
        change_estimate_frame(session, from, to)
      } else {
        source <- if (identical(from, current)) current_frame_snapshot(session) else frames[[from]]
        snapshot <- list(data = source$data, changed = !is.null(source$data), estimate = list())
        if (identical(to, current)) {
          session$data <- snapshot$data
          session$data_changed <- snapshot$changed
          session$e <- snapshot$estimate
        } else {
          frames[[to]] <- snapshot
        }
        if (exists) change_estimate_frame(session, to, NA_character_)
      }
    }
  }
  session$frames <- frames
  invisible(NULL)
}

change_estimate_frame <- function(session, from, to) {
  stored <- session$stored_estimates
  for (key in names(stored)) {
    if (identical(stored[[key]]$frame, from)) {
      stored[[key]]$frame <- to
    }
  }
  session$stored_estimates <- stored
}
