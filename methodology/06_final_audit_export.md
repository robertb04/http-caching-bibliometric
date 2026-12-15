# Script 06 — Final checks and website data

## Purpose

`06_final_audit_export.R` checks the results from Scripts 03–05 and refreshes `site_data/`, which contains the tables and figures used by the Quarto website. It does not run the bibliometric analyses again.

## Before running

Run Scripts 00–05 first. Script 04 should have created the main 250-term Walktrap Thematic Map, the two Thematic Evolution period maps, the cluster table, and the supplementary sensitivity results. Script 05 should have created the screening-flow tables and figure.

## What the script does

1. Checks that the expected reports, tables, and figures are present.
2. Checks the main corpus totals and the key bibliometric results.
3. Checks the keyword tables and Trend Topics output.
4. Checks the settings and results of the main Thematic Map.
5. Checks the two Thematic Evolution period maps and the Sankey diagram.
6. Checks the supplementary 50-, 100-, and 150-term results.
7. Checks the search and screening counts produced by Script 05.
8. Writes validation results and a manifest for the generated files.
9. Rebuilds `site_data/` with the summary tables and figures used by the website.

The website shows the main Thematic Map and the main Thematic Evolution analysis. The supplementary maps remain in `outputs/` and are kept for comparison and reproducibility.

## Cluster summary

The full `outputs/tables/thematic_map_clusters.csv` file contains detailed information about the terms in each cluster. For the website, the script creates a shorter table with the cluster number, representative label, number of terms, centrality, density, and total keyword frequency.

## Outputs

- `outputs/tables/final_validation_checks.csv`
- `outputs/tables/final_artifact_manifest.csv`
- `outputs/reports/06_final_audit_report.txt`
- `site_data/tables/` — summary tables used by Quarto
- `site_data/figures/` — figures used by Quarto
- `site_data/README-data-release.txt`
- `site_data/site_data_manifest.csv`

## Run

Run this script after Scripts 03–05 have completed. Run it again whenever an upstream result or a website figure changes, then render the Quarto website.

## Data note

The website uses summary tables and figures from the Scopus-based analysis. The original exports and the full record-level corpus remain in the local project files. The terms of the university's Scopus access apply to any material shared outside the project.
