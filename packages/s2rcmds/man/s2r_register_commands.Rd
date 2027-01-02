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
Registers \code{use}, \code{append}, \code{merge}, \code{reshape},
\code{generate}, \code{replace}, \code{summarize}, \code{regress} and
\code{predict} in the supplied session. The command subset covers local DTA
input, keyed joins and numeric-period reshaping, plain variable names,
unweighted summaries, full-rank ordinary least squares, linear predictions
and residuals.
}
\value{The session, invisibly, after updating its command registry.}
