---
name: scuba-data-access
description: How cellDIVER reads single-cell data through SCUBA, which object classes it supports (Seurat, SingleCellExperiment, AnnData/MuData through Python, file-backed .h5ad/.h5mu through Julia), and where class-specific behaviour lives. Use when code reads expression, metadata, reductions, cells or assays from an object, when adding support for an object type, or when editing R/methods-*.R or R/load_single_cell_object.R.
paths:
  - R/methods-*.R
  - R/load_single_cell_object.R
  - R/require_python_support.R
---

# Single-cell data access

## Overview

cellDIVER never reads an object's internals directly. Every read goes through
a `SCUBA::` function, which works the same way for every supported class.
Behaviour that does differ by class is an S3 method in `R/methods-*.R`.
SCUBA is a GitHub dependency (`amc-heme/SCUBA`). Its documentation
(`?SCUBA::fetch_data`, <https://github.com/amc-heme/SCUBA>) is the reference
for arguments. This is section 7 of `.github/copilot-instructions.md`.

## When to Use

- Code that needs expression values, metadata, reductions, cell IDs, assays
  or layers.
- Supporting a new object class, or changing behaviour for one class.
- Problems that appear for only one object type.

## Core Concepts

### Always call SCUBA, always qualified

Write `SCUBA::fetch_metadata(object, vars = ...)`. Every SCUBA call in `R/`
is namespace-qualified; keep it that way. Do not reach into objects with
`object@meta.data`, `object[[...]]`, `GetAssayData()`, `colData()` or
`$obs`: that code works for one class and breaks the others.

The functions cellDIVER uses most:

| Function | Returns |
| --- | --- |
| `fetch_metadata(object, vars, cells, full_table, return_class)` | metadata columns (data frame, or a vector with `return_class = "vector"`) |
| `unique_values(object, var)` | unique values of a metadata variable |
| `fetch_data(object, vars, layer, cells)` | expression, metadata or reduction values by key |
| `get_all_cells(object)` | all cell IDs |
| `default_layer(object)`, `layer_names(object, assay)` | layer names |
| `features_in_assay(object, assay)` | feature names in an assay |
| `default_reduction(object)`, `fetch_reduction(object, reduction, cells, dims)`, `reduction_dimnames(object, reduction, dims)` | reductions and the keys used to fetch their coordinates |
| `meta_varnames(object)` | names of all metadata variables |
| `all_keys(object)` | assay and reduction keys used by `fetch_data()` |
| `n_unique(object, meta_var)`, `fetch_cells(object, meta_var, meta_levels)` | number of levels, and the cells in chosen levels |
| `pseudobulk_design(object, sample_by, group_by, cells)`, `pseudobulk(...)` | pseudobulk profiles for edgeR DGE |
| `open_h5ad(path)`, `open_h5mu(path)` | open a file-backed object (`scuba_source`) |

Check the exact arguments in SCUBA's help before using one; do not guess
them.

### Supported classes and S3 methods

Generics such as `assay_names()`, `check_dataset()`, `make_key()`,
`reduction_names()`, `relabel_axis()`, `update_object_metadata()` and
`make_subset()` have one file each (`R/methods-<generic>.R`), with a method
per class:

| Class | Object |
| --- | --- |
| `Seurat` | Seurat v5 objects, including BPCells-backed layers |
| `SingleCellExperiment` | SCE objects, including HDF5-backed ones (`HDF5Array`) |
| `AnnDataR6` | AnnData through the `anndata` R package (reticulate) |
| `md._core.mudata.MuData`, `mudata._core.mudata.MuData` | MuData through reticulate |
| `scuba_source` | file-backed `.h5ad`/`.h5mu` opened by SCUBA |
| `default` | stops with a clear "unsupported object" message |

Pattern: the generic gets roxygen with `@rdname <generic>` and
`@keywords internal`. Each method gets `@noRd` and `@export`, so that
`devtools::document()` registers it with `S3method()` in NAMESPACE. When you
add a class, add a method to every generic that needs one, and a test with a
small fixture (see `tests/testthat/helper-unit-fixtures.R`).

### Python and Julia are optional

- **Python** (AnnData/MuData objects in memory): reticulate and anndata are
  in Suggests. Call `require_python_support()` before any Python-only path;
  it stops with an install hint when they are missing. Never call
  `library(reticulate)`.
- **Julia** (file-backed `.h5ad`/`.h5mu`): SCUBA's Julia engine reads files
  without loading them into memory. `R/load_single_cell_object.R` picks the
  engine from `options(cellDIVER.h5_engine = "auto" | "julia" |
  "reticulate")`. `SCUBA::scuba_julia_available()` reports whether Julia
  works.
- Julia tests run only with `CELLDIVER_TEST_JULIA=true`. They live in
  `tests/testthat/test-scuba-source.R`, and the non-required "Tests (Julia
  engine)" workflow runs them in CI.

### Large data

Real objects can be many GB. Fetch only the variables and cells you need
(`vars =`, `cells =`), avoid copying whole matrices, and keep expensive
fetches in a reactive expression so they run once per change rather than
once per output.
