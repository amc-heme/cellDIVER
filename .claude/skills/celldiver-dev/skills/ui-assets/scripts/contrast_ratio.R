# WCAG 2 contrast ratio between a text colour and a background colour, or the
# better text colour (black or white) for one background colour.
#
#   Rscript contrast_ratio.R <text colour> <background colour>
#   Rscript contrast_ratio.R <background colour>
#
# Colours can be hex (#4E7CE0, #4E7CE080, #fff), R colour names (white,
# steelblue), rgb()/rgba() values, or variables from
# inst/css/css_variables.css (--mid-blue or var(--mid-blue)). A
# semi-transparent text colour is blended onto the background first.
#
# WCAG 2 level AA needs 4.5:1 for normal text and 3:1 for large text (at
# least 18pt, or 14pt bold); level AAA needs 7:1 and 4.5:1.

## 1. Colours ####
project_directory <- function() {
  directory <- Sys.getenv("CLAUDE_PROJECT_DIR")
  if (nzchar(directory)) return(directory)
  root <- suppressWarnings(tryCatch(
    system2("git", c("rev-parse", "--show-toplevel"), stdout = TRUE,
            stderr = FALSE),
    error = function(error) character()
  ))
  if (length(root) == 1L && is.null(attr(root, "status"))) root else getwd()
}

# Named vector of the custom properties in css_variables.css.
css_variables <- function() {
  path <- file.path(project_directory(), "inst", "css", "css_variables.css")
  if (!file.exists(path)) return(character())
  lines <- readLines(path, warn = FALSE)
  matches <- regmatches(
    lines,
    regexec("^[[:space:]]*(--[A-Za-z0-9_-]+)[[:space:]]*:[[:space:]]*([^;]+);",
            lines)
  )
  matches <- Filter(function(match) length(match) == 3L, matches)
  values <- vapply(matches, function(match) trimws(match[[3]]), character(1))
  names(values) <- vapply(matches, function(match) match[[2]], character(1))
  values
}

# c(red, green, blue, alpha) with channels 0-255 and alpha 0-1.
parse_colour <- function(colour, variables, depth = 0L) {
  colour <- trimws(colour)
  colour <- sub("^var[(][[:space:]]*(--[^),[:space:]]+).*[)]$", "\\1", colour)
  if (startsWith(colour, "--")) {
    if (!colour %in% names(variables) || depth > 5L) {
      stop("Unknown CSS variable: ", colour, call. = FALSE)
    }
    return(parse_colour(variables[[colour]], variables, depth + 1L))
  }
  functional <- regmatches(
    colour, regexec("^rgba?[(]([^)]*)[)]$", colour, ignore.case = TRUE)
  )[[1]]
  if (length(functional) == 2L) {
    parts <- as.numeric(trimws(strsplit(functional[[2]], "[,/ ]+")[[1]]))
    if (length(parts) == 3L) parts <- c(parts, 1)
    if (length(parts) != 4L || anyNA(parts)) {
      stop("Not a colour: ", colour, call. = FALSE)
    }
    return(parts)
  }
  if (grepl("^#[0-9A-Fa-f]{3,4}$", colour)) {
    digits <- strsplit(substring(colour, 2), "")[[1]]
    colour <- paste0("#", paste(rep(digits, each = 2), collapse = ""))
  }
  rgb <- tryCatch(
    grDevices::col2rgb(colour, alpha = TRUE)[, 1],
    error = function(error) NULL
  )
  if (is.null(rgb)) stop("Not a colour: ", colour, call. = FALSE)
  c(rgb[1:3], rgb[[4]] / 255)
}

hex <- function(rgb) {
  sprintf("#%02X%02X%02X", round(rgb[[1]]), round(rgb[[2]]), round(rgb[[3]]))
}

## 2. WCAG contrast ####
# Relative luminance (WCAG 2; sRGB threshold 0.04045).
relative_luminance <- function(rgb) {
  channels <- rgb[1:3] / 255
  linear <- ifelse(
    channels <= 0.04045, channels / 12.92, ((channels + 0.055) / 1.055)^2.4
  )
  sum(c(0.2126, 0.7152, 0.0722) * linear)
}

contrast_ratio <- function(text, background) {
  # Blend a semi-transparent text colour onto the background.
  text[1:3] <- text[[4]] * text[1:3] + (1 - text[[4]]) * background[1:3]
  luminances <- c(relative_luminance(text), relative_luminance(background))
  (max(luminances) + 0.05) / (min(luminances) + 0.05)
}

verdict <- function(ratio, needed) {
  if (ratio >= needed) "pass" else "FAIL"
}

describe <- function(original, rgb) {
  if (identical(toupper(original), hex(rgb))) original else
    sprintf("%s (%s)", original, hex(rgb))
}

## 3. Main ####
main <- function(arguments) {
  if (!length(arguments) %in% c(1L, 2L)) {
    cat("Usage: Rscript contrast_ratio.R [<text colour>] <background colour>\n")
    return(2L)
  }
  variables <- css_variables()
  colours <- lapply(arguments, parse_colour, variables = variables)
  background <- colours[[length(colours)]]
  if (background[[4]] < 1) {
    cat("Note: the background is semi-transparent; treated as opaque.\n")
    background[[4]] <- 1
  }

  if (length(arguments) == 1L) {
    on_white <- contrast_ratio(c(255, 255, 255, 1), background)
    on_black <- contrast_ratio(c(0, 0, 0, 1), background)
    better <- if (on_white >= on_black) "white (#FFFFFF)" else "black (#000000)"
    cat(sprintf(
      "Background %s: white text %.2f:1, black text %.2f:1. Use %s text.\n",
      describe(arguments[[1]], background), on_white, on_black, better
    ))
    if (max(on_white, on_black) < 4.5) {
      cat("Neither reaches 4.5:1; use large text or change the background.\n")
    }
    return(0L)
  }

  ratio <- contrast_ratio(colours[[1]], background)
  cat(sprintf(
    "%s on %s: %.2f:1\n",
    describe(arguments[[1]], colours[[1]]),
    describe(arguments[[2]], background), ratio
  ))
  cat(sprintf("  AA  normal text (4.5:1): %s\n", verdict(ratio, 4.5)))
  cat(sprintf("  AA  large text  (3:1):   %s\n", verdict(ratio, 3)))
  cat(sprintf("  AAA normal text (7:1):   %s\n", verdict(ratio, 7)))
  cat(sprintf("  AAA large text  (4.5:1): %s\n", verdict(ratio, 4.5)))
  if (ratio >= 4.5) 0L else 1L
}

status <- tryCatch(
  main(commandArgs(trailingOnly = TRUE)),
  error = function(error) {
    cat(conditionMessage(error), "\n", sep = "")
    2L
  }
)
quit(save = "no", status = status)
