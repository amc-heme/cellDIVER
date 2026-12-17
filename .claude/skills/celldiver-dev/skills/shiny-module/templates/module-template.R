# Template for a cellDIVER Shiny module. Copy it to R/module-<name>.R, replace
# every "example_widget" with the module's name (full words, snake case), and
# rewrite the roxygen text. It shows the house patterns: roxygen on both
# functions with @noRd, ns() for every ID, numbered section headers, labelled
# reactive expressions, req() guards, error_handler() in tryCatch(), and
# exportTestValues() for browser tests.

#' Example widget (UI)
#'
#' Shows a menu of metadata variables and a one-line summary of the cell
#' counts per group for the variable chosen.
#'
#' @param id The module's namespace ID. Use the same ID in
#'   `example_widget_server()`.
#' @param label Text shown above the menu.
#'
#' @return A `tagList()` with the module's UI.
#'
#' @noRd
example_widget_ui <-
  function(
    id,
    label
    ){
    # Namespace function: prevents conflicts with IDs defined in other modules
    ns <- NS(id)

    tagList(
      selectInput(
        inputId = ns("group_by"),
        label = label,
        choices = NULL
      ),
      textOutput(outputId = ns("group_summary"))
    )
  }

#' Example widget (server)
#'
#' @param id The module's namespace ID, the same as in `example_widget_ui()`.
#' @param object A reactive expression returning the single-cell object.
#' @param metadata_variables A reactive expression returning the names of the
#'   metadata variables to offer in the menu.
#' @param error_list A list of errors created with `error_data()` that this
#'   module explains to the user (a sub-list of `error_list` in
#'   `run_cellDIVER()`).
#'
#' @return A reactive expression with the chosen metadata variable. Return a
#'   value only when the parent module uses it.
#'
#' @noRd
example_widget_server <-
  function(
    id,
    object,
    metadata_variables,
    error_list
    ){
    moduleServer(
      id,
      function(input, output, session){
        # 1. Offer the metadata variables in the menu ####
        observeEvent(
          metadata_variables(),
          {
            updateSelectInput(
              session,
              inputId = "group_by",
              choices = metadata_variables()
            )
          }
        )

        # 2. Count cells per group ####
        # Returns NULL, not an empty table, when the counts cannot be made:
        # NULL is not truthy, so req() stops everything downstream.
        group_counts <- reactive(
          label = glue("{id}: Count cells per group"),
          {
            req(object(), input$group_by)

            tryCatch(
              {
                group_values <-
                  SCUBA::fetch_metadata(
                    object(),
                    vars = input$group_by,
                    return_class = "vector"
                  )
                table(group_values)
              },
              error = function(err_cnd){
                # Log the error and notify the user. error_handler() matches
                # the message against error_list and otherwise shows a
                # generic notification with a link for reporting the issue.
                error_handler(
                  session,
                  err_cnd = err_cnd,
                  error_list = error_list,
                  source_reactive = glue("group_counts, {id} module")
                )
                NULL
              }
            )
          }
        )

        # 3. Summary text ####
        output$group_summary <- renderText({
          counts <- group_counts()
          req(counts)
          paste0(
            length(counts), " groups; the largest is ",
            names(counts)[which.max(counts)], " (", max(counts), " cells)"
          )
        })

        # 4. Values for browser tests ####
        # Read in shinytest2 with app$get_value(export = "<id>-group_counts").
        exportTestValues(
          group_counts = group_counts()
        )

        # 5. Return value for the parent module ####
        reactive(
          label = glue("{id}: Chosen group-by variable"),
          {
            input$group_by
          }
        )
      }
    )
  }
