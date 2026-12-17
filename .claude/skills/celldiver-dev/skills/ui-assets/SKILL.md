---
name: ui-assets
description: How cellDIVER's CSS and JavaScript are organised, loaded and commented, plus a WCAG contrast checker that understands the app's CSS colour variables. Use when adding or changing files in inst/css or inst/js, styling an element, choosing text or background colours, or connecting JavaScript to Shiny inputs.
paths:
  - inst/css/**
  - inst/js/**
---

# CSS and JavaScript

## Overview

Styles live in `inst/css/` and scripts in `inst/js/`. Both apps include every
top-level file automatically, so a new file needs no registration, but files
in subfolders are not picked up. Colours come from CSS custom properties in
`inst/css/css_variables.css`. The rules are in
`.github/copilot-instructions.md`, section 2.5.

## When to Use

- Adding, renaming or changing a `.css` or `.js` file.
- Styling an element or adding a class.
- Choosing a text colour for a background, or checking contrast.
- Sending values between JavaScript and Shiny.

## Core Concepts

### How files are loaded

| App | CSS | JavaScript |
| --- | --- | --- |
| `run_cellDIVER()` (R/run_cellDIVER.R, around the "Load CSS files" comment) | every top-level `inst/css/*.css` | every top-level `inst/js/*.js` |
| `run_config()` (R/run_config_app.R, same comment) | every top-level `inst/css/*.css` | the same, minus `button_wizzard.js`, plus `inst/js/applet_js/applet_navbar_wizzard.js` |

- Files are read with `system.file()`. Under `devtools::load_all()` that
  maps to `inst/`, so changes show up on the next app start. An installed
  copy (browser tests, `library(cellDIVER)`) needs a reinstall.
- A file that only one app should load goes in a subfolder and is added to
  that app's loader explicitly, as `applet_js/` is.
- Every top-level file loads in both apps, so scope new selectors to the
  page or module they style.

### Styling

- Look for an existing class first (`buttons.css`, `general_formatting.css`,
  `filter_menus.css`, and so on) and extend it before adding a new one.
- Use the colour variables instead of literal hex values:
  `color: var(--dark-blue);`. Add a variable to `css_variables.css` for a
  new colour that more than one rule uses.
- Comment every new class: what element it styles and why (for example,
  "`.noUi-origin` is the container that holds the slider handle"). Explain
  any non-obvious choice, such as an `!important` or a magic number.

### Contrast (WCAG)

Check text colours with the script in this skill. It reads
`css_variables.css`, so variables work as arguments:

```bash
# Ratio and pass/fail for text on a background (exit 1 below 4.5:1)
Rscript "${CLAUDE_SKILL_DIR}/scripts/contrast_ratio.R" white --mid-blue
# Better of black or white text for a background
Rscript "${CLAUDE_SKILL_DIR}/scripts/contrast_ratio.R" --mid-blue
```

Normal text needs 4.5:1 and large text (18pt, or 14pt bold) needs 3:1. When
neither black nor white passes, say so instead of picking one silently.

### JavaScript

- JSDoc comment on every function: what it does, `@param`, `@returns`.
- Prefer `shinyjs` from R for showing, hiding, enabling and toggling classes
  (`shinyjs::showElement()`, `shinyjs::addClass()`); the codebase uses it
  widely.
- To send a value to the server, use
  `Shiny.setInputValue(id, value, {priority: "event"})`. Some files use
  `Shiny.onInputChange`, the older name for the same call.
- IDs inside modules are namespaced (`<module id>-<id>`). Pass the full ID
  from R (`ns("id")`) rather than hard-coding it in JavaScript.
