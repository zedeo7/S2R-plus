stata_epoch_offset <- 3653

string_value <- function(value) {
  if (!is.character(value)) {
    evaluation_error("expression_type_mismatch", "Expected a string value.", 109L)
  }
  value
}

recycle_expression_arguments <- function(arguments) {
  sizes <- lengths(arguments)
  extent <- if (any(sizes == 0L)) 0L else max(sizes)
  lapply(arguments, rep_len, length.out = extent)
}

evaluate_string <- function(name, arguments) {
  require_arity(name, arguments, if (name == "substr") 3L else 1L)
  value <- string_value(arguments[[1L]])
  if (name == "substr") {
    start <- floor(numeric_value(arguments[[2L]]))
    count <- floor(numeric_value(arguments[[3L]]))
    inputs <- recycle_expression_arguments(list(value, start, count))
    value <- inputs[[1L]]
    start <- inputs[[2L]]
    count <- inputs[[3L]]
    size <- nchar(value, type = "bytes")
    from <- ifelse(start < 0L, size + start + 1L, pmax(1, start))
    to <- ifelse(is.na(count), size, pmin(size, from + count - 1L))
    valid <- !is.na(from) & from > 0L & from <= size & to >= from
    output <- rep.int("", length(value))
    output[valid] <- vapply(which(valid), function(i) {
      rawToChar(charToRaw(value[[i]])[seq.int(from[[i]], to[[i]])])
    }, character(1))
    return(output)
  }
  switch(name,
    strlen = as.double(nchar(value, type = "bytes")),
    ustrlen = as.double(nchar(value, type = "chars")),
    lower = chartr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", value),
    upper = chartr("abcdefghijklmnopqrstuvwxyz", "ABCDEFGHIJKLMNOPQRSTUVWXYZ", value),
    strtrim = trimws(value, whitespace = " "),
    real = {
      decimal <- trimws(value)
      valid <- grepl("^[+-]?(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[eE][+-]?[0-9]+)?$",
                     decimal, perl = TRUE)
      output <- rep.int(NA_real_, length(decimal))
      output[valid] <- suppressWarnings(as.double(decimal[valid]))
      output[!is.finite(output)] <- NA_real_
      output
    }
  )
}

stata_daily_date <- function(month, day, year) {
  parts <- recycle_expression_arguments(lapply(list(month, day, year), floor))
  month <- parts[[1L]]
  day <- parts[[2L]]
  year <- parts[[3L]]
  valid <- is.finite(month) & is.finite(day) & is.finite(year) &
    month >= 1 & month <= 12 & day >= 1 & year >= 100 & year <= 9999
  result <- rep.int(NA_real_, length(month))
  m <- month[valid]
  d <- day[valid]
  y <- year[valid]
  leap <- y %% 4L == 0L & (y %% 100L != 0L | y %% 400L == 0L)
  month_length <- c(31L, 28L, 31L, 30L, 31L, 30L, 31L, 31L, 30L, 31L, 30L, 31L)
  prior_year <- y - 1
  before_epoch <- 1959 * 365 + floor(1959 / 4) - floor(1959 / 100) + floor(1959 / 400)
  days <- prior_year * 365 + floor(prior_year / 4) - floor(prior_year / 100) +
    floor(prior_year / 400) + c(0L, cumsum(month_length))[m] + (leap & m > 2L) + d - 1
  days[d > month_length[m] + (leap & m == 2L)] <- NA_real_
  result[valid] <- days - before_epoch
  result
}

parse_daily_dates <- function(text, mask) {
  inputs <- recycle_expression_arguments(list(string_value(text), string_value(mask)))
  vapply(seq_along(inputs[[1L]]), function(i) {
    order <- inputs[[2L]][[i]]
    if (!order %in% c("YMD", "MDY", "DMY")) {
      evaluation_error("unsupported_date_mask", "Use a YMD, MDY, or DMY date mask.")
    }
    parts <- strsplit(trimws(inputs[[1L]][[i]]), "[/ .-]+")[[1L]]
    if (length(parts) != 3L || any(!grepl("^[0-9]+$", parts))) return(NA_real_)
    positions <- match(c("M", "D", "Y"), strsplit(order, "", fixed = TRUE)[[1L]])
    if (nchar(parts[positions[[3L]]]) != 4L) return(NA_real_)
    ordered <- as.double(parts[positions])
    stata_daily_date(ordered[[1L]], ordered[[2L]], ordered[[3L]])
  }, numeric(1), USE.NAMES = FALSE)
}

evaluate_datetime <- function(name, arguments) {
  if (name %in% c("date", "daily")) {
    require_arity(name, arguments, 2L)
    return(parse_daily_dates(arguments[[1L]], arguments[[2L]]))
  }
  if (name %in% c("mdy", "mdyhms")) {
    require_arity(name, arguments, if (name == "mdy") 3L else 6L)
    parts <- recycle_expression_arguments(lapply(arguments, numeric_value))
    day <- do.call(stata_daily_date, parts[1:3])
    if (name == "mdy") return(day)
    hour <- floor(parts[[4L]])
    minute <- floor(parts[[5L]])
    second <- parts[[6L]]
    valid <- is.finite(hour) & is.finite(minute) & is.finite(second) &
      hour >= 0 & hour < 24 & minute >= 0 & minute < 60 & second >= 0 & second < 60
    value <- day * 86400000 + hour * 3600000 + minute * 60000 + floor(second * 1000)
    value[!valid] <- NA_real_
    return(value)
  }
  require_arity(name, arguments, 1L)
  value <- numeric_value(arguments[[1L]])
  if (name == "cofd") return(floor(value) * 86400000)
  if (name == "dofc") return(floor(value / 86400000))
  value[value < -679350 | value > 2936549 | !is.finite(value)] <- NA_real_
  date <- as.Date(floor(value) - stata_epoch_offset, origin = "1970-01-01")
  field <- switch(name, year = "%Y", month = "%m", day = "%d", dow = "%w")
  as.double(format(date, field))
}
