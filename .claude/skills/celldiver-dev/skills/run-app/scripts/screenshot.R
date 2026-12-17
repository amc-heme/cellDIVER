# Screenshot a running Shiny app with headless Chrome (chromote, installed
# with shinytest2).
#
#   Rscript screenshot.R <url> <output.png> [--wait <seconds>]
#                        [--width <px>] [--height <px>]
#
# Waits until Shiny is connected and idle (up to --wait seconds, default 60),
# then saves a PNG of the whole page. Chrome is found the same way the
# browser tests find it (CHROMOTE_CHROME, or the default install location).

parse_arguments <- function(arguments) {
  if (length(arguments) < 2L) {
    stop(
      "Usage: Rscript screenshot.R <url> <output.png> [--wait <seconds>] ",
      "[--width <px>] [--height <px>]",
      call. = FALSE
    )
  }
  settings <- list(
    url = arguments[[1]], output = arguments[[2]],
    wait = 60, width = 1440, height = 1000
  )
  rest <- arguments[-(1:2)]
  position <- 1L
  while (position <= length(rest)) {
    name <- sub("^--", "", rest[[position]])
    if (!name %in% c("wait", "width", "height") ||
        position == length(rest)) {
      stop("Unknown or incomplete argument: ", rest[[position]], call. = FALSE)
    }
    settings[[name]] <- as.numeric(rest[[position + 1L]])
    position <- position + 2L
  }
  settings
}

settings <- parse_arguments(commandArgs(trailingOnly = TRUE))
session <- chromote::ChromoteSession$new(
  width = settings$width, height = settings$height
)
invisible(session$Page$navigate(settings$url))

# Shiny marks the page with the "shiny-busy" class while it recalculates.
state_script <- paste(
  "(window.Shiny && Shiny.shinyapp && Shiny.shinyapp.isConnected() &&",
  "!document.documentElement.classList.contains('shiny-busy'))",
  "? 'idle' : 'busy'"
)
deadline <- Sys.time() + settings$wait
repeat {
  state <- tryCatch(
    session$Runtime$evaluate(state_script)$result$value,
    error = function(error) "busy"
  )
  if (identical(state, "idle")) break
  if (Sys.time() > deadline) {
    message("Shiny did not become idle in time; taking the screenshot anyway.")
    break
  }
  Sys.sleep(0.5)
}
# Plots draw just after Shiny goes idle.
Sys.sleep(2)
invisible(session$screenshot(filename = settings$output, selector = "html"))
invisible(session$close())
message("Saved ", settings$output)
