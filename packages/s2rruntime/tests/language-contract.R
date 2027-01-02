library(s2rruntime)

session <- s2r_session()
session$data <- s2rdta::s2r_data(data.frame(
  day_column = as.Date(c("1960-01-01", "1960-01-02")),
  time_column = as.POSIXct(c("1960-01-01 00:00:01", "1960-01-01 00:00:02"), tz = "UTC")
))

versions <- s2r_execute(session, c(
  "display -3^2",
  "version 4: display -3^2",
  "display (-3)^2",
  "display -3^2",
  "version 4",
  "display -3^2"
))
stopifnot(versions$ok, identical(vapply(versions$log[c(1, 2, 3, 4, 6)], `[[`, numeric(1), "output"),
                               c(-9, 9, 9, -9, 9)))
stopifnot(session$version == 19)

stopifnot(
  identical(s2r_eval("day_column", session), c(0, 1)),
  identical(s2r_eval("time_column", session), c(1000, 2000)),
  identical(s2r_eval('date("02/29/2020", "MDY")', session), 21974),
  identical(s2r_eval('date("02/29/2021", "MDY")', session), NA_real_),
  identical(s2r_eval("mdy(1, 1, 1960)", session), 0),
  identical(s2r_eval("mdyhms(1, 1, 1960, 0, 0, 1.25)", session), 1250),
  identical(s2r_eval("dofc(-1)", session), -1),
  identical(s2r_eval('substr("abcdef", -2, .)', session), "ef"),
  identical(s2r_eval('real("125.5")', session), 125.5)
)

macros <- s2r_execute(session, c(
  'local label "one two three"',
  "local count : word count `label'",
  "display `count'",
  "local length : strlen local label",
  "display `length'"
))
stopifnot(macros$ok, identical(macros$log[[3L]]$output, 3),
          identical(macros$log[[5L]]$output, 13))
