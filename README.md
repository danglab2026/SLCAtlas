# SLC Atlas web server source

Source snapshot prepared on 2026-11-25. SLC Atlas is an interactive web server for exploring solute carrier expression and cancer associations. This archive contains the Vue/Vuetify interface, R/Plumber API, plotting code and deployment templates. The frontend includes its Data Table catalogue and the artwork displayed on its Home and Help pages.

## Frontend

Use Node.js 24 and pnpm 10.27.0 (the version pinned in package.json). From the archive root, run:

```sh
cd Vue
pnpm install --frozen-lockfile
pnpm build
```

The compiled site is written to Vue/dist/. To open the interface during development, run `pnpm dev` from Vue/ and visit the local address printed by Vite. The frontend calls the same-origin /api path. Vite forwards those calls to the local Plumber service on port 8000. Browsing the interface and building its static pages work without an analysis data bundle.

## Backend and data

The API loads the project's processed tables at startup. To enable queries and figure downloads, supply a compatible processed data/ directory next to api.R. This source archive excludes research datasets, precomputed analysis outputs, raw sequencing files and the compiled site. Upstream study links appear in the frontend Data Table. The linked raw datasets require preprocessing into the layout below.

| Path below data/ | Runtime inputs |
| --- | --- |
| SLC_list_enriched.xlsx | Human gene catalogue with symbols, names, identifiers, aliases and summaries. |
| TCGA/ | pancancer_drawdata_SLC_enriched.rds, expression_gene_availability.tsv, tumor_normal_availability.tsv, differential_statistics.tsv, stage_sample_counts.tsv, stage_statistics.tsv, survival_availability.tsv and survival_statistics.tsv. |
| TCGA/mutation/ | genes.csv, patients.csv.gz and events.csv.gz. The current entry point loads these at startup along with the TCGA expression bundle. |
| SingleCell_PDF/ and SingleCell_NonHuman/ | Dataset directories discovered by R/singlecell/web.R. Each registered dataset has features.tsv, groups.tsv and dotplot.tsv. Datasets with embeddings additionally use the project's manifest and precomputed PDF/WebP figures. |
| Species marker directories | Tissue and cell-type marker TSVs in the layout used by slc_helpers.R, including the mouse method subdirectories and the non-model lung atlas directory. |
| ExpressionOverview/human/ | One precomputed JSON summary per human gene, named by its gene symbol. |
| KEGG/ | PDF files for the KEGG listing endpoint when present. |

The production backend used R 4.3.3 with plumber 1.2.1, ggplot2 3.4.4 and plotly 4.10.4. On Ubuntu 24.04, the packaged runtime dependencies can be installed with:

```sh
sudo apt update
sudo apt install r-base r-cran-plumber r-cran-dplyr r-cran-ggplot2 r-cran-jsonlite r-cran-stringr r-cran-patchwork r-cran-ggpubr r-cran-forcats r-cran-tidyr r-cran-plotly r-cran-readxl r-cran-data.table r-cran-survival r-cran-survminer r-cran-scales r-cran-ggrepel
```

From the archive root, with the data bundle in place:

```sh
Rscript run_server.R
```

In another terminal, run `curl -fsS http://127.0.0.1:8000/health`. The local launcher serves precomputed files under /assets/ and binds only to the local loopback interface. Seurat objects are not loaded by the web API.

## Deployment

deploy/slcatlas.service runs deploy/run_api.R. deploy/slcatlas.nginx.conf serves Vue/dist/, serves /api/assets/ from data/, and proxies other /api/ requests to Plumber. These example files use /opt/slc-atlas and the service account slc-atlas. Adjust them to your installation; replace XXX.XX in the Nginx server_name with your hostname and configure your own TLS certificate. Local development uses run_server.R and does not need Nginx.

XXX.XX also marks the site-specific contact and registration details in the About, Help and footer components. Restore your own details before deployment. Public study links are retained. The PANDORA catalogue entries link to the study DOI and its GEO accession GSE183300.

## Attribution

Vue/LICENSE contains the upstream frontend template's MIT notice. Third-party packages retain their own licenses.
