\name{s2r_read_dta}
\alias{s2r_read_dta}
\title{Read a local Stata-format dataset}
\usage{
s2r_read_dta(path, encoding = NULL)
}
\arguments{
  \item{path}{A path to an existing local DTA file.}
  \item{encoding}{Optional source encoding passed to haven.}
}
\description{
Reads through \pkg{haven}. Variable and value labels, extended missing values
and file and column metadata exposed by the installed haven version are kept.
}
\value{An \code{s2r_data} object.}
\seealso{\code{\link{s2r_data_metadata}}}
