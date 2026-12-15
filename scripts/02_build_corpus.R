# 02_build_corpus.R
# Purpose: reconstruct the retained 178-record corpus from the explicit CORE
# and RELATED decisions in the screening workbook, then export a transparent
# reconciliation that keeps raw rows and distinct EIDs as separate units.

# Script 01 sources the shared setup and stops if any input validation fails.
source(here::here("scripts", "01_validate_inputs.R"))

q1_file <- here::here("data", "raw", "Scopus_Q1_HTTP_Caching.csv")
q2_file <- here::here("data", "raw", "Scopus_Q2_Cache_Freshness.csv")
audit_file <- here::here("data", "raw", "HTTP_Caching_Final_Screening_Audit.xlsx")

read_scopus <- function(path) {
  readr::read_csv(
    path,
    col_types = readr::cols(.default = readr::col_character()),
    na = c("", "NA"),
    show_col_types = FALSE,
    progress = FALSE,
    name_repair = "minimal"
  ) |>
    dplyr::mutate(EID = stringr::str_trim(EID))
}

q1 <- read_scopus(q1_file)
q2 <- read_scopus(q2_file)

screening <- readxl::read_excel(
  audit_file,
  sheet = "All_191_Decisions",
  col_types = "text"
) |>
  dplyr::mutate(
    EID = stringr::str_trim(EID),
    Decision = stringr::str_to_upper(stringr::str_trim(Decision))
  )

corpus_reference <- readxl::read_excel(
  audit_file,
  sheet = "Corpus_Deduplicated",
  col_types = "text"
)

# Keep only records explicitly classified as CORE or RELATED.
retained_screening <- screening |>
  dplyr::filter(Decision %in% c("CORE", "RELATED"))

# Preserve the original Scopus schema and column order.
scopus_columns <- names(q1)
missing_columns <- setdiff(scopus_columns, names(retained_screening))
if (length(missing_columns) > 0L) {
  stop(
    "The screening workbook is missing Scopus fields: ",
    paste(missing_columns, collapse = ", "),
    call. = FALSE
  )
}

corpus <- retained_screening |>
  dplyr::select(dplyr::all_of(scopus_columns)) |>
  dplyr::arrange(Title, EID)

if (nrow(corpus) != 178L || dplyr::n_distinct(corpus$EID) != 178L) {
  stop("The reconstructed corpus does not contain 178 unique EID records.", call. = FALSE)
}

query_eids <- union(q1$EID, q2$EID)
if (!all(corpus$EID %in% query_eids)) {
  stop("Some retained corpus EIDs are absent from the Q1/Q2 exports.", call. = FALSE)
}

core_corpus <- corpus |>
  dplyr::semi_join(
    retained_screening |>
      dplyr::filter(Decision == "CORE") |>
      dplyr::distinct(EID),
    by = "EID"
  )

related_corpus <- corpus |>
  dplyr::semi_join(
    retained_screening |>
      dplyr::filter(Decision == "RELATED") |>
      dplyr::distinct(EID),
    by = "EID"
  )

if (nrow(core_corpus) != 14L || nrow(related_corpus) != 164L) {
  stop(
    "The reconstructed subsets do not match the reference counts (14 CORE and 164 RELATED).",
    call. = FALSE
  )
}

# Check that the generated corpus is identical to the workbook's dedicated
# deduplicated-corpus sheet across every Scopus bibliographic field.
expected_reference <- corpus_reference |>
  dplyr::select(dplyr::all_of(scopus_columns)) |>
  dplyr::arrange(Title, EID)
if (!identical(as.data.frame(corpus), as.data.frame(expected_reference))) {
  stop(
    "The reconstructed corpus differs from Corpus_Deduplicated in at least one field.\n",
    "Review the workbook and input-validation report before proceeding.",
    call. = FALSE
  )
}

readr::write_csv(corpus, here::here("data", "processed", "corpus_178.csv"))
readr::write_csv(core_corpus, here::here("data", "processed", "corpus_CORE_14.csv"))
readr::write_csv(related_corpus, here::here("data", "processed", "corpus_RELATED_164.csv"))

# Correctly distinguish raw export appearances from distinct EIDs. In
# particular, 225 is calculated as 412 distinct query EIDs minus 187 distinct
# EIDs represented in the audit; it is not calculated as 419 - 191.
audit_unique_eids <- unique(screening$EID)
unrepresented_query_eids <- setdiff(query_eids, audit_unique_eids)
repeated_audit_eid_rows <- nrow(screening) - length(audit_unique_eids)
unique_works_with_outcome <- screening |>
  dplyr::filter(Decision != "DUPLICATE") |>
  dplyr::summarise(n = dplyr::n_distinct(EID)) |>
  dplyr::pull(n)

decision_counts <- table(factor(
  screening$Decision,
  levels = c("CORE", "RELATED", "EXCLUDE", "REVIEW", "DUPLICATE")
))

flow_counts <- tibble::tibble(
  metric = c(
    "Q1 query-result records",
    "Q2 query-result records",
    "Total raw query-result appearances",
    "Overlapping EIDs between Q1 and Q2",
    "Distinct EIDs across both queries",
    "Screening audit decision rows",
    "Distinct EIDs represented in screening audit",
    "Repeated EID rows inside screening audit",
    "Distinct query EIDs not represented in screening audit",
    "Rows marked DUPLICATE in audit",
    "Unique works with a screening outcome",
    "CORE",
    "RELATED",
    "EXCLUDE",
    "REVIEW",
    "Retained exploratory corpus (CORE + RELATED)"
  ),
  count = c(
    nrow(q1),
    nrow(q2),
    nrow(q1) + nrow(q2),
    length(intersect(q1$EID, q2$EID)),
    length(query_eids),
    nrow(screening),
    length(audit_unique_eids),
    repeated_audit_eid_rows,
    length(unrepresented_query_eids),
    unname(decision_counts[["DUPLICATE"]]),
    unique_works_with_outcome,
    unname(decision_counts[["CORE"]]),
    unname(decision_counts[["RELATED"]]),
    unname(decision_counts[["EXCLUDE"]]),
    unname(decision_counts[["REVIEW"]]),
    nrow(corpus)
  ),
  unit = c(
    "export rows", "export rows", "export rows", "unique Scopus EIDs",
    "unique Scopus EIDs", "audit rows", "unique Scopus EIDs", "audit rows",
    "unique Scopus EIDs", "audit rows", "unique works", "audit rows",
    "audit rows", "audit rows", "audit rows", "unique records"
  ),
  interpretation = c(
    "Raw records returned by Q1.",
    "Raw records returned by Q2.",
    "Q1 plus Q2 before cross-query deduplication.",
    "EIDs present in both query exports.",
    "Union of EIDs from Q1 and Q2.",
    "Rows in All_191_Decisions; these are not all unique EIDs.",
    "Unique EIDs represented in the supplied screening audit.",
    "Extra audit rows whose EID repeats within the audit.",
    "Distinct query EIDs without an individual audit row; not classified as excluded.",
    "Rows explicitly marked DUPLICATE in the audit.",
    "CORE + RELATED + EXCLUDE + REVIEW after duplicate handling.",
    "Directly relevant publications retained in the corpus.",
    "Adjacent publications retained as broader context.",
    "Records explicitly excluded during screening.",
    "Records requiring further review; not included in the retained corpus.",
    "Unique records analysed in Bibliometrix."
  )
)

if (flow_counts$count[flow_counts$metric == "Distinct query EIDs not represented in screening audit"] != 225L) {
  stop("Coverage reconciliation failed: expected 225 distinct query EIDs without an audit row.", call. = FALSE)
}

readr::write_csv(
  flow_counts,
  here::here("outputs", "tables", "screening_flow_counts.csv")
)

message("Corpus reconstruction completed:")
message(" - 178 total records")
message(" - ", nrow(core_corpus), " CORE records")
message(" - ", nrow(related_corpus), " RELATED records")
message(" - 225 distinct query EIDs have no individual audit decision (not counted as exclusions)")
message("Outputs saved under data/processed/ and outputs/tables/.")
