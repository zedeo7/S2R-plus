\name{s2r_missing_tag}
\alias{s2r_missing_tag}
\alias{s2r_tagged_missing}
\title{Inspect and construct tagged numeric missing values}
\usage{
s2r_missing_tag(x)

s2r_tagged_missing(tag)
}
\arguments{
  \item{x}{A vector of values.}
  \item{tag}{Character vector with letters a through z.}
}
\description{
These helpers expose the numeric missing representation used by haven.
}
\value{
\code{s2r_missing_tag()} returns character with \code{NA} for a nonmissing
value, \code{""} for an ordinary missing value, and the letter for a
tagged missing value.
\code{s2r_tagged_missing()} returns tagged numeric missing values.
}
