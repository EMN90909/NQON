# SPDX-License-Identifier: Apache-2.0
nqon_parse <- function(text) {
  n <- nchar(text, type = "bytes")
  chars <- strsplit(text, "", fixed = TRUE)[[1]]
  len <- length(chars)
  i <- 1L

  skip_trivia <- function() {
    while (i <= len) {
      c <- chars[i]
      if (c %in% c(" ", "\t", "\n", "\r")) { i <<- i + 1L; next }
      if (c == "/" && i + 1L <= len && chars[i + 1L] == "/") {
        i <<- i + 2L
        while (i <= len && chars[i] != "\n") i <<- i + 1L
        next
      }
      break
    }
  }

  parse_str <- function() {
    i <<- i + 1L
    out <- character()
    while (i <= len) {
      c <- chars[i]; i <<- i + 1L
      if (c == '"') return(paste0(out, collapse = ""))
      if (c == "\\") { out <- c(out, chars[i]); i <<- i + 1L }
      else out <- c(out, c)
    }
    stop("unterminated string")
  }

  parse_key <- function() {
    if (chars[i] == '"') return(parse_str())
    start <- i
    while (i <= len && grepl("[A-Za-z0-9_-]", chars[i])) i <<- i + 1L
    paste0(chars[start:(i - 1L)], collapse = "")
  }

  parse_entries <- function(exp) {
    out <- list()
    while (TRUE) {
      skip_trivia()
      if (!exp && i > len) break
      if (exp && i <= len && chars[i] == "}") { i <<- i + 1L; break }
      k <- parse_key()
      skip_trivia()
      if (chars[i] == "=") { i <<- i + 1L; v <- parse_val() }
      else if (chars[i] == "{") { i <<- i + 1L; v <- parse_entries(TRUE) }
      else stop("expected '=' or '{'")
      if (!is.null(out[[k]])) stop("duplicate key")
      out[[k]] <- v
      skip_trivia()
      if (i <= len && chars[i] == ",") i <<- i + 1L
    }
    out
  }

  parse_val <- function() {
    skip_trivia()
    c <- chars[i]
    if (c == '"') return(parse_str())
    if (c == "{") { i <<- i + 1L; return(parse_entries(TRUE)) }
    if (c == "[") {
      i <<- i + 1L
      arr <- list()
      while (TRUE) {
        skip_trivia()
        if (i <= len && chars[i] == "]") { i <<- i + 1L; break }
        arr[[length(arr) + 1L]] <- parse_val()
        skip_trivia()
        if (i <= len && chars[i] == ",") i <<- i + 1L
      }
      return(arr)
    }
    start <- i
    while (i <= len && !(chars[i] %in% c(" ", "\t", "\n", "\r", ",", "=", "{", "}", "[", "]", '"'))) i <<- i + 1L
    tok <- paste0(chars[start:(i - 1L)], collapse = "")
    if (tok == "true") return(TRUE)
    if (tok == "false") return(FALSE)
    if (tok == "null") return(NULL)
    tok
  }

  skip_trivia()
  if (i <= len && chars[i] == "{") { i <<- i + 1L; parse_entries(TRUE) } else parse_entries(FALSE)
}

txt <- paste(readLines("examples/project-latest.nqon", warn = FALSE), collapse = "\n")
doc <- nqon_parse(txt)
stopifnot(doc$name == "demo", doc$version == ">", isTRUE(doc$private), doc$packages$forge == ">")
cat("R_BINDINGS_OK\n")
