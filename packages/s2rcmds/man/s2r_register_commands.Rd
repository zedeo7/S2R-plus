\name{s2r_register_commands}
\alias{s2r_register_commands}
\title{Register S2R+ data and statistics commands}
\usage{
s2r_register_commands(session)
}
\arguments{
  \item{session}{An S2R+ runtime session.}
}
\description{
Registers local DTA input and output, in-memory frames, data management,
unweighted descriptive statistics, ordinary least squares, binary logistic
regression and postestimation. This includes \code{ttest}, \code{tabulate},
\code{estimates}, \code{predict}, \code{test} and \code{lincom}.
The \code{save}, \code{log}, \code{file} and \code{postfile} command subsets
require an explicitly authorized output directory in the supplied session.
}
\value{The session, invisibly, after updating its command registry.}
