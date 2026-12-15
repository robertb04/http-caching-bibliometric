# Script 03 — Descriptive bibliometric analysis

## Purpose

`03_bibliometric_analysis.R` calculates descriptive indicators for the retained 178-record corpus. It imports the Scopus CSV with Bibliometrix and summarises publication, author, source, and citation information. The current script does not calculate institutional affiliation rankings.

## Prerequisite and input

- Run `scripts/02_build_corpus.R` successfully.
- Input: `data/processed/corpus_178.csv` (178 records; 45 Scopus export fields).
- Required packages: `bibliometrix`, `dplyr`, `tidyr`, `stringr`, `tibble`, `readr`, and `here` (plus dependencies recorded in `renv.lock`).

## Processing steps

1. Source `00_setup.R` and verify that the required packages are available in the restored project library.
2. Read the corpus with all source columns treated as character data. This prevents identifiers and bibliographic strings from being converted to numeric values.
3. Check required fields, the expected row count, unique EIDs, and valid publication years. Blank Scopus citation counts are treated as zero for the descriptive calculations.
4. Convert the Scopus CSV using `bibliometrix::convert2df()` with `dbsource = "scopus"` and `format = "csv"`.
5. Compare the imported Bibliometrix identifiers (`UT`) with the source EIDs case-insensitively. The script stops if records are missing, extra, or duplicated after conversion.
6. Calculate the corpus profile: publication count, distinct source titles, total/mean/median Scopus citations in the supplied export, corpus h-index, metadata coverage, and publication-year range.
7. Count annual publications and document types.
8. Split the Scopus `Authors` field on semicolons and count distinct author-document pairs. This is a productivity count, not an author-disambiguation exercise.
9. Count documents by source title.
10. Rank documents by the `Cited by` value present in the Scopus export. These are export-time global citation counts and can change as Scopus updates its records.
11. Calculate local citations from the Bibliometrix converted reference field using `bibliometrix::localCitations()` and associate returned source records with corpus metadata.
12. Compare selected calculated values with the reference values embedded in the script and write the comparison table. Reference values are checks against the previously reported analysis; they are not used to calculate the indicators.

## Outputs

- Tables under `outputs/tables/`: corpus summary, annual output, document types, author/source rankings, globally/local cited documents, and reference comparison.
- Report: `outputs/reports/03_bibliometric_analysis_report.txt`.
- Reusable object: `outputs/reports/bibliometrix_objects.rds`.
- Session information: `outputs/reports/session_info.txt` (written by setup).

## Interpretation and limitations

- Citation counts are taken from the Scopus export used for this analysis and may change in later exports.
- The h-index is calculated for this 178-record corpus, not for individual authors or the entire field.
- Author names are counted as supplied by Scopus; name variants are not manually disambiguated.
- Institutional affiliation rankings are not part of the current analysis because the exported affiliation data did not support a consistent counting method.
- Local citation counts depend on the references exported by Scopus and the matching behaviour of the locked Bibliometrix version.

## Run

From the project root in RStudio, run `scripts/03_bibliometric_analysis.R` after Scripts 00–02.
