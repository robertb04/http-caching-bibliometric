# 01_validate_inputs.R
# Purpose: validate the two Scopus exports, the screening workbook, and the
# retained corpus reference. All record counts are calculated using explicit
# units (raw export rows, distinct EIDs, audit rows, or unique works).


source(here::here("scripts", "00_setup.R"))

# -----------------------------------------------------------------------------
# 1. Input paths and file checks
# -----------------------------------------------------------------------------
q1_file <- here::here("data", "raw", "Scopus_Q1_HTTP_Caching.csv")
q2_file <- here::here("data", "raw", "Scopus_Q2_Cache_Freshness.csv")
audit_file <- here::here("data", "raw", "HTTP_Caching_Final_Screening_Audit.xlsx")

input_files <- c(
  Q1 = q1_file,
  Q2 = q2_file,
  screening_workbook = audit_file
)
missing_files <- input_files[!file.exists(input_files)]
if (length(missing_files) > 0L) {
  stop(
    "Missing input file(s):\n",
    paste(missing_files, collapse = "\n"),
    "\nPlace the authorized source files in data/raw/ using the documented filenames.",
    call. = FALSE
  )
}

# -----------------------------------------------------------------------------
# 2. Read and structurally validate the Scopus exports
# -----------------------------------------------------------------------------
read_scopus_csv <- function(path) {
  data <- readr::read_csv(
    path,
    col_types = readr::cols(.default = readr::col_character()),
    na = c("", "NA"),
    show_col_types = FALSE,
    progress = FALSE,
    name_repair = "minimal"
  )

  parse_issues <- readr::problems(data)
  if (nrow(parse_issues) > 0L) {
    issue_file <- file.path(
      here::here("outputs", "reports"),
      paste0(tools::file_path_sans_ext(basename(path)), "_csv_parse_issues.csv")
    )
    readr::write_csv(parse_issues, issue_file)
    stop(
      "CSV parsing problems were detected in ", basename(path), ". See ",
      issue_file, ". The source export has not been modified.",
      call. = FALSE
    )
  }

  if (!"EID" %in% names(data)) {
    stop("The Scopus export has no EID column: ", basename(path), call. = FALSE)
  }

  data |>
    dplyr::mutate(EID = stringr::str_trim(EID))
}

q1 <- read_scopus_csv(q1_file)
q2 <- read_scopus_csv(q2_file)

if (ncol(q1) != 45L || ncol(q2) != 45L) {
  stop(
    "Expected 45 Scopus columns in each export. Found Q1 = ", ncol(q1),
    " and Q2 = ", ncol(q2), ".",
    call. = FALSE
  )
}
if (!identical(names(q1), names(q2))) {
  stop("Q1 and Q2 do not have the same Scopus column names and order.", call. = FALSE)
}

required_scopus_columns <- c(
  "Authors", "Title", "Year", "Source title", "Cited by",
  "Abstract", "Author Keywords", "Index Keywords", "Affiliations",
  "Document Type", "References", "EID"
)
missing_columns <- setdiff(required_scopus_columns, names(q1))
if (length(missing_columns) > 0L) {
  stop(
    "The Scopus exports are missing required columns: ",
    paste(missing_columns, collapse = ", "),
    call. = FALSE
  )
}

for (dataset_name in c("Q1", "Q2")) {
  dataset <- if (dataset_name == "Q1") q1 else q2
  if (any(is.na(dataset$EID) | dataset$EID == "")) {
    stop(dataset_name, " contains missing EID values.", call. = FALSE)
  }
  if (anyDuplicated(dataset$EID) > 0L) {
    stop(dataset_name, " contains duplicate EIDs within the export.", call. = FALSE)
  }
}

# -----------------------------------------------------------------------------
# 3. Read the audit workbook and check its required structure
# -----------------------------------------------------------------------------
screening <- readxl::read_excel(
  audit_file,
  sheet = "All_191_Decisions",
  col_types = "text"
) |>
  dplyr::mutate(
    Candidate_Row = stringr::str_trim(Candidate_Row),
    EID = stringr::str_trim(EID),
    DOI = stringr::str_trim(DOI),
    Decision = stringr::str_to_upper(stringr::str_trim(Decision)),
    Canonical_Row_if_Duplicate = stringr::str_trim(Canonical_Row_if_Duplicate)
  )

corpus_reference <- readxl::read_excel(
  audit_file,
  sheet = "Corpus_Deduplicated",
  col_types = "text"
)

required_audit_columns <- c(
  "Candidate_Row", "EID", "DOI", "Decision", "Canonical_Row_if_Duplicate"
)
missing_audit_columns <- setdiff(required_audit_columns, names(screening))
if (length(missing_audit_columns) > 0L) {
  stop(
    "All_191_Decisions is missing required columns: ",
    paste(missing_audit_columns, collapse = ", "),
    call. = FALSE
  )
}
missing_corpus_columns <- setdiff(names(q1), names(corpus_reference))
if (length(missing_corpus_columns) > 0L) {
  stop(
    "Corpus_Deduplicated is missing Scopus fields: ",
    paste(missing_corpus_columns, collapse = ", "),
    call. = FALSE
  )
}

if (any(is.na(screening$Candidate_Row) | screening$Candidate_Row == "")) {
  stop("The screening audit contains missing Candidate_Row values.", call. = FALSE)
}
if (anyDuplicated(screening$Candidate_Row) > 0L) {
  stop("Candidate_Row values are not unique in the screening audit.", call. = FALSE)
}
if (any(is.na(screening$EID) | screening$EID == "")) {
  stop("The screening audit contains missing EID values.", call. = FALSE)
}

valid_decisions <- c("CORE", "RELATED", "EXCLUDE", "REVIEW", "DUPLICATE")
unknown_decisions <- setdiff(unique(screening$Decision), valid_decisions)
if (length(unknown_decisions) > 0L) {
  stop("Unexpected screening decision(s): ", paste(unknown_decisions, collapse = ", "), call. = FALSE)
}

# -----------------------------------------------------------------------------
# 4. Reconcile duplicate rows and canonical references
# -----------------------------------------------------------------------------
all_query_eids <- union(q1$EID, q2$EID)
shared_eids <- intersect(q1$EID, q2$EID)
audit_unique_eids <- unique(screening$EID)

if (!all(audit_unique_eids %in% all_query_eids)) {
  stop("The screening audit contains EIDs absent from both Q1 and Q2.", call. = FALSE)
}

canonical_lookup <- screening |>
  dplyr::transmute(
    canonical_candidate = Candidate_Row,
    canonical_EID = EID,
    canonical_DOI_key = stringr::str_to_lower(stringr::str_trim(DOI)),
    canonical_decision = Decision
  )

duplicate_rows <- screening |>
  dplyr::filter(Decision == "DUPLICATE") |>
  dplyr::mutate(
    canonical_candidate = paste0(
      "SCR-",
      stringr::str_pad(as.character(suppressWarnings(as.integer(Canonical_Row_if_Duplicate))),
                       width = 3, side = "left", pad = "0")
    )
  ) |>
  dplyr::mutate(DOI_key = stringr::str_to_lower(stringr::str_trim(DOI))) |>
  dplyr::left_join(canonical_lookup, by = "canonical_candidate")

if (nrow(duplicate_rows) > 0L && any(is.na(duplicate_rows$canonical_EID))) {
  stop("At least one DUPLICATE row has no valid canonical audit-row reference.", call. = FALSE)
}

same_eid_duplicate_rows <- sum(duplicate_rows$EID == duplicate_rows$canonical_EID, na.rm = TRUE)
alternate_eid_same_doi_rows <- sum(
  duplicate_rows$EID != duplicate_rows$canonical_EID &
    !is.na(duplicate_rows$DOI) & duplicate_rows$DOI != "" &
    !is.na(duplicate_rows$canonical_DOI_key) & duplicate_rows$canonical_DOI_key != "" &
    duplicate_rows$DOI_key == duplicate_rows$canonical_DOI_key,
  na.rm = TRUE
)

if (same_eid_duplicate_rows + alternate_eid_same_doi_rows != nrow(duplicate_rows)) {
  stop(
    "Duplicate rows do not reconcile as repeated EIDs or alternate EIDs with matching DOI values.",
    call. = FALSE
  )
}
if (any(duplicate_rows$canonical_decision == "DUPLICATE", na.rm = TRUE)) {
  stop("A DUPLICATE row points to another DUPLICATE row instead of a canonical record.", call. = FALSE)
}

# -----------------------------------------------------------------------------
# 5. Calculate counts using the correct units
# -----------------------------------------------------------------------------
expected <- c(
  Q1_records = 334L,
  Q2_records = 85L,
  shared_EIDs = 7L,
  distinct_query_EIDs = 412L,
  screening_rows = 191L,
  distinct_screened_EIDs = 187L,
  repeated_EID_rows_in_audit = 4L,
  unrepresented_distinct_query_EIDs = 225L,
  CORE = 14L,
  RELATED = 164L,
  EXCLUDE = 5L,
  REVIEW = 2L,
  DUPLICATE = 6L,
  same_EID_duplicate_rows = 4L,
  alternate_EID_same_DOI_duplicate_rows = 2L,
  unique_works_with_screening_outcome = 185L,
  retained_records = 178L,
  nonempty_unique_DOIs_in_retained_corpus = 155L
)

decision_levels <- c("CORE", "RELATED", "EXCLUDE", "REVIEW", "DUPLICATE")
decision_counts <- table(factor(screening$Decision, levels = decision_levels))
retained_screening <- screening |>
  dplyr::filter(Decision %in% c("CORE", "RELATED"))
retained_unique_eids <- unique(retained_screening$EID)

screening_nonduplicate <- screening |>
  dplyr::filter(Decision != "DUPLICATE")
unique_works_with_outcome <- dplyr::n_distinct(screening_nonduplicate$EID)
unrepresented_query_eids <- setdiff(all_query_eids, audit_unique_eids)

corpus_reference <- corpus_reference |>
  dplyr::mutate(EID = stringr::str_trim(EID))
corpus_reference_unique_eids <- unique(corpus_reference$EID)

retained_nonempty_dois <- stringr::str_to_lower(retained_screening$DOI[
  !is.na(retained_screening$DOI) & retained_screening$DOI != ""
])

# Compare all 45 bibliographic fields
scopus_columns <- names(q1)
expected_corpus <- retained_screening |>
  dplyr::select(dplyr::all_of(scopus_columns)) |>
  dplyr::arrange(EID)
reference_corpus_ordered <- corpus_reference |>
  dplyr::select(dplyr::all_of(scopus_columns)) |>
  dplyr::arrange(EID)
corpus_fields_match_reference <- identical(
  as.data.frame(expected_corpus),
  as.data.frame(reference_corpus_ordered)
)

# Compare audited bibliographic metadata with the original query exports.
query_records <- dplyr::bind_rows(q1, q2) |>
  dplyr::distinct(EID, .keep_all = TRUE)
audit_unique_records <- screening |>
  dplyr::select(dplyr::all_of(scopus_columns)) |>
  dplyr::distinct(EID, .keep_all = TRUE)
metadata_join <- dplyr::inner_join(
  audit_unique_records,
  query_records,
  by = "EID",
  suffix = c("_audit", "_query")
)
metadata_fields <- setdiff(scopus_columns, "EID")
metadata_fields_match <- all(vapply(metadata_fields, function(field) {
  audit_values <- metadata_join[[paste0(field, "_audit")]]
  query_values <- metadata_join[[paste0(field, "_query")]]
  same_values <- (is.na(audit_values) & is.na(query_values)) |
    (!is.na(audit_values) & !is.na(query_values) & audit_values == query_values)
  all(same_values)
}, logical(1))) && nrow(metadata_join) == length(audit_unique_eids)

observed <- c(
  Q1_records = nrow(q1),
  Q2_records = nrow(q2),
  shared_EIDs = length(shared_eids),
  distinct_query_EIDs = length(all_query_eids),
  screening_rows = nrow(screening),
  distinct_screened_EIDs = length(audit_unique_eids),
  repeated_EID_rows_in_audit = nrow(screening) - length(audit_unique_eids),
  unrepresented_distinct_query_EIDs = length(unrepresented_query_eids),
  CORE = unname(decision_counts[["CORE"]]),
  RELATED = unname(decision_counts[["RELATED"]]),
  EXCLUDE = unname(decision_counts[["EXCLUDE"]]),
  REVIEW = unname(decision_counts[["REVIEW"]]),
  DUPLICATE = unname(decision_counts[["DUPLICATE"]]),
  same_EID_duplicate_rows = same_eid_duplicate_rows,
  alternate_EID_same_DOI_duplicate_rows = alternate_eid_same_doi_rows,
  unique_works_with_screening_outcome = unique_works_with_outcome,
  retained_records = length(retained_unique_eids),
  nonempty_unique_DOIs_in_retained_corpus = length(unique(retained_nonempty_dois))
)

checks <- c(
  Q1_records = observed[["Q1_records"]] == expected[["Q1_records"]],
  Q2_records = observed[["Q2_records"]] == expected[["Q2_records"]],
  Q1_Q2_shared_EIDs = observed[["shared_EIDs"]] == expected[["shared_EIDs"]],
  distinct_query_EIDs = observed[["distinct_query_EIDs"]] == expected[["distinct_query_EIDs"]],
  screening_rows = observed[["screening_rows"]] == expected[["screening_rows"]],
  distinct_screened_EIDs = observed[["distinct_screened_EIDs"]] == expected[["distinct_screened_EIDs"]],
  repeated_EID_rows_in_audit = observed[["repeated_EID_rows_in_audit"]] == expected[["repeated_EID_rows_in_audit"]],
  unrepresented_distinct_query_EIDs = observed[["unrepresented_distinct_query_EIDs"]] == expected[["unrepresented_distinct_query_EIDs"]],
  CORE = observed[["CORE"]] == expected[["CORE"]],
  RELATED = observed[["RELATED"]] == expected[["RELATED"]],
  EXCLUDE = observed[["EXCLUDE"]] == expected[["EXCLUDE"]],
  REVIEW = observed[["REVIEW"]] == expected[["REVIEW"]],
  DUPLICATE = observed[["DUPLICATE"]] == expected[["DUPLICATE"]],
  same_EID_duplicate_rows = observed[["same_EID_duplicate_rows"]] == expected[["same_EID_duplicate_rows"]],
  alternate_EID_same_DOI_duplicate_rows = observed[["alternate_EID_same_DOI_duplicate_rows"]] == expected[["alternate_EID_same_DOI_duplicate_rows"]],
  unique_works_with_screening_outcome = observed[["unique_works_with_screening_outcome"]] == expected[["unique_works_with_screening_outcome"]],
  retained_records = observed[["retained_records"]] == expected[["retained_records"]],
  retained_EIDs_unique = length(retained_screening$EID) == length(retained_unique_eids),
  retained_EIDs_match_reference = setequal(retained_unique_eids, corpus_reference_unique_eids),
  corpus_reference_has_178_rows = nrow(corpus_reference) == 178L,
  corpus_reference_has_exactly_45_columns = ncol(corpus_reference) == 45L,
  corpus_reference_EIDs_unique = length(corpus_reference_unique_eids) == nrow(corpus_reference),
  corpus_all_45_fields_match_audit = corpus_fields_match_reference,
  audited_EIDs_are_in_query_exports = all(audit_unique_eids %in% all_query_eids),
  audit_metadata_matches_query_exports = metadata_fields_match,
  retained_nonempty_DOIs_are_unique = length(unique(retained_nonempty_dois)) == length(retained_nonempty_dois),
  retained_nonempty_DOI_count = observed[["nonempty_unique_DOIs_in_retained_corpus"]] == expected[["nonempty_unique_DOIs_in_retained_corpus"]]
)

validation_table <- tibble::tibble(
  check = names(checks),
  passed = as.logical(checks)
)

observed_values <- tibble::tibble(
  metric = names(expected),
  expected = as.integer(expected),
  observed = as.integer(observed)
)

# -----------------------------------------------------------------------------
# 6. Write reproducibility artifacts and source-file checksums
# -----------------------------------------------------------------------------
output_tables <- here::here("outputs", "tables")
output_reports <- here::here("outputs", "reports")

readr::write_csv(
  validation_table,
  file.path(output_tables, "input_validation_checks.csv")
)
readr::write_csv(
  observed_values,
  file.path(output_tables, "input_validation_values.csv")
)

input_info <- file.info(input_files)
input_manifest <- tibble::tibble(
  input_name = names(input_files),
  file_name = basename(input_files),
  size_bytes = as.numeric(input_info$size),
  modified = format(input_info$mtime, "%Y-%m-%d %H:%M:%S %Z"),
  md5 = unname(tools::md5sum(unname(input_files)))
)
readr::write_csv(input_manifest, file.path(output_tables, "input_file_manifest.csv"))

coverage_table <- tibble::tibble(
  metric = c(
    "Raw Q1 + Q2 query-result appearances",
    "Distinct EIDs across Q1 + Q2",
    "Screening audit rows",
    "Distinct EIDs represented in screening audit",
    "Distinct query EIDs not represented in screening audit"
  ),
  value = c(
    nrow(q1) + nrow(q2),
    length(all_query_eids),
    nrow(screening),
    length(audit_unique_eids),
    length(unrepresented_query_eids)
  ),
  unit = c("export rows", "unique Scopus EIDs", "audit rows", "unique Scopus EIDs", "unique Scopus EIDs"),
  interpretation = c(
    "Q1 and Q2 row counts added before cross-query de-duplication.",
    "Union of the EID sets in Q1 and Q2.",
    "Rows in All_191_Decisions; not all rows have unique EIDs.",
    "Unique EIDs present in the supplied screening audit.",
    "Unique EIDs in the combined queries without an individual audit row. These are not classified as excluded."
  )
)
readr::write_csv(coverage_table, file.path(output_tables, "screening_coverage_reconciliation.csv"))

report_lines <- c(
  "INPUT VALIDATION REPORT",
  paste0("Generated: ", Sys.time()),
  "",
  "COUNTS (units are stated explicitly)",
  paste0("Q1 export rows: ", nrow(q1)),
  paste0("Q2 export rows: ", nrow(q2)),
  paste0("Raw query-result appearances (Q1 + Q2): ", nrow(q1) + nrow(q2)),
  paste0("Shared EIDs between Q1 and Q2: ", length(shared_eids)),
  paste0("Distinct EIDs across both queries: ", length(all_query_eids)),
  paste0("Screening audit rows: ", nrow(screening)),
  paste0("Distinct EIDs represented in the audit: ", length(audit_unique_eids)),
  paste0("Repeated EID rows inside the audit: ", nrow(screening) - length(audit_unique_eids)),
  paste0("Distinct query EIDs without an individual audit row: ", length(unrepresented_query_eids)),
  paste0("CORE rows: ", unname(decision_counts[["CORE"]])),
  paste0("RELATED rows: ", unname(decision_counts[["RELATED"]])),
  paste0("EXCLUDE rows: ", unname(decision_counts[["EXCLUDE"]])),
  paste0("REVIEW rows: ", unname(decision_counts[["REVIEW"]])),
  paste0("DUPLICATE rows: ", unname(decision_counts[["DUPLICATE"]])),
  paste0("Unique works with a non-DUPLICATE screening outcome: ", unique_works_with_outcome),
  paste0("Retained CORE + RELATED records: ", length(retained_unique_eids)),
  "",
  "INTERPRETATION",
  "The 225 unrepresented items are distinct Scopus EIDs without an individual decision in the supplied audit.",
  "They are not counted as EXCLUDE and no screening decision is inferred for them.",
  "The difference 419 - 191 is not used as a coverage measure because it mixes raw export appearances with audit rows.",
  "",
  "CHECK RESULTS",
  paste(validation_table$check, ifelse(validation_table$passed, "PASS", "FAIL")),
  "",
  paste0("Overall result: ", if (all(checks)) "PASS" else "FAIL")
)

writeLines(
  report_lines,
  file.path(output_reports, "input_validation_report.txt"),
  useBytes = TRUE
)

if (!all(checks)) {
  failed <- names(checks)[!checks]
  stop(
    "Input validation failed for: ", paste(failed, collapse = ", "),
    ". Review outputs/tables/input_validation_checks.csv and the report.",
    call. = FALSE
  )
}

message("Input validation PASSED: ", sum(checks), "/", length(checks), " checks.")
message("Coverage reconciliation: 412 distinct query EIDs - 187 audited EIDs = 225 without an individual audit row.")
message("See outputs/reports/input_validation_report.txt and outputs/tables/input_file_manifest.csv.")
