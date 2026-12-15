# 04_conceptual_analysis.R
# Purpose:
#   Reproduce keyword-frequency, Trend Topics, Thematic Map, and Thematic
#   Evolution analyses for the retained 178-record Scopus corpus.

source(here::here("scripts", "00_setup.R"))

# -----------------------------------------------------------------------------
# 1. Packages and input object
# -----------------------------------------------------------------------------
assert_packages_available(c(
  "bibliometrix", "dplyr", "tidyr", "stringr", "tibble", "readr",
  "ggplot2", "htmlwidgets"
))

rds_file <- here::here("outputs", "reports", "bibliometrix_objects.rds")
if (!file.exists(rds_file)) {
  stop(
    "Required RDS object is missing. Run scripts/03_bibliometric_analysis.R first.",
    call. = FALSE
  )
}

saved_objects <- readRDS(rds_file)
if (is.null(saved_objects$bibliometrix_data)) {
  stop("bibliometrix_objects.rds does not contain bibliometrix_data.",
       call. = FALSE)
}

M <- saved_objects$bibliometrix_data
required_fields <- c("UT", "PY", "DE", "ID")
missing_fields <- setdiff(required_fields, names(M))
if (length(missing_fields) > 0L) {
  stop("Bibliometrix data is missing field(s): ",
       paste(missing_fields, collapse = ", "), call. = FALSE)
}

if (nrow(M) != 178L) {
  stop("Expected 178 retained records, but found ", nrow(M), ".",
       call. = FALSE)
}

if (!"KW_Merged" %in% names(M) || all(is.na(M$KW_Merged))) {
  M <- bibliometrix::mergeKeywords(M, force = TRUE)
}
if (!"KW_Merged" %in% names(M) || all(is.na(M$KW_Merged))) {
  stop("Could not construct KW_Merged (All Keywords).", call. = FALSE)
}

# -----------------------------------------------------------------------------
# 2. Output directories and helper functions
# -----------------------------------------------------------------------------
out_tables <- here::here("outputs", "tables")
out_figures <- here::here("outputs", "figures")
out_reports <- here::here("outputs", "reports")
variant_figures_root <- file.path(out_figures, "thematic_variants")
variant_tables_root <- file.path(out_tables, "thematic_variants")

invisible(lapply(
  c(out_tables, out_figures, out_reports,
    variant_figures_root, variant_tables_root),
  dir.create,
  recursive = TRUE,
  showWarnings = FALSE
))

save_ggplot <- function(plot_object, path, width = 12, height = 9) {
  if (is.null(plot_object) || !inherits(plot_object, "ggplot")) {
    return(FALSE)
  }
  ggplot2::ggsave(
    filename = path,
    plot = plot_object,
    width = width,
    height = height,
    units = "in",
    dpi = 320,
    bg = "white"
  )
  file.exists(path) && file.info(path)$size > 0
}

write_plain_table <- function(x, path, required = FALSE) {
  if (is.null(x)) {
    if (required) stop("Required table is NULL: ", path, call. = FALSE)
    return(FALSE)
  }
  x <- as.data.frame(x, stringsAsFactors = FALSE)
  keep <- !vapply(x, is.list, logical(1))
  x <- x[, keep, drop = FALSE]
  if (nrow(x) == 0L || ncol(x) == 0L) {
    if (required) stop("Required table is empty: ", path, call. = FALSE)
    return(FALSE)
  }
  readr::write_csv(x, path, na = "")
  file.exists(path) && file.info(path)$size > 0
}

split_keyword_field <- function(x, document_ids) {
  tibble::tibble(
    document_id = as.character(document_ids),
    raw_terms = as.character(x)
  ) |>
    dplyr::mutate(
      raw_terms = dplyr::if_else(is.na(raw_terms), "", raw_terms),
      term = stringr::str_split(raw_terms, ";")
    ) |>
    tidyr::unnest(term) |>
    dplyr::mutate(term = stringr::str_squish(term)) |>
    dplyr::filter(
      !is.na(term), nzchar(term),
      stringr::str_to_upper(term) != "NA"
    ) |>
    dplyr::distinct(document_id, term)
}

# -----------------------------------------------------------------------------
# 3. Keyword-frequency tables
# -----------------------------------------------------------------------------
author_kw_long <- split_keyword_field(M$DE, M$UT)
all_kw_long <- split_keyword_field(M$KW_Merged, M$UT)

author_keyword_frequency <- author_kw_long |>
  dplyr::count(Keyword = term, name = "Documents") |>
  dplyr::arrange(dplyr::desc(Documents), Keyword)

author_keyword_top20 <- author_keyword_frequency |>
  dplyr::slice_head(n = 20L)

all_keyword_frequency <- all_kw_long |>
  dplyr::count(Keyword = term, name = "Documents") |>
  dplyr::arrange(dplyr::desc(Documents), Keyword)

write_plain_table(author_keyword_frequency,
                  file.path(out_tables, "author_keyword_frequency.csv"), TRUE)
write_plain_table(author_keyword_top20,
                  file.path(out_tables, "author_keyword_frequency_top20.csv"), TRUE)
write_plain_table(all_keyword_frequency,
                  file.path(out_tables, "all_keyword_frequency.csv"), TRUE)

# -----------------------------------------------------------------------------
# 4. Trend Topics (settings retained from the earlier Biblioshiny analysis)
# -----------------------------------------------------------------------------
message("Running Trend Topics...")
trend_result <- bibliometrix::fieldByYear(
  M,
  field = "KW_Merged",
  timespan = c(2015, 2024),
  min.freq = 2,
  n.items = 3,
  graph = TRUE
)

if (is.null(trend_result$df_graph) || is.null(trend_result$graph)) {
  stop("Trend Topics did not return both a data table and a plot.",
       call. = FALSE)
}

write_plain_table(
  trend_result$df_graph,
  file.path(out_tables, "trend_topics_all_keywords.csv"),
  required = TRUE
)
if (!save_ggplot(
  trend_result$graph,
  file.path(out_figures, "trend_topics_all_keywords.png"),
  width = 12,
  height = 8
)) {
  stop("Could not save Trend Topics plot.", call. = FALSE)
}

# -----------------------------------------------------------------------------
# 5. Main Thematic Map: many clusters, one representative label per cluster
# -----------------------------------------------------------------------------
MAIN_MAP <- list(
  field = "KW_Merged",
  n = 250L,
  minfreq = 5L,
  ngrams = 1L,
  stemming = FALSE,
  size = 0.5,
  n.labels = 1L,
  community.repulsion = 0.5,
  repel = TRUE,
  remove.terms = NULL,
  synonyms = NULL,
  cluster = "walktrap",
  subgraphs = FALSE,
  alpha = 0.5,
  seed = 1234L
)

message("Running main Thematic Map: 250 terms, Walktrap, one label per cluster...")
main_map_result <- do.call(
  bibliometrix::thematicMap,
  c(list(M = M), MAIN_MAP)
)

if (is.null(main_map_result$map) || is.null(main_map_result$words) ||
    is.null(main_map_result$clusters)) {
  stop("The main Thematic Map did not return the expected plot and cluster data.",
       call. = FALSE)
}

main_map_png <- file.path(out_figures, "thematic_map_all_keywords.png")
if (!save_ggplot(main_map_result$map, main_map_png,
                 width = 14, height = 10)) {
  stop("Could not save the main Thematic Map PNG.", call. = FALSE)
}


main_cluster_terms <- as.data.frame(main_map_result$words,
                                    stringsAsFactors = FALSE)
if (!all(c("Cluster", "Cluster_Label", "Words") %in% names(main_cluster_terms))) {
  stop("Unexpected structure in thematicMap()$words. Inspect the returned object.",
       call. = FALSE)
}

if (all(c("Cluster", "Occurrences") %in% names(main_cluster_terms))) {
  main_cluster_terms <- main_cluster_terms |>
    dplyr::arrange(Cluster, dplyr::desc(Occurrences), Words)
}

write_plain_table(
  main_cluster_terms,
  file.path(out_tables, "thematic_map_cluster_terms.csv"),
  required = TRUE
)

main_cluster_summary <- as.data.frame(main_map_result$clusters,
                                       stringsAsFactors = FALSE)
write_plain_table(
  main_cluster_summary,
  file.path(out_tables, "thematic_map_clusters.csv"),
  required = TRUE
)

cluster_count <- if (!is.null(main_map_result$nclust)) {
  as.integer(main_map_result$nclust)
} else {
  nrow(main_cluster_summary)
}

map_parameters <- tibble::tibble(
  parameter = names(MAIN_MAP),
  value = vapply(MAIN_MAP, function(x) {
    if (is.null(x)) return("NULL")
    paste(as.character(x), collapse = ";")
  }, character(1))
) |>
  dplyr::bind_rows(
    tibble::tibble(parameter = "number_of_clusters", value = as.character(cluster_count)),
    tibble::tibble(parameter = "documents_in_corpus", value = as.character(nrow(M))),
    tibble::tibble(parameter = "minimum_absolute_term_frequency",
                   value = as.character(max(2L, floor(MAIN_MAP$minfreq * nrow(M) / 1000))))
  )

write_plain_table(
  map_parameters,
  file.path(out_tables, "thematic_map_parameters.csv"),
  required = TRUE
)
saveRDS(
  main_map_result,
  file.path(out_reports, "thematic_map_all_keywords_result.rds")
)

# -----------------------------------------------------------------------------
# 6. Thematic Evolution (two periods: 2015-2018 and 2019-2024)
# -----------------------------------------------------------------------------

EVOLUTION_SETTINGS <- list(
  field = "KW_Merged",
  years = 2018L,
  n = 150L,
  minFreq = 2L,
  stemming = FALSE,
  size = 0.5,
  n.labels = 1L,
  repel = TRUE,
  cluster = "louvain",
  seed = 1234L
)

message("Running Thematic Evolution for 2015-2018 and 2019-2024...")
evolution_result <- do.call(
  bibliometrix::thematicEvolution,
  c(list(M = M), EVOLUTION_SETTINGS)
)

if (is.null(evolution_result$TM) || length(evolution_result$TM) < 2L) {
  stop("Thematic Evolution did not return two period maps.", call. = FALSE)
}

period_map_files <- c(
  file.path(out_figures, "thematic_evolution_period_1.png"),
  file.path(out_figures, "thematic_evolution_period_2.png")
)
period_maps_saved <- 0L
for (i in seq_len(min(2L, length(evolution_result$TM)))) {
  period_map <- evolution_result$TM[[i]]$map
  if (save_ggplot(period_map, period_map_files[[i]],
                  width = 12, height = 9)) {
    period_maps_saved <- period_maps_saved + 1L
  }
}
if (period_maps_saved != 2L) {
  stop("Could not save both Thematic Evolution period maps.", call. = FALSE)
}

write_plain_table(
  evolution_result$Nodes,
  file.path(out_tables, "thematic_evolution_nodes.csv"),
  required = TRUE
)
write_plain_table(
  evolution_result$Edges,
  file.path(out_tables, "thematic_evolution_edges.csv"),
  required = TRUE
)
write_plain_table(
  evolution_result$Data,
  file.path(out_tables, "thematic_evolution_data.csv"),
  required = TRUE
)

evolution_sankey <- bibliometrix::plotThematicEvolution(
  evolution_result$Nodes,
  evolution_result$Edges
)
sankey_saved <- FALSE
if (!is.null(evolution_sankey) && inherits(evolution_sankey, "htmlwidget")) {
  htmlwidgets::saveWidget(
    evolution_sankey,
    file.path(out_figures, "thematic_evolution_sankey.html"),
    selfcontained = TRUE
  )
  sankey_saved <- file.exists(file.path(out_figures, "thematic_evolution_sankey.html"))
}

saveRDS(
  evolution_result,
  file.path(out_reports, "thematic_evolution_result.rds")
)

# -----------------------------------------------------------------------------
# 7. Regenerate A/B/C sensitivity outputs required by Script 06
# -----------------------------------------------------------------------------

variants <- tibble::tribble(
  ~variant_id, ~n_terms,
  "A_n50", 50L,
  "B_n100", 100L,
  "C_n150", 150L
)

variant_rows <- vector("list", nrow(variants))
variant_objects <- list()

for (i in seq_len(nrow(variants))) {
  variant_id <- variants$variant_id[[i]]
  n_terms <- variants$n_terms[[i]]
  message("Regenerating supplementary sensitivity variant ", variant_id, "...")

  variant_fig_dir <- file.path(variant_figures_root, variant_id)
  variant_tab_dir <- file.path(variant_tables_root, variant_id)
  dir.create(variant_fig_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(variant_tab_dir, recursive = TRUE, showWarnings = FALSE)

  # Sensitivity Thematic Map: vary n, retain the earlier Louvain baseline.
  variant_map_result <- bibliometrix::thematicMap(
    M,
    field = "KW_Merged",
    n = n_terms,
    minfreq = 5,
    ngrams = 1,
    stemming = FALSE,
    size = 0.5,
    n.labels = 1,
    community.repulsion = 0.5,
    repel = TRUE,
    remove.terms = NULL,
    synonyms = NULL,
    cluster = "louvain",
    subgraphs = FALSE,
    alpha = 0.5,
    seed = 1234
  )

  variant_map_saved <- save_ggplot(
    variant_map_result$map,
    file.path(variant_fig_dir, "thematic_map_all_keywords.png"),
    width = 11,
    height = 8
  )
  if (!variant_map_saved) {
    stop("Could not save Thematic Map for ", variant_id, call. = FALSE)
  }

  write_plain_table(
    variant_map_result$words,
    file.path(variant_tab_dir, "thematic_map_terms.csv"),
    required = TRUE
  )

  # Sensitivity Thematic Evolution: keep same period split and vary n.
  variant_evolution_result <- bibliometrix::thematicEvolution(
    M,
    field = "KW_Merged",
    years = 2018,
    n = n_terms,
    minFreq = 2,
    stemming = FALSE,
    size = 0.5,
    n.labels = 1,
    repel = TRUE,
    cluster = "louvain",
    seed = 1234
  )

  saved_periods <- 0L
  if (!is.null(variant_evolution_result$TM)) {
    for (j in seq_len(min(2L, length(variant_evolution_result$TM)))) {
      p <- variant_evolution_result$TM[[j]]$map
      p_file <- file.path(
        variant_fig_dir,
        sprintf("thematic_evolution_period_%d.png", j)
      )
      if (save_ggplot(p, p_file, width = 11, height = 8)) {
        saved_periods <- saved_periods + 1L
      }
    }
  }
  if (saved_periods < 2L) {
    stop("Could not save both evolution period maps for ", variant_id,
         call. = FALSE)
  }

  variant_sankey_saved <- FALSE
  variant_sankey <- bibliometrix::plotThematicEvolution(
    variant_evolution_result$Nodes,
    variant_evolution_result$Edges
  )
  if (!is.null(variant_sankey) && inherits(variant_sankey, "htmlwidget")) {
    sankey_path <- file.path(variant_fig_dir, "thematic_evolution_sankey.html")
    htmlwidgets::saveWidget(variant_sankey, sankey_path, selfcontained = TRUE)
    variant_sankey_saved <- file.exists(sankey_path)
  }

  write_plain_table(
    variant_evolution_result$Nodes,
    file.path(variant_tab_dir, "thematic_evolution_nodes.csv"), TRUE
  )
  write_plain_table(
    variant_evolution_result$Edges,
    file.path(variant_tab_dir, "thematic_evolution_edges.csv"), TRUE
  )
  write_plain_table(
    variant_evolution_result$Data,
    file.path(variant_tab_dir, "thematic_evolution_data.csv"), TRUE
  )

  variant_rows[[i]] <- tibble::tibble(
    variant_id = variant_id,
    n_terms = n_terms,
    map_minfreq = 5L,
    map_n_labels = 1L,
    thematic_map_plot_saved = variant_map_saved,
    thematic_map_data_rows = nrow(as.data.frame(variant_map_result$words)),
    thematic_map_table_saved = file.exists(
      file.path(variant_tab_dir, "thematic_map_terms.csv")
    ),
    evolution_minFreq = 2L,
    evolution_n_labels = 1L,
    thematic_evolution_sankey_saved = variant_sankey_saved,
    thematic_evolution_period_maps_saved = saved_periods,
    evolution_nodes_saved = file.exists(
      file.path(variant_tab_dir, "thematic_evolution_nodes.csv")
    ),
    evolution_edges_saved = file.exists(
      file.path(variant_tab_dir, "thematic_evolution_edges.csv")
    ),
    evolution_data_saved = file.exists(
      file.path(variant_tab_dir, "thematic_evolution_data.csv")
    )
  )

  variant_objects[[variant_id]] <- list(
    parameters = list(
      n = n_terms,
      field = "KW_Merged",
      minfreq = 5L,
      n.labels = 1L,
      map_cluster = "louvain",
      evolution_minFreq = 2L,
      evolution_cluster = "louvain",
      years = 2018L,
      stemming = FALSE,
      seed = 1234L
    ),
    thematic_map = variant_map_result,
    thematic_evolution = variant_evolution_result
  )
}

variant_comparison <- dplyr::bind_rows(variant_rows)
write_plain_table(
  variant_comparison,
  file.path(out_tables, "thematic_variant_comparison.csv"),
  required = TRUE
)



saveRDS(
  list(
    bibliometrix_version = as.character(utils::packageVersion("bibliometrix")),
    records = nrow(M),
    main_thematic_map = main_map_result,
    main_thematic_map_parameters = MAIN_MAP,
    thematic_evolution = evolution_result,
    sensitivity_variants = variant_objects,
    comparison = variant_comparison,
    trend_topics = trend_result,
    author_keyword_frequency = author_keyword_frequency,
    all_keyword_frequency = all_keyword_frequency
  ),
  file.path(out_reports, "conceptual_analysis_variants_objects.rds")
)

# -----------------------------------------------------------------------------
# 8. Reports
# -----------------------------------------------------------------------------
main_report_lines <- c(
  "CONCEPTUAL ANALYSIS REPORT",
  paste0("Generated: ", Sys.time()),
  paste0("R version: ", getRversion()),
  paste0("Bibliometrix version: ", as.character(utils::packageVersion("bibliometrix"))),
  paste0("Documents analysed: ", nrow(M)),
  "",
  "KEYWORD FREQUENCIES",
  paste0("Distinct Author Keywords: ", nrow(author_keyword_frequency)),
  paste0("Distinct All Keywords: ", nrow(all_keyword_frequency)),
  "",
  "TREND TOPICS",
  "Field: KW_Merged (All Keywords)",
  "Timespan: 2015-2024; minimum frequency: 2; terms per year: 3",
  "",
  "MAIN THEMATIC MAP",
  paste0("Field: ", MAIN_MAP$field),
  paste0("Terms considered: ", MAIN_MAP$n),
  paste0("Minimum frequency per 1,000 documents: ", MAIN_MAP$minfreq),
  paste0("Absolute minimum term frequency for this corpus: ",
         max(2L, floor(MAIN_MAP$minfreq * nrow(M) / 1000))),
  paste0("Clustering algorithm: ", MAIN_MAP$cluster),
  paste0("Labels per cluster: ", MAIN_MAP$n.labels),
  paste0("Clusters produced: ", cluster_count),
  "The map uses one representative label per cluster to keep the figure readable. The cluster count is produced by the co-occurrence network and clustering algorithm; it is not forced by the script.",
  "",
  "THEMATIC EVOLUTION",
  "Field: KW_Merged (All Keywords)",
  "Periods: 2015-2018 and 2019-2024 (cut point 2018)",
  "Terms considered: 150; minimum frequency: 2; clustering: louvain; labels per cluster: 1",
  "",
  "THESAURUS",
  "No custom thesaurus, synonym replacement, or stemming was applied. Original Scopus keyword wording was retained."
)
writeLines(
  main_report_lines,
  file.path(out_reports, "04_conceptual_analysis_report.txt"),
  useBytes = TRUE
)

variant_report_lines <- c(
  "CONCEPTUAL ANALYSIS - SENSITIVITY OUTPUTS",
  paste0("Generated: ", Sys.time()),
  paste0("Bibliometrix version: ", as.character(utils::packageVersion("bibliometrix"))),
  "",
  "The primary Thematic Map is outputs/figures/thematic_map_all_keywords.png.",
  "Primary map parameters: All Keywords (KW_Merged), n=250, minfreq=5 per 1,000 documents, Walktrap, n.labels=1, size=0.5, community.repulsion=0.5, alpha=0.5, seed=1234.",
  paste0("Primary map cluster count in this run: ", cluster_count),
  "",
  "Supplementary A/B/C sensitivity maps and Thematic Evolution period maps are retained for reproducibility and compatibility with Script 06.",
  "A_n50, B_n100, and C_n150 vary the number of terms while keeping the earlier Louvain-based configuration fixed.",
  "They are not the selected primary Thematic Map.",
  "",
  "The n parameter controls the number of terms considered; it does not specify the number of bubbles.",
  "The n.labels parameter controls the number of text labels per cluster. The primary map uses one representative label per cluster.",
  "minfreq is expressed per 1,000 documents; Bibliometrix enforces a minimum of two term occurrences.",
  "No custom thesaurus, synonym replacement, or stemming was applied."
)
writeLines(
  variant_report_lines,
  file.path(out_reports, "04_conceptual_analysis_variants_report.txt"),
  useBytes = TRUE
)

# -----------------------------------------------------------------------------
# 9. Final script checks and console summary
# -----------------------------------------------------------------------------
required_outputs <- c(
  file.path(out_tables, "author_keyword_frequency.csv"),
  file.path(out_tables, "author_keyword_frequency_top20.csv"),
  file.path(out_tables, "all_keyword_frequency.csv"),
  file.path(out_tables, "trend_topics_all_keywords.csv"),
  file.path(out_tables, "thematic_map_cluster_terms.csv"),
  file.path(out_tables, "thematic_map_clusters.csv"),
  file.path(out_tables, "thematic_map_parameters.csv"),
  file.path(out_tables, "thematic_variant_comparison.csv"),
  file.path(out_figures, "trend_topics_all_keywords.png"),
  file.path(out_figures, "thematic_map_all_keywords.png"),
  file.path(out_figures, "thematic_evolution_period_1.png"),
  file.path(out_figures, "thematic_evolution_period_2.png"),
  file.path(out_reports, "04_conceptual_analysis_report.txt"),
  file.path(out_reports, "04_conceptual_analysis_variants_report.txt"),
  file.path(out_reports, "conceptual_analysis_variants_objects.rds")
)

missing_outputs <- required_outputs[!file.exists(required_outputs)]
if (length(missing_outputs) > 0L) {
  stop("Script 04 finished with missing output(s):\n",
       paste(missing_outputs, collapse = "\n"), call. = FALSE)
}

message("\nScript 04 completed successfully.")
message("Corpus: ", nrow(M), " records.")
message("Distinct Author Keywords: ", nrow(author_keyword_frequency), ".")
message("Distinct All Keywords: ", nrow(all_keyword_frequency), ".")
message("Trend Topics saved: TRUE.")
message("Main Thematic Map: ", cluster_count,
        " clusters; one representative label per cluster.")
message("Main Thematic Map saved: outputs/figures/thematic_map_all_keywords.png")
message("Main cluster terms saved: outputs/tables/thematic_map_cluster_terms.csv")
message("Thematic Evolution period maps saved: ", period_maps_saved, "/2.")
message("Sensitivity A/B/C outputs regenerated for Script 06.")
message("Reports and RDS objects saved under outputs/reports/.")
