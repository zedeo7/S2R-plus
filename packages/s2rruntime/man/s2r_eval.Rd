\name{s2r_eval}
\alias{s2r_eval}
\title{Evaluate a parsed expression}
\description{
Evaluate a supported Stata-style expression over the session's observations
with explicit numeric missing-value semantics.
}
\usage{
s2r_eval(expression, session, rows = NULL, span = NULL, macros = list(),
         positions = NULL)
}
\arguments{
  \item{expression}{An expression string or an AST from \code{s2rparser::s2r_parse_expression()}.}
  \item{session}{A script execution session.}
  \item{rows}{Observation indices, defaulting to all observations.}
  \item{span}{Optional source span for a string expression.}
  \item{macros}{Macro expansion events from the statement that contains the expression.}
  \item{positions}{Optional matrix mapping expression characters to source line and column.}
}
\value{A numeric or character scalar or vector. Logical operations return numeric zero or one.}
