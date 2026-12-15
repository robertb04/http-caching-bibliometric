# Web and HTTP Caching: Bibliometric Study

This project explores research on Web and HTTP caching published between 2015 and 2024. The analysis was carried out in R with Bibliometrix, and the findings are presented in a Quarto website.

## Repository contents

- `scripts/` — R scripts for checking the input files, rebuilding the corpus, running the analyses, and preparing the website data.
- `methodology/` — notes describing the scripts and the order in which they are run.
- `site_data/` — summary tables and figures used by the Quarto website.
- `data/raw/` — a README describing the source files needed for a full rerun. The Scopus exports and screening workbook are not included.
- `data/processed/` and `outputs/` — created locally when the analysis scripts are run; these folders are not tracked by Git.
- `renv.lock` — records the R package versions used for the analysis.

The retained corpus contains 178 records: 14 classified as CORE and 164 as RELATED. The two Scopus exports contain 412 distinct EIDs after their overlap is removed. The screening workbook records decisions for 187 of those EIDs; the other 225 do not have an individual decision in the workbook and are not counted as exclusions.

## View or build the website

The repository includes the summary tables and figures used by the website, so the website can be rendered without the original Scopus exports.

1. Open `http-caching-bibliometric.Rproj` in RStudio.
2. Restore the R packages:

   ```r
   renv::restore()
   renv::status()
   ```

3. Install Quarto separately if it is not already available.
4. In the RStudio Terminal, run:

   ```text
   quarto render
   quarto preview
   ```

Quarto writes the website to `_site/`.

## Re-run the analysis

A full rerun requires access to the original Scopus exports and screening workbook. They are not included in this repository. If you have authorised access to these files, place them in `data/raw/` using the filenames listed in `data/raw/README.md`.

Then run the scripts from the project root in this order:

```r
source("scripts/00_setup.R")
source("scripts/01_validate_inputs.R")
source("scripts/02_build_corpus.R")
source("scripts/03_bibliometric_analysis.R")
source("scripts/04_conceptual_analysis.R")
source("scripts/05_prisma_flow.R")
source("scripts/06_final_audit_export.R")
```

Script 06 checks the results from the earlier scripts and refreshes `site_data/`; it does not rerun the analyses.

## Data note

The original Scopus exports, screening workbook, and full record-level corpus are kept outside the public repository. The website uses summary tables and figures prepared from the analysis. These materials are derived from Scopus, so the university's Scopus subscription terms should be checked before the repository or website is made public.

## Publish the website

Once the repository is connected to GitHub, the website can be published with:

```text
quarto publish gh-pages
```

See the [Quarto GitHub Pages guide](https://quarto.org/docs/publishing/github-pages.html) for details.

For more detail, see the [script documentation](methodology/index.qmd) and the [reproduction guide](methodology/reproduction-steps.md).
