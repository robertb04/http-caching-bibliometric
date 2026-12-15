# Script 01 — Validate the Scopus exports and screening audit

## Purpose

`scripts/01_validate_inputs.R` checks the integrity and consistency of the
three source files used by the current pipeline: the two Scopus query exports
and the screening workbook. It does not assign screening decisions to records
that are not present in the workbook.

## Input files

The following files must be present in `data/raw/`:

- `Scopus_Q1_HTTP_Caching.csv`
- `Scopus_Q2_Cache_Freshness.csv`
- `HTTP_Caching_Final_Screening_Audit.xlsx`

The two CSV exports are read with all columns as character data. This prevents
identifiers and bibliographic fields such as ISSN or article numbers from being
silently converted to numeric values and losing leading zeroes.

## Validation steps

1. Confirm that all three input files exist.
2. Read both CSV exports and stop if the CSV parser reports malformed records.
3. Confirm that each export has 45 columns and that Q1 and Q2 have identical
   column names in the same order.
4. Check for missing EIDs and duplicate EIDs within each individual export.
5. Read the `All_191_Decisions` and `Corpus_Deduplicated` sheets from the
   screening workbook.
6. Check that the audit has unique `Candidate_Row` identifiers, non-empty
   EIDs, and only the documented decision labels: `CORE`, `RELATED`,
   `EXCLUDE`, `REVIEW`, and `DUPLICATE`.
7. Reconcile duplicate decisions with the referenced canonical audit rows.
   The current workbook contains four duplicate rows that repeat a canonical
   EID and two alternate-EID rows whose DOI matches the canonical record.
8. Check the bibliographic metadata in the audit against the original Q1/Q2
   exports across all 45 Scopus fields.
9. Reconstruct the expected retained CORE + RELATED set and compare all 45
   fields with the workbook's `Corpus_Deduplicated` sheet.
10. Write machine-readable validation results and checksums for the three
    source files.

## Count definitions and current reference values

The workflow keeps the unit of each count explicit:

| Measure | Current value | Unit |
|---|---:|---|
| Q1 results | 334 | Export rows |
| Q2 results | 85 | Export rows |
| Q1 + Q2 | 419 | Raw query-result appearances |
| EIDs shared by Q1 and Q2 | 7 | Distinct EIDs |
| Combined query union | 412 | Distinct EIDs |
| Screening audit | 191 | Audit rows |
| EIDs represented in the audit | 187 | Distinct EIDs |
| Repeated EID rows in the audit | 4 | Additional audit rows |
| Query EIDs not represented in the audit | 225 | Distinct EIDs |

The value 225 is calculated as `412 - 187`. It is **not** calculated as
`419 - 191`, because those operands are different units (raw export rows and
audit rows). The 225 unrepresented EIDs are not treated as excluded records;
the supplied audit contains no individual screening decision for them.

The decision-row counts are 14 CORE, 164 RELATED, 5 EXCLUDE, 2 REVIEW, and 6
DUPLICATE. After duplicate reconciliation, 185 unique works have a non-duplicate
screening outcome. The retained exploratory corpus contains 178 unique records
(14 CORE and 164 RELATED).

## Outputs

- `outputs/tables/input_validation_checks.csv` — individual pass/fail checks.
- `outputs/tables/input_validation_values.csv` — observed and reference counts.
- `outputs/tables/input_file_manifest.csv` — file sizes, modification times, and
  MD5 checksums for the three input files.
- `outputs/tables/screening_coverage_reconciliation.csv` — coverage counts with
  explicit units and interpretations.
- `outputs/reports/input_validation_report.txt` — human-readable validation
  report.

If a hard validation check fails, the script stops and names the failed checks.
The original input files are never modified.

## Run

From the RStudio project root:

```r
source("scripts/01_validate_inputs.R")
```
