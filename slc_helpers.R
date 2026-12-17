# Website-local TCGA runtime and optional mutation adapter.
source("R/singlecell/web.R")
source("R/singlecell/degs.R")
source("R/tcga/mutation_web.R")
load_slc_tcga <- function(data_dir = "data/TCGA", code_dir = "R/tcga") {
  engine <- new.env(parent = globalenv())
  sys.source(file.path(code_dir, "pancancer_preprocess_lib.R"), engine)
  sys.source(file.path(code_dir, "pancancer_plot_lib.R"), engine)
  style <- new.env(parent = globalenv())
  style$.publication_base_api <- engine
  sys.source(file.path(code_dir, "publication_plot_lib.R"), style)
  tables <- c(expression_genes = "expression_gene_availability.tsv",
              tumor_normal = "tumor_normal_availability.tsv",
              differential = "differential_statistics.tsv",
              stage_counts = "stage_sample_counts.tsv", stage = "stage_statistics.tsv",
              survival_availability = "survival_availability.tsv",
              survival = "survival_statistics.tsv")
  bundle <- lapply(tables, function(f) data.table::fread(file.path(data_dir, f), data.table = FALSE))
  bundle$expression <- readRDS(file.path(data_dir, "pancancer_drawdata_SLC_enriched.rds"))
  stopifnot(identical(attr(bundle$expression, "expression_unit"), "log2(CPM+1)"))
  engine$plot_require_packages()
  list(engine = engine, style = style, bundle = bundle)
}

slc_tcga_gene_available <- function(tcga, catalogue, gene) {
  gene <- toupper(trimws(gene))
  gene %in% catalogue$Gene && gene %in% names(tcga$bundle$expression) &&
    any(tcga$bundle$expression_genes$gene == gene & tcga$bundle$expression_genes$available)
}

# TCGA figures are deterministic for a given query, but assembling the
# publication-style ggplot repeatedly is relatively expensive on the small
# cloud instance. Keep a small LRU cache of recently requested plot objects;
# this speeds up retries, downloads, and the General Information preview while
# keeping memory bounded.
.slc_tcga_plot_cache <- new.env(parent = emptyenv())
.slc_tcga_plot_cache_order <- character()
.slc_tcga_plot_cache_limit <- 12L

slc_tcga_plot_cache_key <- function(gene, view, cancer, cutoff, low, high) {
  paste(gene, view, cancer, cutoff, low, high, sep = "|")
}

slc_tcga_clear_plot_cache <- function() {
  rm(list = ls(envir = .slc_tcga_plot_cache, all.names = TRUE), envir = .slc_tcga_plot_cache)
  .slc_tcga_plot_cache_order <<- character()
  invisible(NULL)
}

slc_tcga_plot <- function(tcga, catalogue, gene, view = "pancancer", cancer = "",
                          cutoff = "Median", low = 25, high = 75) {
  gene <- toupper(trimws(gene))
  if (!slc_tcga_gene_available(tcga, catalogue, gene))
    stop("This gene is not in the SLC catalogue or has no TCGA expression data.")
  routes <- c(pancancer = "differential", single = "differential", stage = "stage", survival = "survival")
  if (length(view) != 1L || !view %in% names(routes)) stop("Unsupported TCGA analysis.")
  options <- tcga$engine$normalize_plot_options(list(
    analysis = unname(routes[[view]]), view = view, gene = gene, cancer = cancer,
    cutoff = cutoff, low = as.numeric(low), high = as.numeric(high),
    format = "png", output = "", preview = FALSE
  ))
  cache_key <- slc_tcga_plot_cache_key(gene, view, cancer, cutoff, low, high)
  if (exists(cache_key, envir = .slc_tcga_plot_cache, inherits = FALSE)) {
    .slc_tcga_plot_cache_order <<- c(cache_key, setdiff(.slc_tcga_plot_cache_order, cache_key))
    return(get(cache_key, envir = .slc_tcga_plot_cache, inherits = FALSE))
  }
  result <- tcga$style$.build_publication_plot(tcga$bundle, options)
  result$width <- switch(view, pancancer = 12, single = 4, 6)
  result$height <- if (view %in% c("pancancer", "single")) 6 else 5
  assign(cache_key, result, envir = .slc_tcga_plot_cache)
  .slc_tcga_plot_cache_order <<- c(cache_key, setdiff(.slc_tcga_plot_cache_order, cache_key))
  while (length(.slc_tcga_plot_cache_order) > .slc_tcga_plot_cache_limit) {
    old <- tail(.slc_tcga_plot_cache_order, 1L)
    .slc_tcga_plot_cache_order <<- head(.slc_tcga_plot_cache_order, -1L)
    if (exists(old, envir = .slc_tcga_plot_cache, inherits = FALSE)) rm(list = old, envir = .slc_tcga_plot_cache)
  }
  result
}

slc_tcga_bytes <- function(result, format = "png") {
  tmp <- tempfile(fileext = paste0(".", format))
  on.exit(unlink(tmp), add = TRUE)
  ggplot2::ggsave(tmp, plot = result$plot, device = format,
                 width = result$width, height = result$height, units = "in", dpi = 160)
  readBin(tmp, "raw", n = file.info(tmp)$size)
}

slc_tcga_response <- function(tcga, catalogue, res, gene, view = "pancancer",
                              cancer = "", cutoff = "Median", low = 25, high = 75,
                              format = "png") {
  tryCatch({
    result <- slc_tcga_plot(tcga, catalogue, gene, view, cancer, cutoff, low, high)
    slc_tcga_bytes(result, format)
  }, error = function(e) {
    res$status <- 400L
    # Set the JSON serializer explicitly even on binary image/download routes.
    res$serializer <- plumber::serializer_json(auto_unbox = TRUE)
    reason <- conditionMessage(e)
    messages <- c(no_survival_eligible_patients = "No patients with usable survival data are available.",
                  constant_expression = "Expression is constant; this comparison cannot be tested.",
                  cutoffs_not_separable_due_to_ties = "Expression ties prevent separation at these cutoffs. Please choose different cutoffs.",
                  missing_survival_group = "One expression group is empty. Please choose different cutoffs.",
                  no_observed_events = "No survival events are available for this comparison.")
    if (reason %in% names(messages)) reason <- unname(messages[[reason]])
    list(message = gsub("_", " ", reason, fixed = TRUE))
  })
}

SLC_SPECIES_FOLDERS <- c(
  "Macaca fascicularis" = "macaca_fascicularis",
  "Zebrafish" = "zebrafish",
  "Microcebus" = "microcebus",
  "11 non-model species (lung atlas)" = "11 non-model species (lung atlas)",
  "Cat" = "cat",
  "Pangolin" = "pangolin",
  "Tiger" = "tiger"
)

SLC_HUMAN_DATASETS <- c(
  "All_Tissue", "Bladder", "Blood", "Bone_Marrow", "Eye", "Fat", "Heart",
  "Kidney", "Large_Intestine", "Liver", "Lung", "Lymph_Node", "Mammary", "Muscle",
  "Pancreas", "Prostate", "Salivary_Gland", "Skin", "Small_Intestine",
  "Spleen", "Thymus", "Tongue", "Trachea", "Uterus", "Vasculature"
)

slc_species_folder <- function(species) {
  folder <- unname(SLC_SPECIES_FOLDERS[species])
  if (length(folder) != 1L || is.na(folder)) NULL else folder
}

SLC_LUNG_SPECIES <- c("Deer", "Dog", "Duck", "Goat", "Hamster", "Lizard", "Pigeon", "Rabbit")

list_slc_datasets <- function(species, method = "droplet", data_root = "data") {
  if (species %in% SLC_LUNG_SPECIES) {
    path <- file.path(data_root, "11 non-model species (lung atlas)", paste0(species, "_marker_slcs.tsv"))
    return(if (file.exists(path)) "Lung" else character())
  }
  if (identical(species, "Human")) {
    return(SLC_HUMAN_DATASETS)
  }

  if (identical(species, "Mouse")) {
    if (!method %in% c("droplet", "facs")) return(character())
    directory <- file.path(data_root, "mouse", method)
    prefix <- paste0(method, "_")
  } else {
    folder <- slc_species_folder(species)
    if (is.null(folder)) return(character())
    directory <- file.path(data_root, folder)
    prefix <- ""
  }

  if (!dir.exists(directory)) return(character())

  files <- list.files(directory, pattern = "_marker_slcs\\.tsv$", ignore.case = FALSE)
  if (!length(files)) return(character())

  if (identical(species, "Mouse")) {
    files <- files[startsWith(files, prefix)]
    datasets <- sub(paste0("^", prefix), "", files)
  } else {
    datasets <- files
  }
  datasets <- sub("_marker_slcs\\.tsv$", "", datasets)
  datasets <- datasets[order(tolower(datasets), datasets)]

  if (identical(species, "Microcebus")) {
    special <- intersect(c("All_Celltype", "All_Organ", "All_Tissue"), datasets)
    datasets <- c(setdiff(datasets, special), special)
  }

  unname(datasets)
}

slc_marker_path <- function(species, dataset, method = "droplet", data_root = "data") {
  if (!is.character(dataset) || length(dataset) != 1L || !nzchar(dataset)) return(NULL)
  if (!dataset %in% list_slc_datasets(species, method, data_root)) return(NULL)
  if (species %in% SLC_LUNG_SPECIES) {
    return(file.path(data_root, "11 non-model species (lung atlas)", paste0(species, "_marker_slcs.tsv")))
  }

  if (identical(species, "Human")) {
    directory <- file.path(data_root, "human")
    filename <- paste0(dataset, "_marker_slcs.tsv")
  } else if (identical(species, "Mouse")) {
    directory <- file.path(data_root, "mouse", method)
    filename <- paste0(method, "_", dataset, "_marker_slcs.tsv")
  } else {
    directory <- file.path(data_root, slc_species_folder(species))
    filename <- paste0(dataset, "_marker_slcs.tsv")
  }

  path <- file.path(directory, filename)
  if (file.exists(path)) path else NULL
}

read_slc_marker_data <- function(species, dataset, method = "droplet", data_root = "data") {
  path <- slc_marker_path(species, dataset, method, data_root)
  if (is.null(path)) return(NULL)

  tryCatch({
    marker_data <- read.delim(path, check.names = FALSE)
    if ("cluster" %in% names(marker_data)) marker_data$cluster <- factor(marker_data$cluster)
    marker_data
  }, error = function(error) {
    warning(sprintf("Unable to load marker data '%s': %s", path, error$message))
    NULL
  })
}

slc_character_column <- function(values) {
  result <- if (is.numeric(values)) {
    format(values, scientific = FALSE, trim = TRUE)
  } else {
    as.character(values)
  }
  result[is.na(result)] <- ""
  trimws(result)
}

load_slc_catalogue <- function(path = "data/SLC_list_enriched.xlsx") {
  if (!file.exists(path)) stop(sprintf("SLC gene catalogue not found: %s", path))
  if (!requireNamespace("readxl", quietly = TRUE)) {
    stop("Package 'readxl' is required to load the SLC gene catalogue.")
  }

  required_columns <- c("Gene", "Name", "Ensembl ID", "HGNC ID", "Alias", "Summary")
  catalogue <- readxl::read_excel(path)
  missing_columns <- setdiff(required_columns, names(catalogue))
  if (length(missing_columns)) {
    stop(sprintf(
      "SLC gene catalogue is missing required columns: %s",
      paste(missing_columns, collapse = ", ")
    ))
  }

  catalogue <- as.data.frame(catalogue[required_columns], stringsAsFactors = FALSE)
  catalogue[] <- lapply(catalogue, slc_character_column)
  catalogue
}

split_slc_aliases <- function(alias) {
  if (length(alias) != 1L || is.na(alias) || !nzchar(trimws(alias))) return(character())
  aliases <- trimws(unlist(strsplit(alias, ",", fixed = TRUE), use.names = FALSE))
  unique(aliases[nzchar(aliases)])
}

resolve_slc_gene <- function(query, catalogue) {
  if (length(query) != 1L || is.na(query) || !nzchar(trimws(query))) return(NULL)
  normalized_query <- toupper(trimws(query))

  canonical_rows <- which(toupper(catalogue$Gene) == normalized_query)
  if (length(canonical_rows) == 1L) return(catalogue[canonical_rows, , drop = FALSE])
  if (length(canonical_rows) > 1L) return(NULL)

  alias_rows <- which(vapply(
    catalogue$Alias,
    function(value) normalized_query %in% toupper(split_slc_aliases(value)),
    logical(1)
  ))
  if (length(alias_rows) != 1L) return(NULL)
  catalogue[alias_rows, , drop = FALSE]
}
