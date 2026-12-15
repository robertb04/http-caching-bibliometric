# Script 00 — Environment and project setup

## Purpose

`00_setup.R` checks that the project is opened from its RStudio project file,
verifies the baseline R packages, creates the local output directories, and
records the active R session. It does not install or update analysis packages.

## Why package installation is not performed by the script

The project uses `renv.lock` to record package versions. Installing the latest
package versions automatically from an analysis script could change the
software environment and make a reproduction run differ from the environment
used to prepare the current results.

## Setup procedure

1. Install R and RStudio.
2. Open `http-caching-bibliometric.Rproj` in RStudio.
3. Install `renv` once if it is not already available:

   ```r
   install.packages("renv")
   ```

4. Restore the package versions recorded in the lockfile:

   ```r
   renv::restore()
   renv::status()
   ```

5. Run `scripts/00_setup.R`.

The script stops with an explanatory error if a required package is missing. It
does not silently substitute a newer package version.

## Outputs

- Creates `outputs/reports/`, `outputs/tables/`, and `outputs/figures/` if they
do not exist.
- Creates `data/processed/` if it does not exist.
- Writes `outputs/reports/session_info.txt`, containing the active R session
  information.

## Reproduction note

Quarto is installed separately from R and is not managed by `renv`. Record the
Quarto version used to render the website in the project documentation.
