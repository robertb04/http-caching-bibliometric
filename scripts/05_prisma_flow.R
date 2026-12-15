# 05_prisma_flow.R
# Purpose:
#   Reconstruct and report the search/screening flow from the two Scopus
#   exports and the screening audit. Because the audit is incomplete and
#   contains repeated/duplicate rows, this script creates an ADAPTED
#   PRISMA-informed flow diagram rather than claiming a complete PRISMA 2020
#   systematic-review flow.


source(here::here("scripts", "00_setup.R"))

# -----------------------------------------------------------------------------
# 1. Packages and input files
# -----------------------------------------------------------------------------
assert_packages_available(c("readxl", "ggplot2"))

q1_file <- here::here("data", "raw", "Scopus_Q1_HTTP_Caching.csv")
q2_file <- here::here("data", "raw", "Scopus_Q2_Cache_Freshness.csv")
audit_file <- here::here("data", "raw", "HTTP_Caching_Final_Screening_Audit.xlsx")
input_files <- c(q1_file, q2_file, audit_file)
missing_files <- input_files[!file.exists(input_files)]
if (length(missing_files) > 0) {
  stop(
    "Missing input file(s):\n", paste(missing_files, collapse = "\n"),
    call. = FALSE
  )
}

# -----------------------------------------------------------------------------
# 2. Read the original Scopus exports and the screening audit
# -----------------------------------------------------------------------------
read_scopus <- function(path) {
  x <- readr::read_csv(
    path,
    col_types = readr::cols(.default = readr::col_character()),
    na = c("", "NA"),
    show_col_types = FALSE,
    progress = FALSE
  )
  if (!"EID" %in% names(x)) stop("Missing EID column in: ", basename(path))
  x |>
    dplyr::mutate(EID = stringr::str_trim(EID))
}

q1 <- read_scopus(q1_file)
q2 <- read_scopus(q2_file)

audit <- readxl::read_excel(
  audit_file,
  sheet = "All_191_Decisions",
  col_types = "text"
) |>
  dplyr::mutate(
    EID = stringr::str_trim(EID),
    Decision = stringr::str_to_upper(stringr::str_trim(Decision)),
    Candidate_Row = stringr::str_trim(Candidate_Row),
    Canonical_Row_if_Duplicate = stringr::str_trim(Canonical_Row_if_Duplicate),
    DOI = stringr::str_to_lower(stringr::str_trim(DOI))
  )

if (any(is.na(q1$EID) | q1$EID == "") || any(is.na(q2$EID) | q2$EID == "")) {
  stop("Q1 or Q2 contains missing EID values.", call. = FALSE)
}
if (anyDuplicated(q1$EID) > 0 || anyDuplicated(q2$EID) > 0) {
  stop("Q1 or Q2 contains repeated EIDs inside the same export.", call. = FALSE)
}
if (!all(c("Candidate_Row", "EID", "DOI", "Decision", "Canonical_Row_if_Duplicate") %in% names(audit))) {
  stop("The screening sheet does not contain all required audit columns.", call. = FALSE)
}

# -----------------------------------------------------------------------------
# 3. Reconstruct the search and screening counts
# -----------------------------------------------------------------------------
q1_eids <- unique(q1$EID)
q2_eids <- unique(q2$EID)
all_query_eids <- union(q1_eids, q2_eids)
query_overlap_eids <- intersect(q1_eids, q2_eids)
audit_eids <- unique(audit$EID)

q1_count <- nrow(q1)
q2_count <- nrow(q2)
raw_appearances <- q1_count + q2_count
distinct_query_eids <- length(all_query_eids)
query_overlap_count <- length(query_overlap_eids)
audit_rows <- nrow(audit)
audit_unique_eids <- length(audit_eids)
repeated_eid_rows <- audit_rows - audit_unique_eids
unrepresented_unique_eids <- length(setdiff(all_query_eids, audit_eids))

if (!all(audit_eids %in% all_query_eids)) {
  stop("The screening audit contains EIDs absent from both Scopus query exports.", call. = FALSE)
}

# -----------------------------------------------------------------------------
# 4. Audit duplicate decisions and canonical-row links
# -----------------------------------------------------------------------------
duplicate_decisions <- audit |>
  dplyr::filter(Decision == "DUPLICATE")

canonical_lookup <- audit |>
  dplyr::transmute(
    canonical_candidate = Candidate_Row,
    canonical_EID = EID,
    canonical_DOI = DOI
  )

duplicate_decisions <- duplicate_decisions |>
  dplyr::mutate(
    canonical_candidate = dplyr::if_else(
      !is.na(Canonical_Row_if_Duplicate) & nzchar(Canonical_Row_if_Duplicate),
      sprintf("SCR-%03d", as.integer(Canonical_Row_if_Duplicate)),
      NA_character_
    )
  ) |>
  dplyr::left_join(canonical_lookup, by = "canonical_candidate")

if (any(is.na(duplicate_decisions$canonical_EID))) {
  stop("At least one DUPLICATE row has no matching canonical audit row.", call. = FALSE)
}

same_eid_duplicate_rows <- sum(duplicate_decisions$EID == duplicate_decisions$canonical_EID)
alt_eid_same_doi_rows <- sum(
  duplicate_decisions$EID != duplicate_decisions$canonical_EID &
    !is.na(duplicate_decisions$DOI) & duplicate_decisions$DOI != "" &
    !is.na(duplicate_decisions$canonical_DOI) & duplicate_decisions$canonical_DOI != "" &
    duplicate_decisions$DOI == duplicate_decisions$canonical_DOI
)

if (same_eid_duplicate_rows + alt_eid_same_doi_rows != nrow(duplicate_decisions)) {
  stop(
    "The duplicate decisions do not reconcile as repeated EIDs or alternate EIDs with the same DOI. Inspect the audit manually.",
    call. = FALSE
  )
}

decision_levels <- c("CORE", "RELATED", "EXCLUDE", "REVIEW", "DUPLICATE")
decision_counts <- table(factor(audit$Decision, levels = decision_levels))
core_n <- unname(decision_counts[["CORE"]])
related_n <- unname(decision_counts[["RELATED"]])
exclude_n <- unname(decision_counts[["EXCLUDE"]])
review_n <- unname(decision_counts[["REVIEW"]])
duplicate_n <- unname(decision_counts[["DUPLICATE"]])
retained_n <- core_n + related_n
unique_works_with_outcome <- core_n + related_n + exclude_n + review_n

# -----------------------------------------------------------------------------
# 5. Hard checks against the previously validated reference counts
# -----------------------------------------------------------------------------
checks <- c(
  Q1_records_334 = q1_count == 334L,
  Q2_records_85 = q2_count == 85L,
  Q1_Q2_overlap_7 = query_overlap_count == 7L,
  distinct_query_EIDs_412 = distinct_query_eids == 412L,
  audit_rows_191 = audit_rows == 191L,
  audit_unique_EIDs_187 = audit_unique_eids == 187L,
  repeated_EID_rows_4 = repeated_eid_rows == 4L,
  unique_query_EIDs_not_in_audit_225 = unrepresented_unique_eids == 225L,
  CORE_14 = core_n == 14L,
  RELATED_164 = related_n == 164L,
  EXCLUDE_5 = exclude_n == 5L,
  REVIEW_2 = review_n == 2L,
  DUPLICATE_6 = duplicate_n == 6L,
  duplicate_rows_same_EID_4 = same_eid_duplicate_rows == 4L,
  duplicate_rows_alternate_EID_same_DOI_2 = alt_eid_same_doi_rows == 2L,
  retained_178 = retained_n == 178L,
  unique_works_with_outcome_185 = unique_works_with_outcome == 185L
)

check_table <- tibble::tibble(
  check = names(checks),
  passed = as.logical(checks)
)
if (!all(checks)) {
  failed <- names(checks)[!checks]
  stop(
    "Screening-flow reconciliation failed: ", paste(failed, collapse = ", "),
    ". No PRISMA-style diagram was produced.",
    call. = FALSE
  )
}

# -----------------------------------------------------------------------------
# 6. Export auditable flow counts and decision breakdown
# -----------------------------------------------------------------------------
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
    "DUPLICATE rows with same EID as canonical record",
    "DUPLICATE rows with alternate EID but same DOI",
    "Unique works with a screening outcome",
    "CORE",
    "RELATED",
    "EXCLUDE",
    "REVIEW",
    "Retained exploratory corpus (CORE + RELATED)"
  ),
  count = c(
    q1_count,
    q2_count,
    raw_appearances,
    query_overlap_count,
    distinct_query_eids,
    audit_rows,
    audit_unique_eids,
    repeated_eid_rows,
    unrepresented_unique_eids,
    duplicate_n,
    same_eid_duplicate_rows,
    alt_eid_same_doi_rows,
    unique_works_with_outcome,
    core_n,
    related_n,
    exclude_n,
    review_n,
    retained_n
  ),
  interpretation = c(
    "Raw records returned by Q1.",
    "Raw records returned by Q2.",
    "Q1 plus Q2 before cross-query de-duplication.",
    "The same Scopus EID appeared in both query exports.",
    "Union of Scopus EIDs from Q1 and Q2.",
    "Rows in All_191_Decisions; rows are not all unique EIDs.",
    "Unique Scopus EIDs present in the screening audit.",
    "Extra audit rows whose EID repeats within the audit.",
    "Unique Scopus EIDs from the query union with no EID row in the audit.",
    "Audit rows whose decision is DUPLICATE.",
    "Duplicate decision rows that repeat the canonical Scopus EID.",
    "Duplicate decision rows with a different EID but matching canonical DOI.",
    "CORE + RELATED + EXCLUDE + REVIEW after duplicate handling.",
    "Directly relevant publications retained in the corpus.",
    "Adjacent publications retained in the corpus.",
    "Records excluded during screening.",
    "Records requiring further review; not included in the retained corpus.",
    "The 178 unique records analysed in Bibliometrix."
  )
)

decision_breakdown <- tibble::tibble(
  Decision = decision_levels,
  Rows = as.integer(decision_counts),
  Share_of_191_rows_percent = round(100 * as.integer(decision_counts) / audit_rows, 1)
)

out_tables <- here::here("outputs", "tables")
out_reports <- here::here("outputs", "reports")
out_figures <- here::here("outputs", "figures")
invisible(lapply(c(out_tables, out_reports, out_figures), dir.create,
                 recursive = TRUE, showWarnings = FALSE))

readr::write_csv(flow_counts, file.path(out_tables, "prisma_flow_counts.csv"))
readr::write_csv(decision_breakdown, file.path(out_tables, "prisma_decision_breakdown.csv"))
readr::write_csv(check_table, file.path(out_tables, "prisma_flow_checks.csv"))

# -----------------------------------------------------------------------------
# 7. Build an adapted PRISMA-informed flow diagram
# -----------------------------------------------------------------------------
box_data <- tibble::tibble(
  x = c(20, 80, 50, 22, 75, 75, 18, 50, 82),
  y = c(92, 92, 78, 60, 60, 42, 16, 16, 16),
  label = c(
    paste0("Q1 Scopus search\n", q1_count, " records"),
    paste0("Q2 Scopus search\n", q2_count, " records"),
    paste0(raw_appearances, " query-result appearances\n",
           query_overlap_count, " overlapping EIDs; ", distinct_query_eids, " distinct EIDs"),
    paste0(unrepresented_unique_eids, " distinct EIDs\nnot represented in the screening audit"),
    paste0(audit_unique_eids, " distinct EIDs represented in audit\n",
           audit_rows, " decision rows; ", repeated_eid_rows, " repeated EID rows"),
    paste0(unique_works_with_outcome, " unique works with screening outcomes\n",
           duplicate_n, " rows marked DUPLICATE: ", same_eid_duplicate_rows,
           " repeated EIDs\n",
           alt_eid_same_doi_rows, " alternate EIDs merged using matching DOI"),
    paste0("Retained corpus\n", retained_n, " records\n", core_n, " CORE + ", related_n, " RELATED"),
    paste0("Excluded\n", exclude_n, " records"),
    paste0("Further review\n", review_n, " records")
  ),
  xmin = c(5, 65, 27, 4, 53, 50, 3, 37, 71),
  xmax = c(35, 95, 73, 40, 97, 100, 33, 63, 103),
  ymin = c(87, 87, 72, 53, 53, 34, 8, 8, 8),
  ymax = c(97, 97, 84, 67, 67, 50, 24, 24, 24),
  fill = c("#E8EEF7", "#E8EEF7", "#DCE8F5", "#F7F1E5", "#E8F3EC", "#F6E8E8",
           "#E2F0E7", "#F3E8E8", "#F7F1E5")
)

arrow_df <- tibble::tibble(
  x = c(20, 80, 50, 50, 75, 75, 75, 75),
  y = c(87, 87, 72, 72, 53, 35, 35, 35),
  xend = c(43, 57, 22, 75, 75, 18, 50, 82),
  yend = c(84, 84, 67, 67, 49, 24, 24, 24)
)

flow_plot <- ggplot2::ggplot() +
  ggplot2::geom_segment(
    data = arrow_df,
    ggplot2::aes(x = x, y = y, xend = xend, yend = yend),
    linewidth = 0.6,
    colour = "#4B5563",
    arrow = grid::arrow(length = grid::unit(2.2, "mm"), type = "closed")
  ) +
  ggplot2::geom_rect(
    data = box_data,
    ggplot2::aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax, fill = fill),
    colour = "#334155",
    linewidth = 0.65
  ) +
  ggplot2::scale_fill_identity() +
  ggplot2::geom_text(
    data = box_data,
    ggplot2::aes(x = x, y = y, label = label),
    size = 3.25,
    lineheight = 1.08,
    colour = "#172033"
  ) +
  ggplot2::annotate(
    "text", x = 50, y = 3,
    label = paste0(
      "Adapted screening flow. The search was not fully screened: ",
      unrepresented_unique_eids,
      " unique EIDs have no individual decision in the available audit."
    ),
    size = 3.1, colour = "#4B5563"
  ) +
  ggplot2::coord_cartesian(xlim = c(0, 108), ylim = c(0, 101), clip = "off") +
  ggplot2::labs(
    title = "Search and screening flow",
    subtitle = "Adapted PRISMA-informed representation of the Scopus corpus",
    caption = paste0(
      "The diagram distinguishes raw query appearances, unique Scopus EIDs, audit rows, and unique screened works."
    )
  ) +
  ggplot2::theme_void(base_size = 11) +
  ggplot2::theme(
    plot.title = ggplot2::element_text(face = "bold", size = 16, hjust = 0.5),
    plot.subtitle = ggplot2::element_text(size = 10.5, hjust = 0.5, colour = "#4B5563"),
    plot.caption = ggplot2::element_text(size = 8.5, hjust = 0.5, colour = "#6B7280"),
    plot.margin = ggplot2::margin(18, 22, 18, 22)
  )

ggplot2::ggsave(
  filename = file.path(out_figures, "adapted_prisma_flow.png"),
  plot = flow_plot,
  width = 13,
  height = 10.5,
  dpi = 300,
  bg = "white"
)

# -----------------------------------------------------------------------------
# 8. Write an interpretation and audit report
# -----------------------------------------------------------------------------
report_lines <- c(
  "ADAPTED PRISMA-INFORMED SEARCH AND SCREENING REPORT",
  paste0("Generated: ", Sys.time()),
  paste0("R version: ", getRversion()),
  "",
  "SEARCH COUNTS",
  paste0("Q1 records: ", q1_count),
  paste0("Q2 records: ", q2_count),
  paste0("Raw query-result appearances: ", raw_appearances),
  paste0("Overlapping EIDs across Q1 and Q2: ", query_overlap_count),
  paste0("Distinct EIDs in the combined search: ", distinct_query_eids),
  "",
  "SCREENING AUDIT COVERAGE",
  paste0("Rows in All_191_Decisions: ", audit_rows),
  paste0("Distinct EIDs in the audit: ", audit_unique_eids),
  paste0("Repeated EID rows inside the audit: ", repeated_eid_rows),
  paste0("Distinct query EIDs absent from the audit: ", unrepresented_unique_eids),
  "",
  "DUPLICATE RECONCILIATION",
  paste0("Rows marked DUPLICATE: ", duplicate_n),
  paste0("Duplicate rows sharing the canonical EID: ", same_eid_duplicate_rows),
  paste0("Alternate EID rows matched to the canonical DOI: ", alt_eid_same_doi_rows),
  "Interpretation: repeated-EID rows are extra audit rows, not additional unique works; alternate EIDs matched by DOI are reconciled to their canonical work.",
  paste0("Unique works with a screening outcome after duplicate handling: ", unique_works_with_outcome),
  "",
  "SCREENING OUTCOMES",
  paste0("CORE: ", core_n),
  paste0("RELATED: ", related_n),
  paste0("EXCLUDE: ", exclude_n),
  paste0("REVIEW: ", review_n),
  paste0("Retained exploratory corpus (CORE + RELATED): ", retained_n),
  "",
  "INTERPRETATION",
  paste0(
    "The query union contains ", distinct_query_eids,
    " unique Scopus EIDs. The screening audit represents ", audit_unique_eids,
    " of those EIDs; ", unrepresented_unique_eids,
    " unique EIDs have no individual decision recorded in the supplied audit."
  ),
  paste0(
    "The audit contains ", audit_rows, " decision rows but only ", audit_unique_eids,
    " distinct EIDs because ", repeated_eid_rows, " rows repeat an EID already present in the audit."
  ),
  paste0(
    "Six rows are marked DUPLICATE: ", same_eid_duplicate_rows,
    " repeat the canonical EID, while ", alt_eid_same_doi_rows,
    " use an alternate EID linked to a canonical record by DOI."
  ),
  "The resulting flow diagram is therefore labelled as adapted and PRISMA-informed; it is not presented as a complete PRISMA 2020 systematic-review flow.",
  "The 178-record corpus is an exploratory retained dataset, not an exhaustive screening of all Scopus search results."
)

writeLines(
  report_lines,
  con = file.path(out_reports, "05_prisma_flow_report.txt"),
  useBytes = TRUE
)

message("Adapted screening-flow reconstruction completed.")
message("Q1 + Q2 appearances: ", raw_appearances,
        "; distinct EIDs: ", distinct_query_eids,
        "; overlap: ", query_overlap_count)
message("Screening audit: ", audit_rows, " rows / ", audit_unique_eids,
        " distinct EIDs; ", unrepresented_unique_eids, " query EIDs not represented.")
message("Duplicate rows: ", duplicate_n, " (", same_eid_duplicate_rows,
        " repeated EIDs; ", alt_eid_same_doi_rows, " alternate EIDs matched by DOI).")
message("Unique works with screening outcomes: ", unique_works_with_outcome,
        "; retained corpus: ", retained_n)
message("All screening-flow checks PASSED.")
message("Tables, diagram, and report saved under outputs/.")
