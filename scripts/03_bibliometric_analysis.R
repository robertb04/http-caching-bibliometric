# 03_bibliometric_analysis.R
# Purpose:
#   Reproduce the main quantitative bibliometric indicators from the retained
#   178-record Scopus corpus, without relying on Biblioshiny.
#
# Inputs:
#   data/processed/corpus_178.csv
#
# Outputs:
#   outputs/tables/corpus_summary.csv
#   outputs/tables/annual_publications.csv
#   outputs/tables/document_types.csv
#   outputs/tables/most_relevant_authors.csv
#   outputs/tables/most_relevant_sources.csv
#   outputs/tables/most_global_cited_documents.csv
#   outputs/tables/most_local_cited_documents.csv
#   outputs/tables/reference_comparison.csv
#   outputs/reports/03_bibliometric_analysis_report.txt
#   outputs/reports/bibliometrix_objects.rds
#

source(here::here("scripts", "00_setup.R"))

# -----------------------------------------------------------------------------
# 1. Verify packages required for this analysis are present in renv
# -----------------------------------------------------------------------------
assert_packages_available(c("tidyr", "bibliometrix"))

# -----------------------------------------------------------------------------
# 2. Read and validate the reconstructed corpus
# -----------------------------------------------------------------------------
corpus_file <- here::here("data", "processed", "corpus_178.csv")
if (!file.exists(corpus_file)) {
  stop(
    "The reconstructed corpus was not found at data/processed/corpus_178.csv. ",
    "Run scripts/02_build_corpus.R first.",
    call. = FALSE
  )
}

corpus <- readr::read_csv(
  corpus_file,
  col_types = readr::cols(.default = readr::col_character()),
  na = c("", "NA"),
  show_col_types = FALSE,
  progress = FALSE
)

required_columns <- c(
  "Authors", "Title", "Year", "Source title", "Cited by", "DOI",
  "Abstract", "Author Keywords", "Index Keywords", "References",
  "Document Type", "EID"
)
missing_columns <- setdiff(required_columns, names(corpus))
if (length(missing_columns) > 0) {
  stop(
    "The reconstructed corpus is missing required columns: ",
    paste(missing_columns, collapse = ", "),
    call. = FALSE
  )
}

corpus <- corpus |>
  dplyr::mutate(
    EID = stringr::str_trim(EID),
    Year_numeric = suppressWarnings(as.integer(Year)),
    Cited_by_numeric = suppressWarnings(as.numeric(`Cited by`))
  )

if (nrow(corpus) != 178L || dplyr::n_distinct(corpus$EID) != 178L) {
  stop("Expected exactly 178 records with 178 unique EIDs.", call. = FALSE)
}
if (any(is.na(corpus$Year_numeric))) {
  stop("At least one record has a missing or invalid publication year.", call. = FALSE)
}

corpus$Cited_by_numeric[is.na(corpus$Cited_by_numeric)] <- 0

# -----------------------------------------------------------------------------
# 3. Convert the Scopus CSV with Bibliometrix's official importer
# -----------------------------------------------------------------------------
M <- bibliometrix::convert2df(
  file = corpus_file,
  dbsource = "scopus",
  format = "csv",
  remove.duplicates = FALSE
)

if (nrow(M) != nrow(corpus)) {
  stop(
    "Bibliometrix conversion changed the number of corpus records: expected ",
    nrow(corpus), " but received ", nrow(M), ".",
    call. = FALSE
  )
}
if (!all(c("UT", "CR", "SR") %in% names(M))) {
  stop(
    "Bibliometrix conversion did not create the expected fields (UT, CR, SR).",
    call. = FALSE
  )
}

normalise_eid <- function(x) toupper(stringr::str_trim(as.character(x)))
converted_eids <- normalise_eid(M$UT)
corpus_eids <- normalise_eid(corpus$EID)
missing_eids <- setdiff(corpus_eids, converted_eids)
extra_eids <- setdiff(converted_eids, corpus_eids)
if (length(missing_eids) > 0L || length(extra_eids) > 0L ||
    anyDuplicated(converted_eids) > 0L) {
  stop(
    paste0(
      "EID validation failed after Bibliometrix conversion.\n",
      "Missing from converted data: ", length(missing_eids), "\n",
      "Extra in converted data: ", length(extra_eids), "\n",
      "Duplicate converted EIDs: ", anyDuplicated(converted_eids)
    ),
    call. = FALSE
  )
}
message("Bibliometrix conversion validated: 178 matching unique EIDs (case-insensitive).")

# -----------------------------------------------------------------------------
# 4. Descriptive corpus indicators
# -----------------------------------------------------------------------------
citation_values <- corpus$Cited_by_numeric
citation_sorted <- sort(citation_values, decreasing = TRUE)
h_index <- if (length(citation_sorted) == 0L) {
  0L
} else {
  valid_ranks <- which(citation_sorted >= seq_along(citation_sorted))
  if (length(valid_ranks) == 0L) 0L else max(valid_ranks)
}

corpus_summary <- tibble::tibble(
  metric = c(
    "Publications",
    "Distinct source titles",
    "Total Scopus citations in export",
    "Mean citations per publication",
    "Median citations per publication",
    "Corpus h-index",
    "Publications with DOI",
    "Publications with Author Keywords",
    "Publications with Index Keywords",
    "Publication period start",
    "Publication period end"
  ),
  value = c(
    nrow(corpus),
    dplyr::n_distinct(corpus$`Source title`[!is.na(corpus$`Source title`) & nzchar(corpus$`Source title`)]),
    sum(citation_values, na.rm = TRUE),
    round(mean(citation_values, na.rm = TRUE), 2),
    median(citation_values, na.rm = TRUE),
    h_index,
    sum(!is.na(corpus$DOI) & nzchar(corpus$DOI)),
    sum(!is.na(corpus$`Author Keywords`) & nzchar(corpus$`Author Keywords`)),
    sum(!is.na(corpus$`Index Keywords`) & nzchar(corpus$`Index Keywords`)),
    min(corpus$Year_numeric),
    max(corpus$Year_numeric)
  )
)

# -----------------------------------------------------------------------------
# 5. Annual publication output and document types
# -----------------------------------------------------------------------------
annual_publications <- corpus |>
  dplyr::count(Year = Year_numeric, name = "Documents") |>
  dplyr::arrange(Year)

document_types <- corpus |>
  dplyr::mutate(
    Document_Type = dplyr::if_else(
      is.na(`Document Type`) | !nzchar(`Document Type`),
      "Not reported",
      `Document Type`
    )
  ) |>
  dplyr::count(Document_Type, name = "Documents") |>
  dplyr::mutate(Percentage = round(100 * Documents / sum(Documents), 1)) |>
  dplyr::arrange(dplyr::desc(Documents), Document_Type)

# -----------------------------------------------------------------------------
# 6. Most relevant authors
# -----------------------------------------------------------------------------
authors_long <- corpus |>
  dplyr::select(EID, Authors) |>
  dplyr::mutate(Authors = stringr::str_split(dplyr::coalesce(Authors, ""), ";")) |>
  tidyr::unnest(Authors) |>
  dplyr::mutate(Author = stringr::str_squish(Authors)) |>
  dplyr::filter(!is.na(Author), nzchar(Author)) |>
  dplyr::distinct(EID, Author)

most_relevant_authors <- authors_long |>
  dplyr::count(Author, name = "Documents") |>
  dplyr::arrange(dplyr::desc(Documents), Author) |>
  dplyr::slice_head(n = 20)

# -----------------------------------------------------------------------------
# 7. Most relevant sources
# -----------------------------------------------------------------------------
most_relevant_sources <- corpus |>
  dplyr::filter(!is.na(`Source title`), nzchar(`Source title`)) |>
  dplyr::distinct(EID, `Source title`) |>
  dplyr::count(Source = `Source title`, name = "Documents") |>
  dplyr::arrange(dplyr::desc(Documents), Source) |>
  dplyr::slice_head(n = 20)

# -----------------------------------------------------------------------------
# 8. Most globally cited documents
# -----------------------------------------------------------------------------
most_global_cited_documents <- corpus |>
  dplyr::transmute(
    First_Author = stringr::str_trim(stringr::str_extract(Authors, "^[^;]+")),
    Year = Year_numeric,
    Title,
    Source = `Source title`,
    Global_Citations = Cited_by_numeric,
    DOI,
    EID
  ) |>
  dplyr::arrange(dplyr::desc(Global_Citations), Year, Title) |>
  dplyr::slice_head(n = 20)

# -----------------------------------------------------------------------------
# 9. Most locally cited documents (Bibliometrix)
# -----------------------------------------------------------------------------
local_citations <- tryCatch(
  bibliometrix::localCitations(M, fast.search = FALSE, sep = ";", verbose = FALSE),
  error = function(e) {
    stop(
      "Bibliometrix local-citation calculation failed: ", conditionMessage(e),
      "\nCheck the CR (References) field and the Bibliometrix version.",
      call. = FALSE
    )
  }
)

if (is.null(local_citations$Papers)) {
  stop("Bibliometrix did not return a Papers table for local citations.", call. = FALSE)
}
local_papers <- as.data.frame(local_citations$Papers, stringsAsFactors = FALSE)
if (nrow(local_papers) > 0L) {
  paper_index <- match(as.character(local_papers$Paper), as.character(M$SR))
  local_papers$Title <- corpus$Title[paper_index]
  local_papers$Source <- corpus$`Source title`[paper_index]
  local_papers$EID <- corpus$EID[paper_index]
  local_papers <- local_papers |>
    dplyr::select(dplyr::any_of(c("Title", "Paper", "Year", "Source", "LCS", "GCS", "DOI", "EID"))) |>
    dplyr::arrange(dplyr::desc(LCS)) |>
    dplyr::slice_head(n = 20)
} else {
  local_papers <- tibble::tibble(
    Title = character(), Paper = character(), Year = integer(),
    Source = character(), LCS = integer(), GCS = integer(),
    DOI = character(), EID = character()
  )
  warning("Bibliometrix returned no locally cited documents. Check the CR field.", call. = FALSE)
}

# -----------------------------------------------------------------------------
# 10. Compare reproducible values with the submitted paper
# -----------------------------------------------------------------------------
get_summary_value <- function(metric_name) {
  value <- corpus_summary$value[match(metric_name, corpus_summary$metric)]
  if (length(value) == 0L || is.na(value)) NA_real_ else as.numeric(value)
}
get_top_author_count <- function(author_pattern) {
  x <- most_relevant_authors |>
    dplyr::filter(stringr::str_detect(stringr::str_to_lower(Author), author_pattern))
  if (nrow(x) == 0L) NA_real_ else max(x$Documents)
}

reference_comparison <- tibble::tibble(
  check = c(
    "Corpus records",
    "Distinct source titles",
    "Total Scopus citations",
    "Mean citations (rounded to 2 decimals)",
    "Median citations",
    "Corpus h-index",
    "Hasslinger F documents",
    "Hasslinger G documents",
    "Ntougias K documents"
  ),
  reference_value = c(178, 147, 1670, 9.38, 3, 20, 7, 7, 6),
  observed_value = c(
    get_summary_value("Publications"),
    get_summary_value("Distinct source titles"),
    get_summary_value("Total Scopus citations in export"),
    get_summary_value("Mean citations per publication"),
    get_summary_value("Median citations per publication"),
    get_summary_value("Corpus h-index"),
    get_top_author_count("hasslinger f"),
    get_top_author_count("hasslinger g"),
    get_top_author_count("ntougias k")
  )
) |>
  dplyr::mutate(
    matches_reference = dplyr::case_when(
      is.na(observed_value) ~ FALSE,
      check == "Mean citations (rounded to 2 decimals)" ~ abs(observed_value - reference_value) < 0.01,
      TRUE ~ observed_value == reference_value
    )
  )


affiliation_output <- here::here("outputs", "tables", "most_relevant_affiliations.csv")
if (file.exists(affiliation_output)) unlink(affiliation_output)

# -----------------------------------------------------------------------------
# 11. Export tables, report, and reusable R objects
# -----------------------------------------------------------------------------
output_tables <- here::here("outputs", "tables")
output_reports <- here::here("outputs", "reports")
dir.create(output_tables, recursive = TRUE, showWarnings = FALSE)
dir.create(output_reports, recursive = TRUE, showWarnings = FALSE)

readr::write_csv(corpus_summary, file.path(output_tables, "corpus_summary.csv"))
readr::write_csv(annual_publications, file.path(output_tables, "annual_publications.csv"))
readr::write_csv(document_types, file.path(output_tables, "document_types.csv"))
readr::write_csv(most_relevant_authors, file.path(output_tables, "most_relevant_authors.csv"))
readr::write_csv(most_relevant_sources, file.path(output_tables, "most_relevant_sources.csv"))
readr::write_csv(most_global_cited_documents, file.path(output_tables, "most_global_cited_documents.csv"))
readr::write_csv(local_papers, file.path(output_tables, "most_local_cited_documents.csv"))
readr::write_csv(reference_comparison, file.path(output_tables, "reference_comparison.csv"))

saveRDS(
  list(
    corpus = corpus,
    bibliometrix_data = M,
    local_citations = local_citations,
    corpus_summary = corpus_summary
  ),
  file = file.path(output_reports, "bibliometrix_objects.rds")
)

report_lines <- c(
  "BIBLIOMETRIC ANALYSIS REPORT",
  paste0("Generated: ", Sys.time()),
  paste0("R version: ", getRversion()),
  paste0("Bibliometrix version: ", as.character(utils::packageVersion("bibliometrix"))),
  "",
  "CORPUS SUMMARY",
  paste0(corpus_summary$metric, ": ", corpus_summary$value),
  "",
  "REFERENCE COMPARISON (affiliation counts excluded)",
  paste0(
    reference_comparison$check, ": observed=", reference_comparison$observed_value,
    "; reference=", reference_comparison$reference_value,
    "; ", ifelse(reference_comparison$matches_reference, "MATCH", "CHECK")
  ),
  "",
  paste0(
    "Overall reference comparison: ",
    sum(reference_comparison$matches_reference), "/", nrow(reference_comparison),
    " values match."
  ),
  "",
  "Affiliation rankings were not generated in this reproducible script because the earlier Biblioshiny counts could not be matched to a clearly validated counting rule.",
  "Local citations are calculated from the CR field using Bibliometrix localCitations()."
)
writeLines(report_lines, file.path(output_reports, "03_bibliometric_analysis_report.txt"), useBytes = TRUE)

message("Descriptive bibliometric analysis completed.")
message("Corpus: ", nrow(corpus), " records")
message(
  "Citation total: ", sum(citation_values),
  "; mean: ", round(mean(citation_values), 2),
  "; median: ", median(citation_values),
  "; h-index: ", h_index
)
message("Bibliometrix EID validation: 178 matching unique EIDs (case-insensitive).")
message(
  "Reference comparison: ", sum(reference_comparison$matches_reference), "/",
  nrow(reference_comparison), " matches"
)
message("Tables saved under outputs/tables/.")
message("Report saved to outputs/reports/03_bibliometric_analysis_report.txt")

if (any(!reference_comparison$matches_reference)) {
  warning(
    "Some indicators differ from the previously reported paper values. ",
    "Inspect outputs/tables/reference_comparison.csv before proceeding.",
    call. = FALSE
  )
}
