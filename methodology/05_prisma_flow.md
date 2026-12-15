# Script 05 — Adapted search and screening flow

## Purpose

`05_prisma_flow.R` reconciles the two Scopus query exports with the available screening workbook and creates an adapted PRISMA-informed flow representation. It deliberately does not claim that all search results underwent individual screening.

## Inputs

- `data/raw/Scopus_Q1_HTTP_Caching.csv`
- `data/raw/Scopus_Q2_Cache_Freshness.csv`
- `data/raw/HTTP_Caching_Final_Screening_Audit.xlsx`
- Required workbook sheets include `All_191_Decisions` and the relevant corpus/decision sheets used by the script.

## Processing steps

1. Read the Q1 and Q2 Scopus exports and extract their EIDs.
2. Calculate the raw number of query-result appearances as Q1 rows plus Q2 rows.
3. Calculate the overlap between Q1 and Q2 by EID and the union of distinct EIDs.
4. Read the 191 screening decision rows and calculate the number of distinct EIDs represented in the audit.
5. Distinguish repeated EID rows within the audit from unique works. The audit contains 191 decision rows and 187 distinct EIDs.
6. Reconcile rows marked `DUPLICATE`: repeated-EID duplicates are extra audit rows; alternate-EID duplicates are linked to canonical works using matching DOI.
7. Calculate the number of unique works with an outcome and the counts for CORE, RELATED, EXCLUDE, and REVIEW.
8. Calculate the retained exploratory corpus as CORE + RELATED.
9. Write count tables, decision breakdown, validation checks, a flow diagram, and a text report.

## Reference counts in the supplied files

| Measure | Count |
|---|---:|
| Q1 query-result rows | 334 |
| Q2 query-result rows | 85 |
| Raw Q1 + Q2 appearances | 419 |
| EIDs appearing in both query exports | 7 |
| Distinct EIDs across both exports | 412 |
| Rows in screening audit | 191 |
| Distinct EIDs represented in audit | 187 |
| Distinct query EIDs not represented in audit | 225 |
| Unique works with a screening outcome after duplicate reconciliation | 185 |
| CORE | 14 |
| RELATED | 164 |
| EXCLUDE | 5 |
| REVIEW | 2 |
| Retained exploratory corpus (CORE + RELATED) | 178 |

## Why the diagram is adapted and PRISMA-informed

A conventional complete PRISMA flow would imply that all records identified by the searches were tracked through the screening stages. The supplied audit does not support that claim: 225 distinct EIDs from the query union have no individual decision in the available workbook. These 225 records are **not classified as excluded**. The diagram therefore distinguishes raw query appearances, unique EIDs, audit rows, unique works with recorded outcomes, and the retained exploratory corpus.

## Outputs

- `outputs/tables/prisma_flow_counts.csv`
- `outputs/tables/prisma_decision_breakdown.csv`
- `outputs/tables/prisma_flow_checks.csv`
- `outputs/figures/adapted_prisma_flow.png`
- `outputs/reports/05_prisma_flow_report.txt`

## Run

Run `scripts/05_prisma_flow.R` after the input validation and corpus reconstruction steps. The script independently reconstructs the flow counts from the raw exports and screening workbook.
