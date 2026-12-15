# Script 02 — Reconstruct the retained corpus

## Purpose

`scripts/02_build_corpus.R` reconstructs the analytical corpus from records
explicitly classified as `CORE` or `RELATED` in the screening workbook. It does
not re-run or infer the screening decisions.

## Inputs

- `data/raw/Scopus_Q1_HTTP_Caching.csv`
- `data/raw/Scopus_Q2_Cache_Freshness.csv`
- `data/raw/HTTP_Caching_Final_Screening_Audit.xlsx`

The script first sources `scripts/01_validate_inputs.R`. It therefore stops
before corpus construction if the source exports, audit decisions, or workbook
reference corpus fail validation.

## Processing steps

1. Import the original Q1 and Q2 Scopus exports as character data.
2. Import `All_191_Decisions` from the workbook.
3. Select only rows with decisions `CORE` or `RELATED`.
4. Select the original 45 Scopus columns, preserving their order and content.
5. Sort the resulting records by title and EID for stable output ordering.
6. Verify that there are exactly 178 records and 178 unique EIDs.
7. Verify that all retained EIDs occur in the union of the Q1 and Q2 exports.
8. Create separate CORE and RELATED subsets and check their expected sizes.
9. Compare the reconstructed 178-record dataset with the workbook's
   `Corpus_Deduplicated` sheet across all 45 bibliographic fields. The script
   stops if any field differs.
10. Write the reconstructed corpus and an explicit search/audit reconciliation
    table.

## Current corpus composition

| Subset | Records | Treatment |
|---|---:|---|
| CORE | 14 | Directly relevant literature |
| RELATED | 164 | Adjacent literature retained for broader context |
| **Total** | **178** | Retained exploratory corpus |

The 178 records are not all direct studies of HTTP response caching for Web
APIs. The CORE/RELATED distinction must be preserved when interpreting the
results.

## Search and audit reconciliation

The script records both raw export appearances and distinct EIDs. The combined
search contains 419 raw appearances and 412 distinct EIDs. The screening
workbook contains 191 decision rows and 187 distinct EIDs. Therefore, 225
distinct query EIDs have no individual audit row (`412 - 187`). They are not
labelled as excluded.

## Outputs

- `data/processed/corpus_178.csv`
- `data/processed/corpus_CORE_14.csv`
- `data/processed/corpus_RELATED_164.csv`
- `outputs/tables/screening_flow_counts.csv`

The generated record-level corpus remains local and is excluded from Git by the
project's `.gitignore` rules.

## Run

From the RStudio project root:

```r
source("scripts/02_build_corpus.R")
```
