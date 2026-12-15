# 06_final_audit_export.R
# Purpose:
#   Perform a final quality-control audit of the outputs produced by scripts
#   03-05, create a machine-readable artifact manifest, and prepare a separate
#   candidate data bundle for the Quarto website.
#
# Important:
#   - This script does NOT rerun analyses 03-05.
#   - It validates their existing outputs and stops if required checks fail.
#   - It does NOT copy raw Scopus exports, the record-level 178-row corpus,
#     abstracts, references, EIDs, or title-level citation lists into site_data/.


source(here::here("scripts", "00_setup.R"))

# -----------------------------------------------------------------------------
# 1. Required packages and project paths
# -----------------------------------------------------------------------------
assert_packages_available(c("readr", "dplyr", "stringr", "tibble"))

project_root <- here::here()
out_tables <- here::here("outputs", "tables")
out_figures <- here::here("outputs", "figures")
out_reports <- here::here("outputs", "reports")
site_root <- here::here("site_data")
site_tables <- file.path(site_root, "tables")
site_figures <- file.path(site_root, "figures")

invisible(lapply(
  c(out_tables, out_figures, out_reports, site_root, site_tables, site_figures),
  dir.create,
  recursive = TRUE,
  showWarnings = FALSE
))

# -----------------------------------------------------------------------------
# 2. Define output files expected from scripts 03-05
# -----------------------------------------------------------------------------
required_files <- c(
  # Script 03: quantitative analysis
  "outputs/tables/corpus_summary.csv",
  "outputs/tables/annual_publications.csv",
  "outputs/tables/document_types.csv",
  "outputs/tables/most_relevant_authors.csv",
  "outputs/tables/most_relevant_sources.csv",
  "outputs/tables/most_global_cited_documents.csv",
  "outputs/tables/most_local_cited_documents.csv",
  "outputs/tables/reference_comparison.csv",
  "outputs/reports/03_bibliometric_analysis_report.txt",
  "outputs/reports/bibliometrix_objects.rds",

  # Script 04: keyword and conceptual analyses
  "outputs/tables/author_keyword_frequency.csv",
  "outputs/tables/author_keyword_frequency_top20.csv",
  "outputs/tables/all_keyword_frequency.csv",
  "outputs/tables/trend_topics_all_keywords.csv",
  "outputs/tables/thematic_variant_comparison.csv",
  "outputs/tables/thematic_map_parameters.csv",
  "outputs/tables/thematic_map_clusters.csv",
  "outputs/figures/thematic_map_all_keywords.png",
  "outputs/figures/thematic_evolution_period_1.png",
  "outputs/figures/thematic_evolution_period_2.png",
  "outputs/reports/04_conceptual_analysis_variants_report.txt",
  "outputs/reports/conceptual_analysis_variants_objects.rds",
  "outputs/figures/trend_topics_all_keywords.png",

  # Script 05: adapted screening flow
  "outputs/tables/prisma_flow_counts.csv",
  "outputs/tables/prisma_decision_breakdown.csv",
  "outputs/tables/prisma_flow_checks.csv",
  "outputs/figures/adapted_prisma_flow.png",
  "outputs/reports/05_prisma_flow_report.txt",

  # Environment and project reproducibility
  "outputs/reports/session_info.txt",
  "renv.lock",
  "renv/activate.R"
)

variant_ids <- c("A_n50", "B_n100", "C_n150")
variant_files <- unlist(lapply(variant_ids, function(id) {
  base <- file.path("outputs", "figures", "thematic_variants", id)
  c(
    file.path(base, "thematic_map_all_keywords.png"),
    file.path(base, "thematic_evolution_period_1.png"),
    file.path(base, "thematic_evolution_period_2.png")
  )
}), use.names = FALSE)
required_files <- c(
  required_files,
  variant_files,
  file.path("outputs", "figures", "thematic_evolution_sankey.html"),
  file.path("outputs", "figures", "thematic_variants", variant_ids,
            "thematic_evolution_sankey.html")
)

# -----------------------------------------------------------------------------
# 3. Check required artifacts before reading any of them
# -----------------------------------------------------------------------------
required_paths <- file.path(project_root, required_files)
required_exists <- file.exists(required_paths)

missing_required <- required_files[!required_exists]
if (length(missing_required) > 0L) {
  missing_text <- paste0(" - ", missing_required, collapse = "\n")
  stop(
    paste0(
      "Final audit cannot continue. The following required outputs are missing:\n",
      missing_text,
      "\nRun the corresponding scripts 03, 04, or 05 and then rerun script 06."
    ),
    call. = FALSE
  )
}

# -----------------------------------------------------------------------------
# 4. Read the tables produced by scripts 03-05
# -----------------------------------------------------------------------------
read_table <- function(relative_path) {
  readr::read_csv(
    here::here(relative_path),
    show_col_types = FALSE,
    progress = FALSE,
    name_repair = "unique"
  )
}

corpus_summary <- read_table("outputs/tables/corpus_summary.csv")
annual_publications <- read_table("outputs/tables/annual_publications.csv")
document_types <- read_table("outputs/tables/document_types.csv")
most_relevant_authors <- read_table("outputs/tables/most_relevant_authors.csv")
most_relevant_sources <- read_table("outputs/tables/most_relevant_sources.csv")
reference_comparison <- read_table("outputs/tables/reference_comparison.csv")
author_keyword_top20 <- read_table("outputs/tables/author_keyword_frequency_top20.csv")
all_keyword_frequency <- read_table("outputs/tables/all_keyword_frequency.csv")
trend_topics <- read_table("outputs/tables/trend_topics_all_keywords.csv")
variant_comparison <- read_table("outputs/tables/thematic_variant_comparison.csv")
thematic_map_parameters <- read_table("outputs/tables/thematic_map_parameters.csv")
thematic_map_clusters <- read_table("outputs/tables/thematic_map_clusters.csv")
prisma_flow_counts <- read_table("outputs/tables/prisma_flow_counts.csv")
prisma_decisions <- read_table("outputs/tables/prisma_decision_breakdown.csv")
prisma_checks <- read_table("outputs/tables/prisma_flow_checks.csv")

get_metric <- function(tbl, metric_name) {
  if (!all(c("metric", "value") %in% names(tbl))) return(NA_real_)
  idx <- match(metric_name, tbl$metric)
  if (is.na(idx)) return(NA_real_)
  suppressWarnings(as.numeric(tbl$value[[idx]]))
}

get_flow_count <- function(tbl, metric_name) {
  if (!all(c("metric", "count") %in% names(tbl))) return(NA_real_)
  idx <- match(metric_name, tbl$metric)
  if (is.na(idx)) return(NA_real_)
  suppressWarnings(as.numeric(tbl$count[[idx]]))
}

# -----------------------------------------------------------------------------
# 5. Build final validation checks
# -----------------------------------------------------------------------------
check_names <- character()
check_passed <- logical()
check_expected <- character()
check_observed <- character()

add_check <- function(name, passed, expected, observed) {
  check_names <<- c(check_names, name)
  check_passed <<- c(check_passed, isTRUE(passed))
  check_expected <<- c(check_expected, as.character(expected))
  check_observed <<- c(check_observed, as.character(observed))
}

corpus_n <- get_metric(corpus_summary, "Publications")
citation_total <- get_metric(corpus_summary, "Total Scopus citations in export")
mean_citations <- get_metric(corpus_summary, "Mean citations per publication")
median_citations <- get_metric(corpus_summary, "Median citations per publication")
h_index <- get_metric(corpus_summary, "Corpus h-index")

add_check("Corpus contains 178 publications", corpus_n == 178, 178, corpus_n)
add_check("Annual publication counts sum to 178", sum(annual_publications$Documents, na.rm = TRUE) == 178,
          178, sum(annual_publications$Documents, na.rm = TRUE))
add_check("Document type counts sum to 178", sum(document_types$Documents, na.rm = TRUE) == 178,
          178, sum(document_types$Documents, na.rm = TRUE))
add_check("Total Scopus citations equal 1670", citation_total == 1670, 1670, citation_total)
add_check("Mean citations equal 9.38", isTRUE(all.equal(mean_citations, 9.38, tolerance = 0.001)),
          9.38, mean_citations)
add_check("Median citations equal 3", median_citations == 3, 3, median_citations)
add_check("Corpus h-index equals 20", h_index == 20, 20, h_index)

reference_n <- nrow(reference_comparison)
reference_all_true <- "matches_reference" %in% names(reference_comparison) &&
  reference_n == 9L && all(reference_comparison$matches_reference %in% TRUE)
add_check("All 9 retained reference comparisons pass", reference_all_true,
          "9 of 9 TRUE", paste0(sum(reference_comparison$matches_reference %in% TRUE),
                                " of ", reference_n, " TRUE"))

add_check("Top author table is populated", nrow(most_relevant_authors) > 0L,
          "at least 1 row", nrow(most_relevant_authors))
add_check("Top source table is populated", nrow(most_relevant_sources) > 0L,
          "at least 1 row", nrow(most_relevant_sources))
add_check("Author keyword table is populated", nrow(author_keyword_top20) > 0L,
          "at least 1 row", nrow(author_keyword_top20))
add_check("All keyword frequency table is populated", nrow(all_keyword_frequency) > 0L,
          "at least 1 row", nrow(all_keyword_frequency))
add_check("Trend Topics table is populated", nrow(trend_topics) > 0L,
          "at least 1 row", nrow(trend_topics))

variant_ids_found <- if ("variant_id" %in% names(variant_comparison)) {
  sort(as.character(variant_comparison$variant_id))
} else {
  character()
}
expected_variant_ids <- sort(variant_ids)
add_check("Thematic sensitivity table contains A/B/C variants",
          identical(variant_ids_found, expected_variant_ids),
          paste(expected_variant_ids, collapse = ", "),
          paste(variant_ids_found, collapse = ", "))

variant_maps_pass <- all(variant_comparison$thematic_map_plot_saved %in% TRUE)
variant_periods_pass <- all(variant_comparison$thematic_evolution_period_maps_saved >= 2L)
add_check("All three Thematic Maps were saved", variant_maps_pass,
          "3 TRUE", sum(variant_comparison$thematic_map_plot_saved %in% TRUE))
add_check("Both evolution period maps saved for every variant", variant_periods_pass,
          "at least 2 per variant", paste(variant_comparison$thematic_evolution_period_maps_saved,
                                          collapse = ", "))

get_map_parameter <- function(parameter_name) {
  if (!all(c("parameter", "value") %in% names(thematic_map_parameters))) {
    return(NA_character_)
  }
  idx <- match(parameter_name, thematic_map_parameters$parameter)
  if (is.na(idx)) return(NA_character_)
  as.character(thematic_map_parameters$value[[idx]])
}
primary_map_expected <- c(
  field = "KW_Merged",
  n = "250",
  minfreq = "5",
  cluster = "walktrap",
  seed = "1234",
  number_of_clusters = "15",
  documents_in_corpus = "178"
)
primary_map_observed <- vapply(names(primary_map_expected), get_map_parameter, character(1))
primary_map_parameters_pass <- all(!is.na(primary_map_observed)) &&
  all(primary_map_observed == primary_map_expected)
add_check("Primary Thematic Map uses the documented parameter set",
          primary_map_parameters_pass,
          paste(names(primary_map_expected), primary_map_expected, sep = "=", collapse = "; "),
          paste(names(primary_map_observed), primary_map_observed, sep = "=", collapse = "; "))
add_check("Primary Thematic Map image exists",
          file.exists(here::here("outputs", "figures", "thematic_map_all_keywords.png")),
          TRUE, file.exists(here::here("outputs", "figures", "thematic_map_all_keywords.png")))
add_check("Primary Thematic Map cluster table is populated",
          nrow(thematic_map_clusters) > 0L &&
            all(c("groups", "name", "n", "centrality", "density", "freq") %in% names(thematic_map_clusters)),
          "non-empty table with groups/name/n/centrality/density/freq",
          paste0(nrow(thematic_map_clusters), " rows; columns: ",
                 paste(names(thematic_map_clusters), collapse = ", ")))
primary_evolution_paths <- file.path(
  out_figures,
  c("thematic_evolution_period_1.png", "thematic_evolution_period_2.png")
)
primary_evolution_exists <- file.exists(primary_evolution_paths)
add_check("Both primary Thematic Evolution period maps exist",
          all(primary_evolution_exists),
          "2 files", sum(primary_evolution_exists))

get_prisma <- function(metric_name) get_flow_count(prisma_flow_counts, metric_name)
prisma_expected <- c(
  "Q1 query-result records" = 334,
  "Q2 query-result records" = 85,
  "Total raw query-result appearances" = 419,
  "Overlapping EIDs between Q1 and Q2" = 7,
  "Distinct EIDs across both queries" = 412,
  "Screening audit decision rows" = 191,
  "Distinct EIDs represented in screening audit" = 187,
  "Distinct query EIDs not represented in screening audit" = 225,
  "Rows marked DUPLICATE in audit" = 6,
  "Unique works with a screening outcome" = 185,
  "Retained exploratory corpus (CORE + RELATED)" = 178
)
prisma_observed <- vapply(names(prisma_expected), get_prisma, numeric(1))
prisma_counts_pass <- all(!is.na(prisma_observed)) && all(prisma_observed == prisma_expected)
add_check("PRISMA flow counts match validated references", prisma_counts_pass,
          paste(names(prisma_expected), prisma_expected, sep = "=", collapse = "; "),
          paste(names(prisma_observed), prisma_observed, sep = "=", collapse = "; "))

prisma_decisions_sum <- sum(prisma_decisions$Rows, na.rm = TRUE)
add_check("Screening decision rows sum to 191", prisma_decisions_sum == 191,
          191, prisma_decisions_sum)
prisma_checks_pass <- "passed" %in% names(prisma_checks) &&
  nrow(prisma_checks) > 0L && all(prisma_checks$passed %in% TRUE)
add_check("All screening flow checks pass", prisma_checks_pass,
          "all TRUE", paste0(sum(prisma_checks$passed %in% TRUE),
                             " of ", nrow(prisma_checks), " TRUE"))

validation_checks <- tibble::tibble(
  check = check_names,
  passed = check_passed,
  expected = check_expected,
  observed = check_observed
)
readr::write_csv(validation_checks,
                 file.path(out_tables, "final_validation_checks.csv"))

failed_checks <- validation_checks |> dplyr::filter(!passed)
if (nrow(failed_checks) > 0L) {
  failed_text <- paste0(
    failed_checks$check, " (expected: ", failed_checks$expected,
    "; observed: ", failed_checks$observed, ")",
    collapse = "\n - "
  )
  stop(
    paste0("Final validation failed:\n - ", failed_text,
           "\nReview outputs/tables/final_validation_checks.csv."),
    call. = FALSE
  )
}

# -----------------------------------------------------------------------------
# 6. Prepare candidate public website data (aggregate outputs only)
# -----------------------------------------------------------------------------

for (generated_dir in c(site_tables, site_figures)) {
  if (dir.exists(generated_dir)) {
    old_files <- list.files(generated_dir, full.names = TRUE, all.files = TRUE,
                            no.. = TRUE)
    if (length(old_files) > 0L) {
      unlink(old_files, recursive = TRUE, force = TRUE)
    }
  }
}


site_table_sources <- c(
  "corpus_summary.csv",
  "annual_publications.csv",
  "document_types.csv",
  "most_relevant_authors.csv",
  "most_relevant_sources.csv",
  "author_keyword_frequency_top20.csv",
  "trend_topics_all_keywords.csv",
  "thematic_map_parameters.csv",
  "prisma_flow_counts.csv",
  "prisma_decision_breakdown.csv",
  "reference_comparison.csv"
)

copy_checked <- function(source_relative, destination) {
  source_path <- here::here(source_relative)
  if (!file.exists(source_path)) {
    stop("Cannot copy missing site asset: ", source_relative, call. = FALSE)
  }
  dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
  copied <- file.copy(source_path, destination, overwrite = TRUE)
  if (!isTRUE(copied)) {
    stop("Failed to copy site asset: ", source_relative, call. = FALSE)
  }
  invisible(destination)
}

for (filename in site_table_sources) {
  copy_checked(
    file.path("outputs", "tables", filename),
    file.path(site_tables, filename)
  )
}


all_keyword_top30 <- all_keyword_frequency |> dplyr::slice_head(n = 30)
readr::write_csv(all_keyword_top30,
                 file.path(site_tables, "all_keyword_frequency_top30.csv"))


cluster_columns <- c("groups", "name", "n", "centrality", "density", "freq")
if (!all(cluster_columns %in% names(thematic_map_clusters))) {
  stop("Unexpected thematic_map_clusters structure; cannot prepare site summary.",
       call. = FALSE)
}
thematic_cluster_summary <- thematic_map_clusters |>
  dplyr::transmute(
    Cluster = as.integer(groups),
    Representative_theme = as.character(name),
    Terms_in_cluster = as.integer(n),
    Centrality = as.numeric(centrality),
    Density = as.numeric(density),
    Aggregate_keyword_frequency = as.numeric(freq)
  ) |>
  dplyr::arrange(Cluster)
readr::write_csv(
  thematic_cluster_summary,
  file.path(site_tables, "thematic_cluster_summary.csv"),
  na = ""
)

# Copy core, non-record-level images used to explain the search and results.
site_figure_sources <- c(
  "outputs/figures/thematic_map_all_keywords.png",
  "outputs/figures/trend_topics_all_keywords.png",
  "outputs/figures/adapted_prisma_flow.png",
  "outputs/figures/thematic_evolution_period_1.png",
  "outputs/figures/thematic_evolution_period_2.png"
)
for (source_relative in site_figure_sources) {
  copy_checked(
    source_relative,
    file.path(site_figures, basename(source_relative))
  )
}

# The primary Sankey is embedded directly in Results.qmd through an iframe.

main_sankey_relative <- file.path("outputs", "figures", "thematic_evolution_sankey.html")
copy_checked(main_sankey_relative,
             file.path(site_figures, "thematic_evolution_sankey.html"))



release_note <- c(
  "WEBSITE DATA",
  "",
  "This folder contains the summary tables and figures used by the Quarto website. It is generated by scripts/06_final_audit_export.R from the analysis outputs.",
  "The original Scopus exports, screening workbook, and full record-level corpus are kept in the local project and are not copied here.",
  "",
  "The study retains 178 records (14 CORE and 164 RELATED). The screening workbook has no individual decision for 225 distinct EIDs from the combined searches, so these records are not counted as excluded.",
  "",
  "The university's Scopus access terms apply to material derived from the database. Check those terms before sharing the website or repository publicly.",
  "",
  "The website includes the main 250-term Walktrap Thematic Map, the two Thematic Evolution period maps, the interactive Sankey diagram, and a summary of the 15 thematic clusters.",
  "The additional 50-, 100-, and 150-term sensitivity results remain in outputs/ and are not shown on the website."
)
writeLines(release_note, file.path(site_root, "README-data-release.txt"), useBytes = TRUE)

# -----------------------------------------------------------------------------
# 7. Build manifests with file sizes and MD5 checksums
# -----------------------------------------------------------------------------
manifest_files <- unique(required_files)
manifest_paths <- file.path(project_root, manifest_files)
manifest_exists <- file.exists(manifest_paths)
manifest_info <- file.info(manifest_paths)
manifest_md5 <- rep(NA_character_, length(manifest_paths))
if (any(manifest_exists)) {
  manifest_md5[manifest_exists] <- unname(tools::md5sum(manifest_paths[manifest_exists]))
}

artifact_manifest <- tibble::tibble(
  path = manifest_files,
  required = rep(TRUE, length(manifest_files)),
  exists = manifest_exists,
  size_bytes = ifelse(manifest_exists, manifest_info$size, NA_real_),
  modified = ifelse(manifest_exists,
                    format(manifest_info$mtime, "%Y-%m-%d %H:%M:%S"),
                    NA_character_),
  md5 = manifest_md5
)
readr::write_csv(artifact_manifest,
                 file.path(out_tables, "final_artifact_manifest.csv"))

site_files <- list.files(site_root, recursive = TRUE, full.names = TRUE)
site_files <- site_files[file.info(site_files)$isdir %in% FALSE]
# A manifest must not hash its own previous version. Exclude it to avoid a
# self-referential checksum that becomes stale as soon as the file is rewritten.
site_files <- site_files[basename(site_files) != "site_data_manifest.csv"]
site_relative <- substring(site_files, nchar(site_root) + 2L)
site_info <- file.info(site_files)
site_md5 <- if (length(site_files) > 0L) unname(tools::md5sum(site_files)) else character()
site_manifest <- tibble::tibble(
  path = site_relative,
  size_bytes = as.numeric(site_info$size),
  md5 = site_md5
)
readr::write_csv(site_manifest, file.path(site_root, "site_data_manifest.csv"))

# -----------------------------------------------------------------------------
# 8. Write the final audit report
# -----------------------------------------------------------------------------
all_checks_n <- nrow(validation_checks)
report_lines <- c(
  "FINAL REPRODUCIBILITY AUDIT",
  paste0("Generated: ", Sys.time()),
  paste0("R version: ", getRversion()),
  paste0("Bibliometrix version: ", if (requireNamespace("bibliometrix", quietly = TRUE)) {
    as.character(utils::packageVersion("bibliometrix"))
  } else {
    "not available in this session"
  }),
  "",
  "VALIDATION SUMMARY",
  paste0("Checks passed: ", sum(validation_checks$passed), "/", all_checks_n),
  paste0("Required artifacts present: ", sum(required_exists), "/", length(required_exists)),
  paste0("Reference comparisons passed: ", sum(reference_comparison$matches_reference %in% TRUE),
         "/", nrow(reference_comparison)),
  "",
  "CORE DATA CHECKS",
  paste0("Corpus records: ", corpus_n),
  paste0("Total Scopus citations in export: ", citation_total),
  paste0("Mean citations per publication: ", mean_citations),
  paste0("Median citations per publication: ", median_citations),
  paste0("Corpus h-index: ", h_index),
  paste0("Annual publication count sum: ", sum(annual_publications$Documents, na.rm = TRUE)),
  paste0("Document type count sum: ", sum(document_types$Documents, na.rm = TRUE)),
  "",
  "SCREENING FLOW",
  paste0("Combined query EIDs: ", get_prisma("Distinct EIDs across both queries")),
  paste0("EIDs without an individual audit decision: ",
         get_prisma("Distinct query EIDs not represented in screening audit")),
  paste0("Unique works with screening outcomes: ",
         get_prisma("Unique works with a screening outcome")),
  paste0("Retained exploratory corpus: ",
         get_prisma("Retained exploratory corpus (CORE + RELATED)")),
  "",
  "CONCEPTUAL ANALYSIS VARIANTS",
  "Primary Thematic Map: KW_Merged, n = 250, minfreq = 5, Walktrap clustering, seed = 1234, one displayed label per cluster.",
  paste0("Primary Thematic Map clusters: ", get_map_parameter("number_of_clusters")),
  "Supplementary Thematic Map and Thematic Evolution sensitivity configurations were regenerated: A_n50, B_n100, C_n150.",
  "The n parameter controls the number of terms considered, not the number of clusters.",
  "Only the primary 250-term Walktrap configuration is displayed on the public-facing Results page; supplementary variants remain in local outputs for reproducibility.",
  "",
  "PUBLIC WEBSITE BUNDLE",
  paste0("Aggregate tables copied: ", length(site_table_sources) + 2L),
  "Record-level citation lists and the full Scopus corpus were not copied to site_data/.",
  "Check the applicable Scopus/institutional licence before making the site public.",
  "",
  "OUTPUTS",
  "- outputs/tables/final_validation_checks.csv",
  "- outputs/tables/final_artifact_manifest.csv",
  "- site_data/ (aggregate Quarto candidate bundle)",
  "- site_data/site_data_manifest.csv",
  "",
  "RESULT",
  "All required final checks passed. The aggregate bundle is prepared for Quarto rendering; public release remains subject to data-licence review."
)

writeLines(
  report_lines,
  file.path(out_reports, "06_final_audit_report.txt"),
  useBytes = TRUE
)

message("Final reproducibility audit completed.")
message("Validation checks: ", sum(validation_checks$passed), "/", all_checks_n, " passed.")
message("Required artifacts: ", sum(required_exists), "/", length(required_exists), " present.")
message("Reference comparisons: ", sum(reference_comparison$matches_reference %in% TRUE),
        "/", nrow(reference_comparison), " passed.")
message("Aggregate Quarto data prepared under site_data/.")
message("Report: outputs/reports/06_final_audit_report.txt")
message("Manifest: outputs/tables/final_artifact_manifest.csv")

if (sum(validation_checks$passed) == all_checks_n) {
  message("FINAL AUDIT: PASS")
}
