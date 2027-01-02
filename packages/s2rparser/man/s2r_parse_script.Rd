\name{s2r_parse_script}
\alias{s2r_parse_script}
\alias{s2r_expand_macros}
\alias{s2r_parse_command}
\alias{s2r_parse_expression}
\title{Parse S2R+ Source Statements}
\description{
Process source lines into logical statements, expand the current macro
references, and parse command or expression syntax into structured data.
}
\usage{
s2r_parse_script(lines, file = "<text>")
s2r_expand_macros(statement, locals = list(), globals = list())
s2r_parse_command(expanded)
s2r_parse_expression(text, span = NULL, macros = list(), positions = NULL,
                     version = 19)
}
\arguments{
  \item{version}{Effective language version for expression parsing. Version 4
  gives unary signs precedence over exponentiation.}
  \item{lines}{Character vector of physical lines, or one multiline string.}
  \item{file}{Source label used in spans.}
  \item{statement}{Logical statement returned by \code{s2r_parse_script()}.}
  \item{locals, globals}{Named lists, named character vectors or environments
  of macro values. Unbound references expand to the empty string.}
  \item{expanded}{Expanded statement returned by \code{s2r_expand_macros()},
  or one character string containing a command.}
  \item{text}{One character string containing an expression.}
  \item{span}{Optional source span, with one-based inclusive positions.}
  \item{macros}{Optional macro expansion events for diagnostic context.}
  \item{positions}{Optional source position matrix for each input character,
  such as \code{if_positions} returned by \code{s2r_parse_command()}.}
}
\value{
\code{s2r_parse_script()} returns a list of statements with \code{text},
\code{span} and a character position map. \code{s2r_expand_macros()} returns
the expanded statement with updated positions and \code{macros}, a list
of expansion events recording the scope, name and source span. Each span has
\code{file}, \code{line}, \code{column}, \code{end_line} and \code{end_column}.

\code{s2r_parse_command()} returns a list with \code{name}, \code{args},
\code{arguments_span}, \code{arguments_positions}, \code{if_span},
\code{if_positions},
\code{if_text}, \code{in_text}, \code{options}, \code{prefixes}, \code{by},
\code{by_sort}, \code{version}, \code{span} and \code{macros}. An empty command
produces \code{NULL}. Arguments and options remain text for command-specific
parsing.

\code{s2r_parse_expression()} returns an expression tree. Node types include
\code{literal}, \code{missing}, \code{variable}, \code{call}, \code{unary}
and \code{binary}. Missing values carry tags, with the empty string representing
the system missing value. The root carries the source span and macro events.
}
\details{
The front end supports newline and semicolon delimiters, full-line star
comments, slash comments, block comments and slash continuations. Macro
expansion uses state supplied for the current statement. The implemented
forms cover local and global references, nested names and escaping.
Expression nodes represent the supported numeric and string literal syntax,
names, function calls and elementary operators. Evaluation is the caller's
responsibility. Parser failures signal \code{s2r_parse_error} with \code{code},
\code{phase}, \code{span}, \code{macros} and \code{prefixes} fields.
}
\examples{
script <- s2r_parse_script(c("* example", "generate twice = x * 2"))
s2r_parse_command(s2r_expand_macros(script[[1L]]))
s2r_parse_expression("x * (2 + .5)")
}
