# Scopus input files

Place these three files in this folder before running the analysis:

- `Scopus_Q1_HTTP_Caching.csv`
- `Scopus_Q2_Cache_Freshness.csv`
- `HTTP_Caching_Final_Screening_Audit.xlsx`

Scripts 01, 02, and 05 read these files. They are kept locally and are excluded from Git by `.gitignore`.

`SCOPUS_HTTP_CACHING_CORPUS.csv` is an older working copy and is not used by the current scripts. The 178-record corpus is rebuilt from the CORE and RELATED decisions in the screening workbook and saved in `data/processed/`.
