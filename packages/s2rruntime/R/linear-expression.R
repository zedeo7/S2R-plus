s2r_linear_expression <- function(text, coefficients, span = NULL, macros = list(), version = 19) {
  tree <- s2rparser::s2r_parse_expression(text, span, macros, version = version)
  terms <- stats::setNames(rep.int(0, length(coefficients)), coefficients)
  fail <- function() {
    s2r_abort("nonlinear_contrast", "Expected a linear combination of named coefficients.",
              stage = "postestimation", suggestion = "Use coefficient names and arithmetic with constants.")
  }
  linear <- function(node) {
    if (node$type == "literal" && is.numeric(node$value)) {
      return(list(weights = terms, constant = node$value))
    }
    if (node$type %in% c("variable", "coefficient")) {
      if (!node$name %in% coefficients) {
        s2r_abort("unknown_coefficient", sprintf("Coefficient '%s' was not found.", node$name),
                  stage = "postestimation", rc = 111L,
                  suggestion = "Use the coefficient names from the fitted model.")
      }
      weights <- terms
      weights[[node$name]] <- 1
      return(list(weights = weights, constant = 0))
    }
    if (node$type == "unary" && node$op %in% c("+", "-")) {
      value <- linear(node$operand)
      return(if (node$op == "-") lapply(value, `*`, -1) else value)
    }
    if (node$type != "binary" || !node$op %in% c("+", "-", "*", "/")) fail()
    left <- linear(node$left)
    right <- linear(node$right)
    if (node$op == "+") return(Map(`+`, left, right))
    if (node$op == "-") return(Map(`-`, left, right))
    if (node$op == "/" && !any(right$weights != 0) && right$constant != 0) {
      return(lapply(left, `/`, right$constant))
    }
    if (node$op == "*") {
      if (!any(left$weights != 0)) return(lapply(right, `*`, left$constant))
      if (!any(right$weights != 0)) return(lapply(left, `*`, right$constant))
    }
    fail()
  }
  result <- linear(tree)
  if (any(!is.finite(unlist(result, use.names = FALSE)))) fail()
  result
}
