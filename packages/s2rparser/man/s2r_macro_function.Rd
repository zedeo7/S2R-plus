\name{s2r_macro_function}
\alias{s2r_macro_function}
\title{Evaluate a supported extended macro function}
\usage{
s2r_macro_function(text, locals = list(), globals = list(),
                   span = NULL, macros = list())
}
\arguments{
  \item{text}{Function syntax after the colon, without the colon itself.}
  \item{locals,globals}{Lists or environments containing macro values.}
  \item{span}{Optional source location for a diagnostic.}
  \item{macros}{Earlier macro expansion events.}
}
\description{
Evaluates the text-only subset \code{word count}, \code{word # of},
\code{copy}, \code{strlen} and \code{ustrlen}. Quoted words are single
tokens. Undefined macros are represented by empty strings.
}
\value{One character string.}
