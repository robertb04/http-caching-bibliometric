# 00_setup.R
# Purpose: initialise project paths, verify the restored renv environment,
# create output directories, and record the R session.

if (!requireNamespace("here", quietly = TRUE)) {
  stop(
    "The package 'here' is not available. Open the .Rproj file and run\n",
    "install.packages('renv')\n",
    "renv::restore()\n",
    "from the project root, then rerun this script.",
    call. = FALSE
  )
}

project_root <- here::here()
project_file <- file.path(project_root, "http-caching-bibliometric.Rproj")
if (!file.exists(project_file)) {
  stop(
    "The project root could not be confirmed. Open http-caching-bibliometric.Rproj\n",
    "in RStudio and execute the scripts from that project.",
    call. = FALSE
  )
}

assert_packages_available <- function(packages) {
  missing_packages <- packages[!vapply(
    packages,
    requireNamespace,
    quietly = TRUE,
    FUN.VALUE = logical(1)
  )]

  if (length(missing_packages) > 0L) {
    stop(
      "Required R package(s) are missing: ",
      paste(missing_packages, collapse = ", "),
      ". Restore the project environment with renv::restore(); do not install\n",
      "unlocked package versions from inside an analysis script.",
      call. = FALSE
    )
  }

  invisible(TRUE)
}

assert_packages_available(c("readr", "readxl", "dplyr", "stringr", "tibble"))

output_dirs <- c(
  file.path(project_root, "outputs", "reports"),
  file.path(project_root, "outputs", "tables"),
  file.path(project_root, "outputs", "figures"),
  file.path(project_root, "data", "processed")
)

invisible(lapply(
  output_dirs,
  dir.create,
  recursive = TRUE,
  showWarnings = FALSE
))

session_info_file <- file.path(
  project_root,
  "outputs",
  "reports",
  "session_info.txt"
)

writeLines(capture.output(sessionInfo()), session_info_file, useBytes = TRUE)

message("Project root: ", project_root)
message("Environment check passed. R session information saved to outputs/reports/session_info.txt")
