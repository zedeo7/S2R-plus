\name{s2r_session}
\alias{s2r_session}
\alias{s2r_register}
\alias{s2r_reindex_estimates}
\alias{s2r_abort}
\title{Create a script execution session}
\description{
An execution session owns the command registry, data, macros, returned results,
and version context.
}
\usage{
s2r_reindex_estimates(session, rows)
s2r_session(version = 19, output_dir = NULL)

s2r_register(
  session, name, handler, options = character(), allow_by = FALSE,
  select_rows = TRUE, version = c(1, 20), option_arguments = character()
)

s2r_abort(
  reason, message, rc = 198L, stage = "command", dependency = "runtime",
  suggestion = "Check the command syntax.", hard_boundary = FALSE
)
}
\arguments{
  \item{version}{Initial target version for a session or an inclusive version range for a handler.}
  \item{session}{A session created by \code{s2r_session()}.}
  \item{rows}{Indices of old rows in new dataset order, with \code{NA} for new
  or unmatched rows. Reindexes active and stored sample masks for the current frame.}
  \item{output_dir}{An existing local directory explicitly authorized for file output.
  The default \code{NULL} disables file output from scripts.}
  \item{name}{Exact lowercase command name.}
  \item{handler}{Function of \code{session} and a parsed \code{call}.}
  \item{options}{Supported lowercase option names.}
  \item{option_arguments}{Subset of options that require a nonempty parenthesized argument.}
  \item{allow_by}{Whether to invoke the command independently for each group.}
  \item{select_rows}{Whether to evaluate observation qualifiers and provide selected rows.}
  \item{reason}{Stable reason code.}
  \item{message}{Human-readable diagnostic message.}
  \item{rc}{Stata-style integer return code.}
  \item{stage}{Runtime stage reporting the failure.}
  \item{dependency}{Dependency associated with the failure.}
  \item{suggestion}{Suggested action to address the failure.}
  \item{hard_boundary}{Whether the failure hits a project-wide compatibility boundary.}
}
\details{
A handler may update the session and return output for the structured log.
Its call has \code{name}, \code{arguments}, \code{options}, \code{version},
\code{span}, and \code{macros} fields. With row selection enabled, \code{rows}
identifies the selected observations and \code{group_rows} identifies the group
before qualifiers. Grouped calls add \code{group} and \code{group_index}.
The call's \code{option_values} is a named list of argument text, preserving
case. Options with nested parentheses are outside the current syntax subset.
Handlers report expected failures with \code{s2r_abort()}.
}
\value{
\code{s2r_session()} returns a session environment. \code{s2r_register()}
returns it invisibly. \code{s2r_abort()} signals an error condition.
}
