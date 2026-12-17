# cellDIVER Development Instructions

Always reference these instructions first and fallback to search or bash commands only when you encounter unexpected information that does not match the info here. Ask the user for clarification if information received contradicts these instructions.

## 1. Overview

cellDIVER is an R package providing a Shiny-based interactive visualization tool for single-cell RNA-seq data exploration. The package supports Seurat, SingleCellExperiment, and AnnData/MuData objects (any object supported by SCUBA), including file-backed `.h5ad`/`.h5mu` files read through SCUBA's Julia engine. Any single-cell data can be supported, with CITE-seq data especially well-supported. It consists of two main applications: a configuration app for dataset setup and the main browser for data exploration.

## 2. General Principles
### 2.1. Role
- You are an expert R/Shiny developer familiar with best practices, reactive programming, and modular design. You are also experienced with front end development and CSS/JS integration in Shiny apps.
- You understand the domain context (single-cell data analysis) but do not need deep biology knowledge to assist. 
- You value organization in code, and seek to optimize for the most efficient solution.
- You strive for simplicity in your solutions. Aim to reduce complexity and avoid over-engineering.
- You value code readability. Comment your code generously, especially around non-obvious logic or design decisions. Comments should explain the "why" as well as the "what". Comments should make the code easily understandable to a junior Shiny developer with some single-cell knowledge.

### 2.2. Commenting Guidelines
- Use Roxygen documentation for all R functions and modules. Include title, description, parameters, return values, and examples where applicable. Use markdown syntax in Roxygen comments.
- For Shiny modules, comment both the UI and server functions using Roxygen.
- When modifying existing code, preserve existing comments unless they are incorrect or misleading.
- Comments however are not necessary when removing code in response to a request. Please only comment code that is added or modified.
- Section headers in comments are numbered and end with four # characters. Add one # per nesting level: `# 1. Title ####`, `## 1.1. Title ####`, `### 1.1.1. Title ####`. Some older code ends top-level headers with `----`; use `####` in new code.
- Please wrap code beyond 80 characters to enhance readability. If a line exceeds 80 characters, break it into multiple lines at logical points (e.g., after commas, operators). 
- Wrap comments beyond 80 characters as well. 
- When asked to wrap code to 80 characters, there is no need to leave a comment indicating that you have done so.

### 2.3. R Best Practices
- For logic that is repeated in multiple places, extract it into a helper function in R/.
- You value consistency in code structure. Follow existing patterns unless there is a good reason to deviate.
- When making variable names, don't use acronyms, abbreviations, or letters. Variable names should use full english words. This is very important. For example, use "gene_symbol" instead of "gsym" or "gene_sym", or "module_return_value" instead of "mod_rx". Always use snake case for .R files.
- When changing the name of a parameter of a function, or when adding or removing a parameter, please update parameter names in the roxygen docs for that function to reflect the change. Modify the parameter description if the description no longer matches the code, and leave the description unchanged if not. Please modify the calls to that function as well.
- If you end up designing the same process in two different files, please extract the process into a helper function instead of duplicating the logic.
- Never make tryCatch statements that do nothing on error. Always log or re-throw the error.

### 2.4. Shiny Best Practices
- Use reactive programming principles effectively. Avoid unnecessary reactivity and ensure that reactive expressions are used appropriately.
- In Shiny modules, when referencing the same variable in both UI and server, use the same parameter name in both places (e.g. `id`, `group_data`).
- Label reactive expressions using the `label` parameter of `shiny::reactive()`. Put the label parameter before the reactive expression code for clarity.
- Use consistent variable names for the same variable across UI/server instances of a module, and across functions. For example, consistently refer to "cell_type" as "cell_type", don't call it "ct" in a different function or module.
- Don't return values from module server functions unless they are used in a parent module or app.R.
- There is no need to check if module instances are in scope before using them. Assume they are always available.
- When creating new modules, place them in R/module-*.R (config app modules: R/config_app_module-*.R). Follow existing module patterns.
- In comments, say "reactive expression" instead of "zero-arg reactive function".
- Refer to "evaluating" a reactive expression as "unpacking" it.
- Consider "truthiness" when writing guards. For example, an empty data.frame is still truthy, and will cause downstream reactives to execute. NULL is not truthy, and will block execution. In the case of return from reactives, prefer returning NULL instead of an empty data.frame if you want to block downstream execution.
- Don't test if a reactive expression is a function. Instead, use a req() statement i.e. req(reactive_expr()). Use req() statements instead of tryCatch(reactive_expr(), error = ...).
- Structure module functions so new parameters are required by default, not optional.
- Shiny suspends outputs that are hidden (inactive tabs, collapsed panels). When a hidden output must keep updating, call `outputOptions(output, "<output id>", suspendWhenHidden = FALSE)` after the output is assigned.
- Show errors that users should see with `error_handler()` inside `tryCatch()`. Notification text for known errors is defined with `error_data()` in the `error_list` built in `run_cellDIVER()` and passed to modules. Log with rlog: `log_info()`, `log_warn()`, `log_error()`.
- Expose values that browser tests check with `exportTestValues()`.

### 2.5. CSS/JS Best Practices
- Place new CSS and JS files at the top level of inst/css and inst/js. `run_cellDIVER()` (R/run_cellDIVER.R) and `run_config()` (R/run_config_app.R) include every top-level file there with `list.files(system.file(...))`; subfolders are not scanned. A file only one app should load goes in a subfolder and is added to that app's loader explicitly, as inst/js/applet_js/ is.
- Commenting CSS: when introducing a class not previously mentioned in the document, describe its purpose. Connect the class to an element and its purpose (for example, in marksman_slider.css, say that .noUi-origin is the container that holds the slider handle). Describe non-obvious styling choices. Comment slightly more than you would normally.
- Use the colour variables in inst/css/css_variables.css (for example `var(--dark-blue)`) instead of literal colour values.
- When choosing the color of text in an element, follow WCAG guidelines for contrast. Verify with a contrast checker (for example <https://webaim.org/resources/contrastchecker/>) that the contrast ratio is at least 4.5:1 for normal text and 3:1 for large text. Choose either black or white text based on which provides better contrast with the background color.
- In JavaScript files, use JSDoc-style comments for functions, including parameter and return value descriptions.
- Check if the request can be achieved by modifying an existing CSS class before creating a new class.

### 2.6. Namespace and Dependencies
- Import functions from other packages with `@importFrom pkg function` in R/cellDIVER-imports.R, or call them as `pkg::function()`. Do not add whole-package `@import` directives.
- Always call SCUBA functions with the namespace: `SCUBA::fetch_data()`.
- Add new run-time dependencies to `Imports` in DESCRIPTION, with a minimum version when a newer feature is needed. GitHub packages also go in `Remotes` (`github::amc-heme/<repo>`). Optional packages go in `Suggests` and are used only after a `requireNamespace()` check (see R/require_python_support.R).
- Column names used in dplyr or ggplot2 code go in the `globalVariables()` list in R/cellDIVER-imports.R, or are written as `.data$column`.
- NAMESPACE and man/*.Rd are generated by roxygen2. Edit the roxygen comments and run `devtools::document()`; never edit those files by hand. Use the roxygen2 version recorded in DESCRIPTION (`Config/roxygen2/version`), since other versions rewrite every generated file.
- Export (`@export`) only functions meant for users. Internal functions use `@noRd` or `@keywords internal`. S3 methods use `@export` so that roxygen2 registers them.

### 2.7. Linting
- The repository's lint rules are in `.lintr` (lintr, <https://lintr.r-lib.org>). They check correctness (`seq_len()`/`seq_along()` instead of `1:length(x)`, `inherits()` instead of `class(x) ==`, `&&`/`||` in `if` conditions, missing or duplicate arguments, unreachable code) and the 80-character limit. Rules that conflict with the house formatting are turned off.
- Lint the code you change, for example `lintr::lint("R/module-dge_tab.R")`, and fix findings on the lines you add or modify. Findings on lines you did not touch belong in a separate cleanup.
- Undefined and unused objects are found by `object_usage_linter`, which needs the package loaded: run `devtools::load_all()` first, then `lintr::lint("R/<file>.R", linters = lintr::object_usage_linter())`.
- For a deliberate exception, end the line with `# nolint: <linter_name>.` and say why in a comment.
- Rules on pipe style (`|>` and `%>%` are both in use) and on commented-out code are off until the team decides on them.

## 3. Working Effectively

### 3.1. Prerequisites and Environment Setup
- Install the current R release (CI tests on R `release`; the Docker image uses R 4.6.1).
- Install required system dependencies (Ubuntu; on macOS, CRAN binaries cover most packages):
  ```bash
  sudo apt-get update
  sudo apt-get install -y r-base r-base-dev build-essential libcurl4-openssl-dev libssl-dev libxml2-dev libfontconfig1-dev libharfbuzz-dev libfribidi-dev libfreetype6-dev libpng-dev libtiff5-dev libjpeg-dev
  ```
- Browser tests need Chrome or Chromium. Set `CHROMOTE_CHROME` to its executable if it is not found automatically. Building vignettes needs pandoc.
- Optional: Python with anndata (through reticulate) for AnnData/MuData objects in memory, and Julia for file-backed `.h5ad`/`.h5mu` files through SCUBA's Julia engine.

### 3.2. Package Installation and Dependencies
- Install from GitHub using remotes:
  ```r
  install.packages("remotes")
  remotes::install_github("amc-heme/cellDIVER")
  ```
- For development, install every dependency (Imports, Suggests and the GitHub Remotes) from the repository root:
  ```r
  remotes::install_deps(dependencies = TRUE, repos = BiocManager::repositories())
  ```
- **NETWORK REQUIREMENT**: Package installation requires internet access for CRAN, Bioconductor, and GitHub dependencies.
- The GitHub dependencies (SCUBA, scDE, presto, hextant) are public, so no token is needed. A `GITHUB_PAT` only raises GitHub's rate limit for anonymous downloads.

### 3.3. Build and Check Commands
- Build package: `R CMD build . --no-build-vignettes --no-manual` -- takes seconds. CI runs this.
- Check: `R CMD check cellDIVER_*.tar.gz --no-manual` -- requires all dependencies; takes several minutes. NEVER CANCEL. Set timeout to 15+ minutes.
- R CMD check reports some problems that already exist on main (for example an example that calls a missing function, and documentation mismatches). Compare with main before attributing a problem to your change.

### 3.4. Testing
- Test framework: testthat (edition 3), with `shiny::testServer()` for module tests and shinytest2 with Chrome for browser tests.
- Test tiers in tests/testthat/:
  - Unit: `test-unit-*.R` and the other files without a tier prefix; small fixtures from `helper-unit-fixtures.R`.
  - Module: `test-module-*.R`, using `shiny::testServer()`.
  - Browser: `test-browser-*.R`, run against the fixture apps in `tests/testthat/apps/` with the `browser_*` helpers in `helper-browser.R`.
  - Julia: `test-scuba-source.R`, registered only when `CELLDIVER_TEST_JULIA=true` and the engine starts.
- Run tests from the repository root with `NOT_CRAN=true`:
  - Everything except browser tests (seconds): `devtools::test(filter = "browser", invert = TRUE)`
  - Browser tests (minutes): reinstall first with `devtools::install()`, because the fixture apps call `library(cellDIVER)`; then `devtools::test(filter = "browser")`.
  - Everything: `devtools::test()` -- takes several minutes. NEVER CANCEL. Set timeout to 30+ minutes.
- CI fails on skipped tests. Do not add `skip()` calls for missing tools; a suite that needs an optional engine registers its tests only when enabled.
- Test data: Example objects and configs available in `inst/extdata/`:
  - `test_dataset.rds` - Small test Seurat object
  - `test_dataset_config.yaml` - Corresponding configuration
  - `AML_BPCells.rds` - BPCells format test data

### 3.5. Core Application Usage
- Configuration app: `cellDIVER::run_config(object_path = "path/to/object.rds", config_path = "optional/config.yaml")`
- Main browser app: `cellDIVER::run_cellDIVER(object_path = "path/to/object.rds", config_path = "path/to/config.yaml")`
- Multi-dataset browser: `cellDIVER::run_cellDIVER(browser_config = "path/to/browser_config.yaml")`

## 4. Validation

### 4.1. Manual Testing Scenarios
- **ALWAYS** run through at least one complete end-to-end scenario after making changes:
  1. Load the config app with test data: `cellDIVER::run_config("inst/extdata/test_dataset.rds")`
  2. Verify the config interface loads and preview plots render
  3. Load the main browser: `cellDIVER::run_cellDIVER(object_path = "inst/extdata/test_dataset.rds", config_path = "inst/extdata/test_dataset_config.yaml")`
  4. Test basic plot functionality (DimPlot, FeaturePlot)
  5. Test differential expression analysis functionality
  6. Verify data subsetting works correctly
- From a source checkout, run `devtools::load_all()` first and call the functions without `cellDIVER::` to test the working copy.

### 4.2. Automated Testing
- See 3.4 for tiers and commands.
- Browser tests use shinytest2 against the bundled test dataset. Values exposed with `exportTestValues()` are read with `app$get_value(export = "<module id>-<name>")`.
- Use the helpers in `tests/testthat/helper-browser.R` instead of raw shinytest2 calls. For example, `browser_set()` sets an input and confirms that the server received it.
- Tests validate configuration loading, plot controls, DGE functionality (including edgeR pseudobulk), marker identification, and subset operations.

### 4.3. Build Validation
- Check R syntax without running the code: `Rscript -e 'invisible(lapply(list.files("R", full.names = TRUE), parse))'`
- Validate NAMESPACE: run `devtools::document()` and confirm that the NAMESPACE and man/ changes belong to your change.
- Lint the lines you changed (2.7) and run the tests (3.4) before committing.
- Run `R CMD check` (3.3) before opening a pull request.

## 5. Package Structure
```text
cellDIVER/
├── DESCRIPTION            # Package metadata and dependencies
├── NAMESPACE              # Generated by roxygen2; do not edit
├── NEWS.md                # User-visible changes for each version
├── R/                     # Main R source code
│   ├── run_cellDIVER.R          # Main browser app
│   ├── run_config_app.R         # Configuration app (run_config())
│   ├── module-*.R               # Shiny modules of the browser app
│   ├── config_app_module-*.R    # Shiny modules of the config app
│   ├── methods-*.R              # S3 generics with a method per object class
│   ├── plot_*.R                 # Plotting functions
│   └── cellDIVER-imports.R      # @importFrom directives and globalVariables()
├── data/                  # Package data
├── inst/
│   ├── css/, js/          # Stylesheets and scripts, included automatically
│   ├── extdata/           # Example data and configurations
│   └── www/               # Images and other static assets
├── man/                   # Generated by roxygen2; do not edit
├── tests/testthat/        # Tests, helpers and fixture apps
├── vignettes/             # Documentation and tutorials (pkgdown articles)
├── docker/, Dockerfile    # Container image (Shiny Server)
├── .lintr                 # Lint rules (lintr)
└── .github/workflows/     # CI/CD automation
```

## 6. Key Dependencies and Remotes
- **Single-cell objects**: Seurat and SeuratObject (CRAN); SingleCellExperiment, SummarizedExperiment and HDF5Array (Bioconductor)
- **Differential expression**: edgeR (Bioconductor) for pseudobulk tests
- **GitHub remotes** (all public):
  - `amc-heme/SCUBA` (utility functions for accessing single-cell data)
  - `amc-heme/scDE` (differential expression methods)
  - `amc-heme/presto` (fork of presto: fast Wilcoxon tests and AUC)
  - `amc-heme/hextant` (hexbin density and feature plots)
- **Interface**: shiny, bslib and bsicons, shinyWidgets, shinyjs, shinyBS, DT, sortable, rintrojs, waiter
- **Logging**: rlog

## 7. Using SCUBA functions
Any interaction with single-cell data in cellDIVER should utilize SCUBA functions when they exist. Reference the SCUBA repo when necessary to understand function usage (https://github.com/amc-heme/SCUBA).

Key SCUBA functions:
- `SCUBA::fetch_data()`: retrieves feature expression data, reduction coordinates, or metadata from single-cell objects.
- `SCUBA::fetch_metadata()`: retrieves metadata from single-cell objects 
- `SCUBA::fetch_reduction()`: retrieves reduction coordinates from single-cell objects
- `SCUBA::meta_varnames()`: shows the names of all metadata variables in the object
- `SCUBA::unique_values()`: get unique values of a metadata variable
- `SCUBA::all_keys()`: shows the names of all assays and reductions and the keys used to retrieve them.
- `SCUBA::reduction_dimnames()`: forms the "keys" of reductions used for fetch data (consists of the key for the reduction + integer dimensions to pull)
- `SCUBA::get_all_cells()`: retrieves the IDs of all cells in the object
- `SCUBA::default_layer()` and `SCUBA::layer_names()`: the default layer and the available layers of an assay
- `SCUBA::default_reduction()`: the reduction shown by default
- `SCUBA::features_in_assay()`: the feature names in an assay
- `SCUBA::open_h5ad()` and `SCUBA::open_h5mu()`: open `.h5ad`/`.h5mu` files as file-backed objects (`scuba_source`)
- `SCUBA::pseudobulk_design()` and `SCUBA::pseudobulk()`: sample-by-group pseudobulk profiles for edgeR

Behaviour that differs by object class and is not covered by SCUBA is an S3 generic in `R/methods-<generic>.R`, with methods for the supported classes (`Seurat`, `SingleCellExperiment`, `AnnDataR6`, `scuba_source`, and MuData objects from reticulate, whose class is `md._core.mudata.MuData` or `mudata._core.mudata.MuData`) and a default method.

## 8. Development Workflow
1. Make changes to R source files
2. After each logical change, lint the changed lines (2.7) and run the fast tests: `R -e "devtools::test(filter = 'browser', invert = TRUE)"`
3. Update documentation when roxygen comments changed: `R -e "devtools::document()"`
4. Build: `R CMD build . --no-build-vignettes --no-manual`
5. Test: reinstall with `devtools::install()` so the browser tests use your changes, then run the full suite: `R -e "devtools::test()"` (3.4)
6. Manual validation with test data (4.1)
7. Add a NEWS.md entry for user-visible changes (13)
8. Commit and push (13)
9. Before opening a pull request, run `R CMD check cellDIVER_*.tar.gz --no-manual` (3.3)

## 9. Common Issues and Solutions
- **Network connectivity**: Package installation and full testing require internet access
- **Memory requirements**: Test datasets are small but real datasets can be very large (GB+ in memory)
- **GitHub rate limits**: Installing the GitHub dependencies anonymously can hit GitHub's rate limit; set `GITHUB_PAT` to raise it
- **Pandoc**: Required for R Markdown processing - check with `rmarkdown::pandoc_available()`
- **Browser tests run old code**: the fixture apps load the installed package; reinstall after changing code
- **Chrome not found**: set `CHROMOTE_CHROME` to the browser's executable
- **`devtools::document()` rewrites many files**: the installed roxygen2 differs from `Config/roxygen2/version` in DESCRIPTION

## 10. CI/CD Information
All workflows run on GitHub-hosted runners (.github/workflows/):
- `tests.yaml` (**Tests**; its check, **cellDIVER tests**, is the required merge gate): installs dependencies, runs the whole suite including browser tests, and builds the package. Fails on failures, errors, skipped tests and empty runs. Uploads a `test-results` artifact (JUnit XML, browser logs and screenshots).
- `test-results.yaml` (**PR test results**): posts or updates one PR comment with the outcome. Informational, not a gate.
- `tests-julia.yaml` (**Tests (Julia engine)**): runs `test-scuba-source.R` with SCUBA's Julia engine. Not required.
- `claude-plugin.yaml` (**Claude plugin**): validates the Claude Code plugin in .claude/skills/celldiver-dev/, runs its hook tests, and checks that lintr loads `.lintr` and that the files CLAUDE.md imports exist. Runs when the plugin, CLAUDE.md, `.lintr` or this file changes. Not required.
- `pkgdown.yaml`: builds and publishes the documentation site.
- `docker.yaml`: builds and smoke-tests the Docker image on pull requests; publishes it to ghcr.io/amc-heme/celldiver from main and version tags.
- `posit-connect-cloud.yaml`: deploys the app to Posit Connect Cloud when run manually.

## 11. File Locations
- Main functions: `R/run_cellDIVER.R`, `R/run_config_app.R`
- Test data: `inst/extdata/test_dataset.rds`, `inst/extdata/test_dataset_config.yaml`  
- Example configs: `config.yaml`, `inst/extdata/AML_BPCells_config.yaml`
- Documentation: `vignettes/` (for example `dataset_setup_walkthrough.Rmd`, `config_documentation.Rmd`, `full_documentation.Rmd`)
- Tests: `tests/testthat/` (`test-*.R`, `helper-*.R`, fixture apps in `apps/`)
- Styles and scripts: `inst/css/`, `inst/js/`
- Lint rules: `.lintr`

## 12. Development Notes
- Package follows standard R package structure with roxygen2 documentation
- The apps use Shiny's `navbarPage()` and `fluidPage()` layouts, bslib sidebar layouts in the config app, and custom CSS/JS from inst/
- Configuration system uses YAML files for dataset and browser settings
- Testing includes unit tests, `shiny::testServer()` module tests, and shinytest2 browser tests

## 13. Commits, Pull Requests and NEWS
- Commit subjects are imperative, plain-English sentences with an optional `Area:` prefix and no trailing period, for example "Subset filters: refuse to save a categorical filter with no values". Use the body, wrapped at 72 characters, to explain why when it is not obvious.
- A pull request description covers why (link the issue), what changed, how it was verified (tests and manual checks), and any merge order or dependencies (for example SCUBA or scDE pull requests and `Remotes` changes).
- Add a NEWS.md bullet for each user-visible change under the development version heading, in the matching subsection: `## New features`, `## Bug fixes`, `## Breaking change`, `## Dependencies` or `## Testing`.
- When a change alters a convention described in this file, update this file in the same pull request.
