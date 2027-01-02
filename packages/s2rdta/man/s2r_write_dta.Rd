\name{s2r_write_dta}
\alias{s2r_write_dta}
\title{Write a local Stata-format dataset}
\usage{
s2r_write_dta(data, path, version = 14L, overwrite = FALSE)
}
\arguments{
  \item{data}{An \code{s2r_data} object or a data frame.}
  \item{path}{A local output filename inside an existing directory.}
  \item{version}{DTA writer version from 8 through 15. Version 14 is the
  default. Version 15 writes the file format intended for Stata/MP.}
  \item{overwrite}{Whether to replace an existing destination.}
}
\description{
Writes with \pkg{haven} and publishes the completed file from the destination
directory. Creating an exclusive destination requires file system hard link
support. Replacement uses a rename. A rejected write leaves an existing
destination in place.
}
\details{
Haven writes variable labels, value labels, extended numeric missing values
and display formats. Writing dataset notes and structured haven metadata
requires haven 2.6.0 or later. Exact file metadata and storage types depend on
the chosen DTA version and the installed haven version. Factor levels are
encoded as value labels, dates and times use the DTA representation in UTC,
and R row names are omitted.
Files earlier than version 13 reject strings longer than 244 bytes.
Non-ASCII text warns when writing formats earlier than version 14.
}
\value{The normalized output path, invisibly.}
\seealso{\code{\link{s2r_read_dta}}}
