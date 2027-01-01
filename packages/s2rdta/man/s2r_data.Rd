\name{s2r_data}
\alias{s2r_data}
\alias{as.data.frame.s2r_data}
\alias{s2r_data_metadata}
\title{Construct and inspect interpreter data}
\usage{
s2r_data(data)

\method{as.data.frame}{s2r_data}(x, row.names = NULL, optional = FALSE, ...)

s2r_data_metadata(data)
}
\arguments{
  \item{data}{A data frame for \code{s2r_data()}, or an \code{s2r_data}
  object for \code{s2r_data_metadata()}.}
  \item{x}{An \code{s2r_data} object.}
  \item{row.names}{Optional explicit row names.}
  \item{optional, ...}{Arguments of the generic retained for method compatibility.}
}
\description{
Stores columns, row names and file and column attributes in a base data frame.
Converting a subclass such as tibble drops the frame's subclass behavior.
Labelled columns and their underlying values remain intact.
}
\value{
\code{s2r_data()} returns an \code{s2r_data} object.
\code{as.data.frame()} returns its base data frame.
\code{s2r_data_metadata()} returns \code{dataset} and \code{columns}, the
dataset metadata attributes and per-column attribute lists.
}
