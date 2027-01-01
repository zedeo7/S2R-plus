\name{s2r_execute}
\alias{s2r_execute}
\alias{s2r_execute_file}
\title{Execute a script with a configured session}
\description{
Parse a script, expand macros statement by statement, and execute registered commands.
}
\usage{
s2r_execute(session, lines, file = "<text>", stop_on_error = TRUE)

s2r_execute_file(session, path, stop_on_error = TRUE)
}
\arguments{
  \item{session}{A session created by \code{s2r_session()}.}
  \item{lines}{Physical script lines or a single multiline string.}
  \item{file}{Source label included with diagnostics.}
  \item{path}{Path to a readable local UTF-8 script.}
  \item{stop_on_error}{Whether to stop after the first uncaptured command error.}
}
\value{
An \code{s2r_result} list with \code{ok}, \code{rc}, \code{capture_rc},
\code{data}, \code{r}, \code{e}, \code{diagnostics}, \code{log}, \code{version},
and \code{settings}. The script return code is zero on success and the first
uncaptured failure code otherwise. \code{capture_rc} is the most recent
captured command's underlying return code. Each log entry records the source
span, macro expansions, effective version, command status, and visible output.
}
\details{
Local macros and version changes are scoped to this script. The result records
the final version inside the script. Registered commands, global macros,
other settings, and dataset state belong to the supplied session. The log is an
in-memory record. Grouped calls support simple grouping variable lists and
the sorting forms \code{bysort} and \code{by ..., sort:}. A script-level
frontend error halts execution before processing any commands.
}
