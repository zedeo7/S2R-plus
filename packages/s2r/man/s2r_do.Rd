\name{s2r_do}
\alias{s2r_do}
\title{Run a local do-file}
\usage{
s2r_do(path, stop_on_error = TRUE, version = 19, output_dir = NULL)
}
\arguments{
  \item{path}{A path to a local UTF-8 do-file. Relative data paths in the
  script are resolved from the current working directory.}
  \item{stop_on_error}{Whether to halt on the first uncaptured execution error.}
  \item{version}{Initial target language version recorded in the session.}
  \item{output_dir}{An existing trusted local directory explicitly authorized
  for script output. The default is no file output authorization.}
}
\value{An \code{s2r_result} with execution status, data, returned statistics,
  estimation results, diagnostics, and a command log.}
\description{Creates an isolated runtime session with the built-in commands
  and runs a local do-file. The supported language and command subset is
  experimental.}
