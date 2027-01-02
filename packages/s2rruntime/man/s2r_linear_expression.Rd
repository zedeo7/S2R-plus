\name{s2r_linear_expression}
\alias{s2r_linear_expression}
\title{Parse a linear combination of coefficient names}
\description{Validates a Stata expression and extracts a constant and a vector
of coefficient weights for postestimation commands.}
\usage{
s2r_linear_expression(text, coefficients, span = NULL, macros = list(), version = 19)
}
\arguments{
  \item{text}{A Stata expression with plain coefficient names or explicit
  \code{_b[name]} references.}
  \item{coefficients}{Available coefficient names, in covariance matrix order.}
  \item{span,macros}{Source location and macro expansion provenance.}
  \item{version}{Effective Stata syntax version.}
}
\value{A list with coefficient weights and an additive constant.}
