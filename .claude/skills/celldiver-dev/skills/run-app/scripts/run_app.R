# Start cellDIVER's browser app or config app from the working copy
# (pkgload::load_all(), so no reinstall is needed) with the bundled test
# dataset.
#
#   Rscript run_app.R [browser|config] [--port <n>] [--object <path>]
#                     [--config <path>]
#
# Defaults: the browser app on port 4848 and the config app on 4849, both
# with inst/extdata/test_dataset.rds and test_dataset_config.yaml. Shiny
# prints "Listening on http://127.0.0.1:<port>" when the app is ready. The app
# runs until the process is stopped.

`%||%` <- function(x, y) if (is.null(x)) y else x

parse_arguments <- function(arguments) {
  settings <- list(app = "browser")
  position <- 1L
  while (position <= length(arguments)) {
    argument <- arguments[[position]]
    if (argument %in% c("browser", "config")) {
      settings$app <- argument
    } else if (argument %in% c("--port", "--object", "--config") &&
               position < length(arguments)) {
      settings[[sub("^--", "", argument)]] <- arguments[[position + 1L]]
      position <- position + 1L
    } else {
      stop("Unknown argument: ", argument, call. = FALSE)
    }
    position <- position + 1L
  }
  settings
}

settings <- parse_arguments(commandArgs(trailingOnly = TRUE))
root <- suppressWarnings(
  system2("git", c("rev-parse", "--show-toplevel"), stdout = TRUE,
          stderr = FALSE)
)
if (length(root) != 1L || !is.null(attr(root, "status"))) root <- getwd()

port <- as.integer(
  settings$port %||% if (settings$app == "browser") 4848L else 4849L
)
object_path <- settings$object %||%
  file.path(root, "inst", "extdata", "test_dataset.rds")
config_path <- settings$config %||%
  file.path(root, "inst", "extdata", "test_dataset_config.yaml")

pkgload::load_all(root, quiet = TRUE, helpers = FALSE)
message(sprintf(
  "Starting the %s app with %s on port %d", settings$app,
  basename(object_path), port
))

if (settings$app == "browser") {
  # run_cellDIVER() returns a shinyApp object that carries its own port and
  # host options.
  application <- run_cellDIVER(
    object_path = object_path,
    config_path = config_path,
    port = port,
    host = "127.0.0.1",
    launch_browser = FALSE,
    dev_mode = TRUE
  )
  shiny::runApp(application)
} else {
  # run_config() has no port argument, so runApp() sets it.
  application <- run_config(
    object_path = object_path,
    config_path = config_path
  )
  shiny::runApp(
    application, port = port, host = "127.0.0.1", launch.browser = FALSE
  )
}
