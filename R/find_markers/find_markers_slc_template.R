#!/usr/bin/env Rscript
# Illustrative template for SLC marker screening in one Seurat dataset.
# Usage:
#   Rscript find_markers_slc_template.R input_seurat.rds slc_symbols.csv group_column output.tsv
#
# This example documents the FindAllMarkers settings used for tissue/cell-group
# comparisons. It does not include or redistribute any SLC Atlas expression data.

suppressPackageStartupMessages({
  library(Seurat)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 4L) {
  stop("Arguments: <seurat_rds> <slc_symbols_csv> <metadata_group_column> <output_tsv>")
}

seurat_file <- args[[1]]
slc_file <- args[[2]]
group_column <- args[[3]]
output_file <- args[[4]]

obj <- readRDS(seurat_file)
slc_symbols <- read.csv(slc_file, header = FALSE, stringsAsFactors = FALSE)[[1]]
slc_symbols <- unique(trimws(as.character(slc_symbols)))
slc_symbols <- slc_symbols[nzchar(slc_symbols)]

if (!"RNA" %in% Assays(obj)) stop("The Seurat object must contain an RNA assay.")
if (!group_column %in% colnames(obj[[]])) {
  stop("Metadata column not found: ", group_column)
}

available <- rownames(obj[["RNA"]])
features <- intersect(slc_symbols, available)
if (length(features) == 0L) stop("No supplied SLC symbols were found in the RNA assay.")

keep_cells <- !is.na(obj[[group_column]][, 1])
obj <- subset(obj, cells = colnames(obj)[keep_cells])
if (nlevels(factor(obj[[group_column]][, 1])) < 2L) {
  stop("At least two non-missing groups are required.")
}
Idents(obj) <- obj[[group_column]][, 1]

markers <- FindAllMarkers(
  object = obj,
  assay = "RNA",
  slot = "data",
  features = features,
  only.pos = FALSE,
  min.pct = 0.05,
  logfc.threshold = 0.5,
  test.use = "wilcox",
  min.cells.feature = 3,
  min.cells.group = 3,
  random.seed = 2
)

write.table(markers, file = output_file, sep = "\t", quote = FALSE, row.names = FALSE)
message("Wrote ", nrow(markers), " marker rows to ", output_file)
