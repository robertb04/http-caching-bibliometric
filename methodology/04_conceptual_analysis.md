# Script 04 — Keyword and conceptual analysis

## Purpose

`04_conceptual_analysis.R` generates keyword-frequency tables, Trend Topics, the primary Thematic Map, Thematic Evolution outputs, and three supplementary sensitivity variants from the retained Bibliometrix object for the 178-record corpus.

## Prerequisite and input

- Run `scripts/03_bibliometric_analysis.R` successfully.
- Input: `outputs/reports/bibliometrix_objects.rds`, containing `bibliometrix_data`.
- Required Bibliometrix fields: `UT`, `PY`, `DE`, and `ID`. The script creates `KW_Merged` using `bibliometrix::mergeKeywords()` if it is absent or empty.

## Processing steps

1. Load and validate the saved Bibliometrix data frame and confirm 178 records.
2. Build long keyword tables from `DE` (Author Keywords) and `KW_Merged` (merged All Keywords). Terms are split on semicolons, trimmed, empty values removed, and repeated term-document pairs deduplicated.
3. Count documents per Author Keyword and All Keyword and save complete frequency tables plus a top-20 Author Keywords table.
4. Generate Trend Topics with `bibliometrix::fieldByYear()` using `KW_Merged`, years 2015–2024, `min.freq = 2`, and `n.items = 3`. Save its returned data and plot.
5. Generate the primary Thematic Map with the explicit parameter set below.
6. Save the returned keyword/cluster table, cluster summary, and parameter table. The number of clusters is produced by the network/clustering result; it is not set directly by `n` or `n.labels`.
7. Generate Thematic Evolution using `KW_Merged`, a split year of 2018 (periods 2015–2018 and 2019–2024), `n = 150`, `minFreq = 2`, and Louvain clustering; save the two period visualisations and tabular node/edge/data outputs.
8. Run supplementary variants `A_n50`, `B_n100`, and `C_n150`. These vary the number of terms (50, 100, 150) while keeping the variant configuration's other settings fixed. They are sensitivity comparisons, not replacements for the primary map.
9. Save reports and RDS objects so the parameters and returned Bibliometrix objects can be inspected later.

## Primary Thematic Map parameters

| Parameter | Value |
|---|---|
| Field | `KW_Merged` (All Keywords) |
| `n` | 250 |
| `minfreq` | 5 per 1,000 documents; for 178 records the script reports the effective floor of 2 occurrences |
| `ngrams` | 1 |
| `stemming` | `FALSE` |
| `size` | 0.5 |
| `n.labels` | 1 representative label per cluster |
| `community.repulsion` | 0.5 |
| `repel` | `TRUE` |
| `cluster` | `walktrap` |
| `subgraphs` | `FALSE` |
| `alpha` | 0.5 |
| `seed` | 1234 |
| Custom synonyms / removed terms | None (`NULL`) |

`n` is the maximum number of terms considered by the thematic analysis; it is not a cluster count. `n.labels` controls the number of displayed labels per cluster; it does not determine the number of clusters. Bibliometrix applies a minimum occurrence floor, so the effective threshold for a 178-document corpus is 2 terms occurrences.

## Outputs

- Keyword frequency tables under `outputs/tables/`.
- Trend Topics table and figure: `trend_topics_all_keywords.csv` and `trend_topics_all_keywords.png`.
- Primary map: `thematic_map_all_keywords.png`, plus `thematic_map_cluster_terms.csv`, `thematic_map_clusters.csv`, and `thematic_map_parameters.csv`.
- Thematic Evolution figures and tables under `outputs/figures/` and `outputs/tables/`.
- Sensitivity outputs for `A_n50`, `B_n100`, and `C_n150` under the corresponding `thematic_variants/` folders.
- Reports and RDS objects under `outputs/reports/`.

## Interpretation and limitations

- No custom thesaurus or manual synonym harmonisation is applied in this script. The merged keyword field is produced by Bibliometrix's `mergeKeywords()`.
- Keyword counts represent documents containing a term after splitting and deduplicating within each document; they are not raw occurrences in text.
- Thematic Map cluster labels and positions are algorithmic summaries of keyword co-occurrence and should be interpreted alongside the saved cluster-term table.
- The A/B/C variants are supplementary comparisons. The 250-term Walktrap map is the primary map discussed on the Results page.
- The primary map is the `n = 250`, Walktrap configuration. The earlier diagnostic comparison is not itself a reproducible script in the current repository; see `04_thematic_map_diagnostics.md` for the provenance note.

## Run

Run `scripts/04_conceptual_analysis.R` after Scripts 00–03.
