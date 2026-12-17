## Dependency-light helpers used by the TCGA pan-cancer preprocessing runner.
## This file only defines functions; sourcing it does not read or write data.

strip_ensembl_version <- function(x) {
  sub("\\.[0-9]+$", "", as.character(x))
}

resolve_canonical_catalogue <- function(base_dir) {
  base_dir <- normalizePath(base_dir, winslash = "/", mustWork = TRUE)
  candidate <- file.path(dirname(dirname(base_dir)), "SLC_list_enriched.xlsx")
  if (!file.exists(candidate)) stop(sprintf("Canonical SLC catalogue does not exist: %s", candidate))
  normalizePath(candidate, winslash = "/", mustWork = TRUE)
}

tcga_patient_id <- function(x) {
  value <- as.character(x)
  result <- rep(NA_character_, length(value))
  matched <- !is.na(value) & grepl(
    "^TCGA-[A-Z0-9]{2}-[A-Z0-9]{4}(-[0-9]{2}[A-Z])?(-[A-Z0-9]{2}[A-Z0-9]{1,2})?(-[A-Z0-9]{4}-[0-9]{2})?$",
    value
  )
  result[matched] <- substr(value[matched], 1L, 12L)
  result
}

tcga_sample_code <- function(x) {
  value <- as.character(x)
  result <- rep(NA_character_, length(value))
  matched <- !is.na(value) & grepl(
    "^TCGA-[A-Z0-9]{2}-[A-Z0-9]{4}-[0-9]{2}[A-Z](-[A-Z0-9]{2}[A-Z0-9]{1,2})?(-[A-Z0-9]{4}-[0-9]{2})?$",
    value
  )
  result[matched] <- substr(value[matched], 14L, 15L)
  result
}

validate_tcga_sample_ids <- function(x, context = "sample IDs") {
  value <- as.character(x)
  valid <- !is.na(value) & nzchar(value) & !is.na(tcga_sample_code(value))
  if (!all(valid)) {
    examples <- unique(value[!valid])
    examples <- head(ifelse(is.na(examples), "<NA>", examples), 3L)
    stop(sprintf("%s contain malformed TCGA sample identifier(s): %s.",
                 context, paste(examples, collapse = ", ")))
  }
  invisible(value)
}

normalize_full_transcriptome_cpm <- function(full_expression, sample_ids, genes) {
  stopifnot(is.data.frame(full_expression) || is.matrix(full_expression))
  if (is.null(rownames(full_expression)) || anyNA(rownames(full_expression)) ||
      any(!nzchar(rownames(full_expression)))) {
    stop("full_expression must have non-missing gene-symbol row names.")
  }
  if (anyDuplicated(rownames(full_expression))) {
    stop("full_expression contains duplicate gene-symbol row names.")
  }
  full_sample_ids <- colnames(full_expression)
  validate_tcga_sample_ids(full_sample_ids, "full_expression column names")
  validate_tcga_sample_ids(sample_ids, "requested sample IDs")
  sample_ids <- as.character(sample_ids)
  if (anyDuplicated(sample_ids)) stop("requested sample IDs must be unique.")
  sample_index <- match(sample_ids, full_sample_ids)
  if (anyNA(sample_index)) {
    stop(sprintf("full_expression is missing %d requested sample ID(s).", sum(is.na(sample_index))))
  }

  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  gene_index <- match(genes, rownames(full_expression))
  available <- !is.na(gene_index)
  available_genes <- genes[available]
  available_rows <- gene_index[available]
  normalized_matrix <- matrix(
    NA_real_, nrow = length(sample_ids), ncol = length(available_genes),
    dimnames = list(NULL, available_genes)
  )
  library_sizes <- numeric(length(sample_ids))
  tolerance <- 1e-5
  integer_like_value_n <- 0
  fractional_value_n <- 0
  max_distance_from_integer <- 0

  ## Reconstruct and discard one full-transcriptome sample at a time.  This
  ## avoids allocating a second 19,259 x 11,057 matrix alongside the RDS.
  for (output_column in seq_along(sample_index)) {
    logged <- as.numeric(full_expression[, sample_index[[output_column]], drop = TRUE])
    count_like <- 2^logged - 1
    distance_from_integer <- abs(count_like - round(count_like))
    valid <- is.finite(logged) & is.finite(count_like) & count_like >= 0
    if (!all(valid)) {
      stop(sprintf("Could not reconstruct finite nonnegative count-like values for sample %s.",
                   sample_ids[[output_column]]))
    }
    integer_like_value_n <- integer_like_value_n + sum(distance_from_integer <= tolerance)
    fractional_value_n <- fractional_value_n + sum(distance_from_integer > tolerance)
    max_distance_from_integer <- max(max_distance_from_integer, distance_from_integer)
    library_size <- sum(count_like)
    if (!is.finite(library_size) || library_size <= 0) {
      stop(sprintf("Full-transcriptome library size is zero or non-finite for sample %s.",
                   sample_ids[[output_column]]))
    }
    library_sizes[[output_column]] <- library_size
    if (length(available_rows)) {
      normalized_matrix[output_column, ] <- log2(count_like[available_rows] / library_size * 1e6 + 1)
    }
  }

  expression <- data.frame(sample_id = sample_ids, normalized_matrix,
                           stringsAsFactors = FALSE, check.names = FALSE)
  normalization_factors <- data.frame(
    sample_id = sample_ids,
    library_size = library_sizes,
    cpm_multiplier = 1e6 / library_sizes,
    full_transcriptome_gene_n = rep(as.integer(nrow(full_expression)), length(sample_ids)),
    source_unit = rep("log2(count-like abundance+1)", length(sample_ids)),
    normalization_method = rep("full-transcriptome library-size CPM", length(sample_ids)),
    output_unit = rep("log2(CPM+1)", length(sample_ids)),
    stringsAsFactors = FALSE
  )
  gene_availability <- data.frame(
    gene = genes,
    available = available,
    source_row_index = as.integer(gene_index),
    source_unit = rep("log2(count-like abundance+1)", length(genes)),
    output_unit = rep("log2(CPM+1)", length(genes)),
    stringsAsFactors = FALSE
  )
  list(
    expression = expression,
    normalization_factors = normalization_factors,
    gene_availability = gene_availability,
    audit = list(
      source_unit = "log2(count-like abundance+1)", output_unit = "log2(CPM+1)",
      formula = "log2((2^x-1)/full_transcriptome_library_size*1e6+1); fractional values preserved",
      full_transcriptome_gene_n = as.integer(nrow(full_expression)),
      source_sample_n = as.integer(ncol(full_expression)),
      requested_sample_n = as.integer(length(sample_ids)),
      matched_sample_n = as.integer(length(sample_ids)),
      available_gene_n = as.integer(sum(available)),
      missing_genes = unname(genes[!available]), zero_library_n = 0L,
      integer_like_value_n = as.numeric(integer_like_value_n),
      fractional_value_n = as.numeric(fractional_value_n),
      max_distance_from_integer = as.numeric(max_distance_from_integer)
    )
  )
}

normalize_stage <- function(x) {
  value <- tolower(trimws(as.character(x)))
  token <- sub("^stage[[:space:]]*", "", value)
  result <- rep(NA_character_, length(value))

  stage_i <- !is.na(token) & token %in% c("i", "ia", "ib", "ic", "is")
  stage_ii <- !is.na(token) & token %in% c("ii", "iia", "iib", "iic")
  stage_iii <- !is.na(token) & token %in% c("iii", "iiia", "iiib", "iiic")
  stage_iv <- !is.na(token) & token %in% c("iv", "iva", "ivb", "ivc")
  result[stage_i] <- "Stage I"
  result[stage_ii] <- "Stage II"
  result[stage_iii] <- "Stage III"
  result[stage_iv] <- "Stage IV"
  result
}

classify_mutation_effect <- function(x) {
  value <- tolower(trimws(as.character(x)))
  result <- rep("Other/non-coding", length(value))
  result[is.na(value)] <- NA_character_

  truncating <- !is.na(value) & grepl(
    "frameshift|stop_gained|stop_lost|start_lost|nonsense", value
  )
  splice <- !is.na(value) & grepl(
    "splice_acceptor_variant|splice_donor_variant|splice_region_variant", value
  )
  in_frame <- !is.na(value) & grepl(
    "in[-_]?frame[_ ]?(insertion|deletion)", value
  )
  missense <- !is.na(value) & grepl("missense_variant", value)
  synonymous <- !is.na(value) & grepl("synonymous_variant", value)
  other_protein_altering <- !is.na(value) & grepl("protein_altering_variant", value)

  ## Assign in precedence order so compound annotations have one stable class.
  result[synonymous] <- "Synonymous"
  result[other_protein_altering] <- "Other protein-altering"
  result[missense] <- "Missense"
  result[in_frame] <- "In-frame"
  result[splice] <- "Splice"
  result[truncating] <- "Truncating"
  result
}

is_protein_altering <- function(x) {
  value <- tolower(trimws(as.character(x)))
  !is.na(value) & grepl(
    paste(
      c(
        "missense_variant", "frameshift", "stop_gained", "stop_lost", "start_lost",
        "splice_acceptor_variant", "splice_donor_variant",
        "in[-_]?frame[_ ]?(insertion|deletion)", "protein_altering_variant"
      ),
      collapse = "|"
    ),
    value
  )
}

assign_survival_groups <- function(data, method = c("Median", "Quartile", "Custom"),
                                   low_percentile = NULL, high_percentile = NULL) {
  method <- match.arg(method)
  stopifnot(is.data.frame(data), all(c("sample_id", "expression") %in% names(data)))
  if (!is.numeric(data$expression)) {
    stop("expression must be numeric.")
  }

  finite_expression <- is.finite(data$expression)
  result <- data[finite_expression, , drop = FALSE]
  result <- result[order(result$expression, result$sample_id), , drop = FALSE]
  result$group <- rep(NA_character_, nrow(result))
  result$low_value <- rep(NA_real_, nrow(result))
  result$high_value <- rep(NA_real_, nrow(result))
  result$cutoff_status <- rep("ok", nrow(result))

  if (method == "Median") {
    low_n <- floor(nrow(result) / 2)
    if (low_n > 0L) {
      result$group[seq_len(low_n)] <- "Low"
    }
    high_start <- low_n + 1L
    if (high_start <= nrow(result)) {
      result$group[seq.int(high_start, nrow(result))] <- "High"
    }
    return(result)
  }

  if (method == "Quartile") {
    low_percentile <- 25
    high_percentile <- 75
  }
  valid_cutoffs <- is.numeric(low_percentile) && is.numeric(high_percentile) &&
    length(low_percentile) == 1L && length(high_percentile) == 1L &&
    is.finite(low_percentile) && is.finite(high_percentile) &&
    low_percentile >= 1 && high_percentile <= 99 && low_percentile < high_percentile
  if (!valid_cutoffs) {
    stop("Cutoffs must satisfy 1 <= low < high <= 99.")
  }

  if (nrow(result) == 0L) {
    return(result)
  }
  low_value <- unname(stats::quantile(
    result$expression, low_percentile / 100, na.rm = TRUE, type = 7
  ))
  high_value <- unname(stats::quantile(
    result$expression, high_percentile / 100, na.rm = TRUE, type = 7
  ))
  result$low_value <- rep(low_value, nrow(result))
  result$high_value <- rep(high_value, nrow(result))
  if (!is.na(low_value) && !is.na(high_value) && low_value >= high_value) {
    result$cutoff_status <- rep("cutoffs_not_separable_due_to_ties", nrow(result))
    return(result)
  }
  result$group[result$expression <= low_value] <- "Low"
  result$group[result$expression >= high_value] <- "High"
  result
}

reverse_km_median_followup <- function(time, status) {
  time <- as.numeric(time)
  status <- as.numeric(status)
  included <- is.finite(time) & time > 0 & is.finite(status) & status %in% c(0, 1)
  if (!any(included)) return(NA_real_)
  fit <- survival::survfit(survival::Surv(time[included], 1 - status[included]) ~ 1)
  median <- unname(summary(fit)$table[["median"]])
  if (length(median) != 1L || !is.finite(median)) NA_real_ else as.numeric(median)
}

## Clinical enrichment and deterministic patient-level sample selection ------

enrich_expression_clinical <- function(expression_data, phenotype) {
  stopifnot(is.data.frame(expression_data), is.data.frame(phenotype))
  required_phenotype <- c("sample", "diagnoses.tumor_stage")
  if (!all(required_phenotype %in% names(phenotype))) {
    stop("phenotype must contain sample and diagnoses.tumor_stage columns.")
  }
  if (!"time" %in% names(expression_data)) {
    stop("expression_data must contain a time column.")
  }
  if (!is.numeric(expression_data$time)) {
    stop("expression_data$time must be numeric.")
  }

  ## ID is the historical column name.  sample_id is the normalized name used
  ## by the new analysis tables; when both exist, ID remains authoritative.
  if (!"ID" %in% names(expression_data) && !"sample_id" %in% names(expression_data)) {
    stop("expression_data must contain an ID or sample_id column.")
  }
  sample_ids <- if ("ID" %in% names(expression_data)) {
    as.character(expression_data$ID)
  } else {
    as.character(expression_data$sample_id)
  }
  if (anyNA(sample_ids) || any(!nzchar(sample_ids))) {
    stop("expression sample IDs must be non-missing and non-empty.")
  }
  validate_tcga_sample_ids(sample_ids, "expression sample IDs")

  phenotype_samples <- as.character(phenotype$sample)
  if (anyNA(phenotype_samples) || any(!nzchar(phenotype_samples))) {
    stop("phenotype sample IDs must be non-missing and non-empty.")
  }
  validate_tcga_sample_ids(phenotype_samples, "phenotype sample IDs")
  if (anyDuplicated(phenotype_samples)) {
    stop("phenotype contains duplicate sample IDs.")
  }
  phenotype_index <- match(sample_ids, phenotype_samples)
  if (anyNA(phenotype_index)) {
    stop(sprintf("phenotype is missing %d expression sample ID(s).", sum(is.na(phenotype_index))))
  }

  result <- expression_data
  if (!"ID" %in% names(result)) {
    result$ID <- sample_ids
  }
  ## Keep the full aliquot/sample ID, including its vial suffix.
  result$sample_id <- sample_ids
  result$patient_id <- tcga_patient_id(sample_ids)
  result$stage_raw <- as.character(phenotype$diagnoses.tumor_stage[phenotype_index])
  result$stage <- normalize_stage(result$stage_raw)
  result$time_months <- result$time / 30
  result
}

select_patient_tumor <- function(data) {
  stopifnot(is.data.frame(data))
  required <- c("patient_id", "Type")
  if (!all(required %in% names(data))) {
    stop("data must contain patient_id and Type columns.")
  }
  if (!"sample_id" %in% names(data)) {
    if (!"ID" %in% names(data)) {
      stop("data must contain a sample_id or ID column.")
    }
    data$sample_id <- as.character(data$ID)
  }

  patient_ids <- as.character(data$patient_id)
  sample_ids <- as.character(data$sample_id)
  tumor <- !is.na(patient_ids) & nzchar(patient_ids) &
    !is.na(sample_ids) & nzchar(sample_ids) &
    !is.na(data$Type) & toupper(trimws(as.character(data$Type))) == "TUMOR"
  tumor_rows <- which(tumor)

  if (!length(tumor_rows)) {
    result <- data[FALSE, , drop = FALSE]
    attr(result, "selection_audit") <- list(
      input_rows = nrow(data), tumor_rows = 0L, patients_selected = 0L,
      duplicate_tumor_rows = 0L, excluded_rows = nrow(data)
    )
    return(result)
  }

  codes <- substr(sample_ids[tumor_rows], 14L, 15L)
  numeric_codes <- suppressWarnings(as.integer(codes))
  priority <- rep(Inf, length(tumor_rows))
  priority[codes == "01"] <- 1
  priority[codes == "02"] <- 2
  priority[codes == "06"] <- 3
  other_numeric <- !is.na(numeric_codes) & !(codes %in% c("01", "02", "06"))
  priority[other_numeric] <- 4 + numeric_codes[other_numeric]

  ## Sort by patient, preferred sample code, complete sample ID, then source
  ## row.  The final key makes even otherwise identical rows deterministic.
  order_index <- order(patient_ids[tumor_rows], priority,
                       sample_ids[tumor_rows], tumor_rows, na.last = TRUE)
  ordered_rows <- tumor_rows[order_index]
  keep <- !duplicated(patient_ids[ordered_rows])
  selected_rows <- ordered_rows[keep]
  result <- data[selected_rows, , drop = FALSE]

  duplicate_tumor_rows <- length(tumor_rows) - length(selected_rows)
  attr(result, "selection_audit") <- list(
    input_rows = nrow(data),
    tumor_rows = length(tumor_rows),
    patients_selected = length(selected_rows),
    duplicate_tumor_rows = duplicate_tumor_rows,
    excluded_rows = nrow(data) - length(selected_rows)
  )
  result
}

## Focal copy-number alteration preparation ---------------------------------

pancancer_cnv_phenotype_type <- function(x) {
  value <- tolower(trimws(as.character(x)))
  result <- rep(NA_character_, length(value))
  result[!is.na(value) & grepl("normal", value)] <- "Normal"
  tumor <- !is.na(value) & grepl("tumou?r|metastatic|cancer|new primary", value)
  result[tumor] <- "Tumor"
  result
}

prepare_cnv_slc <- function(gistic, gene_catalogue, phenotype) {
  stopifnot(is.data.frame(gistic), is.data.frame(gene_catalogue), is.data.frame(phenotype))
  if (!ncol(gistic)) stop("gistic must contain an Ensembl ID column and sample columns.")
  pancancer_require_columns(gene_catalogue, c("Gene", "Ensembl ID"), "prepare_cnv_slc")
  pancancer_require_columns(
    phenotype, c("sample", "project.project_id", "samples.sample_type"), "prepare_cnv_slc"
  )

  gistic_ids <- strip_ensembl_version(gistic[[1L]])
  catalogue_ids <- strip_ensembl_version(gene_catalogue[["Ensembl ID"]])
  catalogue_genes <- as.character(gene_catalogue$Gene)
  valid_catalogue <- !is.na(catalogue_ids) & nzchar(catalogue_ids) &
    !is.na(catalogue_genes) & nzchar(catalogue_genes)
  if (anyDuplicated(catalogue_ids[valid_catalogue])) {
    stop("gene_catalogue has duplicate Ensembl IDs after version stripping.")
  }
  if (anyDuplicated(catalogue_genes[valid_catalogue])) {
    stop("gene_catalogue has duplicate gene symbols.")
  }
  if (anyDuplicated(gistic_ids[!is.na(gistic_ids) & nzchar(gistic_ids)])) {
    stop("gistic has duplicate Ensembl IDs after version stripping.")
  }

  matched_rows <- match(catalogue_ids[valid_catalogue], gistic_ids)
  matched <- !is.na(matched_rows)
  matched_catalogue_rows <- which(valid_catalogue)[matched]
  matched_gistic_rows <- matched_rows[matched]
  missing_genes <- catalogue_genes[which(valid_catalogue)[!matched]]

  source_sample_ids <- names(gistic)[-1L]
  canonical_sample_ids <- sub("\\.[0-9]+$", "", source_sample_ids)
  validate_tcga_sample_ids(canonical_sample_ids, "GISTIC sample IDs")
  phenotype_samples <- as.character(phenotype$sample)
  validate_tcga_sample_ids(phenotype_samples, "phenotype sample IDs")
  if (anyDuplicated(phenotype_samples)) stop("phenotype contains duplicate sample IDs.")
  phenotype_index <- match(canonical_sample_ids, phenotype_samples)
  phenotype_type <- rep(NA_character_, length(source_sample_ids))
  phenotype_type[!is.na(phenotype_index)] <- pancancer_cnv_phenotype_type(
    phenotype[["samples.sample_type"]][phenotype_index[!is.na(phenotype_index)]]
  )
  cancer <- rep(NA_character_, length(source_sample_ids))
  cancer[!is.na(phenotype_index)] <- sub(
    "^TCGA-", "", as.character(phenotype[["project.project_id"]][phenotype_index[!is.na(phenotype_index)]])
  )
  sample_data <- data.frame(
    source_index = seq_along(source_sample_ids), source_sample_id = source_sample_ids,
    sample_id = canonical_sample_ids, patient_id = tcga_patient_id(canonical_sample_ids),
    Cancer = cancer, Type = phenotype_type, stringsAsFactors = FALSE
  )
  selected <- select_patient_tumor(sample_data)
  selection_audit <- attr(selected, "selection_audit")
  if (!nrow(selected)) {
    matrix_data <- matrix(integer(), nrow = length(matched_catalogue_rows), ncol = 0L,
                          dimnames = list(catalogue_genes[matched_catalogue_rows], character()))
  } else {
    selected_columns <- names(gistic)[selected$source_index + 1L]
    values <- if (inherits(gistic, "data.table")) {
      as.matrix(gistic[matched_gistic_rows, ..selected_columns])
    } else {
      as.matrix(gistic[matched_gistic_rows, selected_columns, drop = FALSE])
    }
    if (!is.numeric(values) || anyNA(values) || !all(values %in% c(-1, 0, 1))) {
      stop("Observed SLC CNV values must be limited to -1, 0, and 1.")
    }
    storage.mode(values) <- "integer"
    rownames(values) <- catalogue_genes[matched_catalogue_rows]
    colnames(values) <- selected$patient_id
    matrix_data <- values
  }
  observed <- unique(as.vector(matrix_data))
  if (length(observed) && (!all(!is.na(observed)) || !all(observed %in% c(-1L, 0L, 1L)))) {
    stop("Observed SLC CNV values must be limited to -1, 0, and 1.")
  }
  storage.mode(matrix_data) <- "integer"

  gene_metadata <- data.frame(
    gene = catalogue_genes[matched_catalogue_rows],
    ensembl_id = catalogue_ids[matched_catalogue_rows],
    stringsAsFactors = FALSE
  )
  sample_metadata <- selected[, c("source_sample_id", "sample_id", "patient_id", "Cancer", "Type"), drop = FALSE]
  rownames(sample_metadata) <- NULL
  list(
    matrix = matrix_data, gene_metadata = gene_metadata, sample_metadata = sample_metadata,
    audit = list(
      input_genes = as.integer(nrow(gistic)), matched_genes = as.integer(length(matched_catalogue_rows)),
      missing_genes = unname(missing_genes), input_samples = as.integer(length(source_sample_ids)),
      phenotype_matched_samples = as.integer(sum(!is.na(phenotype_index))),
      tumor_samples = as.integer(selection_audit$tumor_rows),
      patients_selected = as.integer(selection_audit$patients_selected),
      duplicate_tumor_samples = as.integer(selection_audit$duplicate_tumor_rows),
      phenotype_unmatched_samples = as.integer(sum(is.na(phenotype_index)))
    )
  )
}

pancancer_validate_cnv_object <- function(cnv_object) {
  if (!is.list(cnv_object) || !all(c("matrix", "gene_metadata", "sample_metadata") %in% names(cnv_object))) {
    stop("cnv_object must contain matrix, gene_metadata, and sample_metadata.")
  }
  if (!is.matrix(cnv_object$matrix) || !is.integer(cnv_object$matrix)) {
    stop("cnv_object$matrix must be an integer matrix.")
  }
  if (!all(c("patient_id", "Cancer", "Type") %in% names(cnv_object$sample_metadata))) {
    stop("cnv_object$sample_metadata must contain patient_id, Cancer, and Type.")
  }
  if (ncol(cnv_object$matrix) != nrow(cnv_object$sample_metadata) ||
      !identical(colnames(cnv_object$matrix), as.character(cnv_object$sample_metadata$patient_id))) {
    stop("cnv_object matrix columns must align with sample_metadata patient IDs.")
  }
  observed <- unique(as.vector(cnv_object$matrix))
  if (length(observed) && (!all(!is.na(observed)) || !all(observed %in% c(-1L, 0L, 1L)))) {
    stop("cnv_object contains unsupported CNV values.")
  }
  invisible(cnv_object)
}

compute_cnv_frequency <- function(cnv_object) {
  pancancer_validate_cnv_object(cnv_object)
  cancers <- sort(unique(as.character(cnv_object$sample_metadata$Cancer)))
  cancers <- cancers[!is.na(cancers) & nzchar(cancers)]
  genes <- rownames(cnv_object$matrix)
  rows <- lapply(genes, function(gene) lapply(cancers, function(cancer) {
    columns <- which(as.character(cnv_object$sample_metadata$Cancer) == cancer)
    values <- cnv_object$matrix[gene, columns]
    profiled_n <- length(values)
    loss_n <- sum(values == -1L)
    neutral_n <- sum(values == 0L)
    gain_n <- sum(values == 1L)
    pancancer_result_table(
      cancer = cancer, gene = gene, profiled_n = as.integer(profiled_n),
      focal_loss_n = as.integer(loss_n), neutral_n = as.integer(neutral_n), focal_gain_n = as.integer(gain_n),
      focal_loss_pct = if (profiled_n) 100 * loss_n / profiled_n else NA_real_,
      neutral_pct = if (profiled_n) 100 * neutral_n / profiled_n else NA_real_,
      focal_gain_pct = if (profiled_n) 100 * gain_n / profiled_n else NA_real_
    )
  }))
  data.table::rbindlist(unlist(rows, recursive = FALSE), use.names = TRUE, fill = TRUE)
}

pancancer_cnv_expression_patients <- function(patient_expression) {
  pancancer_require_columns(patient_expression, c("patient_id", "Cancer"), "CNV expression association")
  result <- patient_expression
  if ("Type" %in% names(result)) {
    result <- result[pancancer_is_tumor(result$Type), , drop = FALSE]
  }
  result <- result[!is.na(result$patient_id) & nzchar(as.character(result$patient_id)), , drop = FALSE]
  if (!nrow(result) || !anyDuplicated(result$patient_id)) return(result)
  if ("Type" %in% names(result) && ("sample_id" %in% names(result) || "ID" %in% names(result))) {
    return(select_patient_tumor(result))
  }
  result[order(as.character(result$patient_id), seq_len(nrow(result))), , drop = FALSE][
    !duplicated(as.character(result$patient_id)), , drop = FALSE
  ]
}

pancancer_exact_sample_match <- function(assay_metadata, expression) {
  pancancer_require_columns(assay_metadata, c("sample_id", "patient_id", "Cancer"),
                            "exact sample matching")
  pancancer_require_columns(expression, c("sample_id", "patient_id", "Cancer"),
                            "exact sample matching")
  validate_tcga_sample_ids(assay_metadata$sample_id, "assay sample IDs")
  validate_tcga_sample_ids(expression$sample_id, "expression sample IDs")
  assay_sample_key <- paste(as.character(assay_metadata$Cancer),
                            as.character(assay_metadata$sample_id), sep = "\r")
  expression_sample_key <- paste(as.character(expression$Cancer),
                                 as.character(expression$sample_id), sep = "\r")
  if (anyDuplicated(expression_sample_key)) {
    stop("expression contains duplicate cancer/sample identifiers.")
  }
  exact_index <- match(assay_sample_key, expression_sample_key)

  assay_patient_key <- paste(as.character(assay_metadata$Cancer),
                             as.character(assay_metadata$patient_id), sep = "\r")
  expression_patient_key <- paste(as.character(expression$Cancer),
                                  as.character(expression$patient_id), sep = "\r")
  patient_index <- match(assay_patient_key, expression_patient_key)
  nonexact_patient <- is.na(exact_index) & !is.na(patient_index)
  same_code <- rep(FALSE, length(exact_index))
  same_code[nonexact_patient] <- tcga_sample_code(assay_metadata$sample_id[nonexact_patient]) ==
    tcga_sample_code(expression$sample_id[patient_index[nonexact_patient]])
  list(
    index = exact_index,
    audit = list(
      assay_selected_samples = as.integer(nrow(assay_metadata)),
      expression_selected_samples = as.integer(nrow(expression)),
      exact_sample_matches = as.integer(sum(!is.na(exact_index))),
      excluded_same_code_matches = as.integer(sum(nonexact_patient & same_code)),
      excluded_patient_only_matches = as.integer(sum(nonexact_patient & !same_code)),
      unmatched_patients = as.integer(sum(is.na(exact_index) & is.na(patient_index)))
    )
  )
}

compute_cnv_expression_statistics <- function(cnv_object, patient_expression, genes) {
  pancancer_validate_cnv_object(cnv_object)
  stopifnot(is.data.frame(patient_expression))
  expression <- pancancer_cnv_expression_patients(patient_expression)
  exact_match <- pancancer_exact_sample_match(cnv_object$sample_metadata, expression)
  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  cancers <- sort(unique(as.character(cnv_object$sample_metadata$Cancer)))
  cancers <- cancers[!is.na(cancers) & nzchar(cancers)]
  rows <- lapply(genes, function(gene) lapply(cancers, function(cancer) {
    empty <- function(status, reason) pancancer_result_table(
      cancer = cancer, gene = gene, matched_n = 0L, focal_loss_n = 0L, neutral_n = 0L, focal_gain_n = 0L,
      observed_state_n = 0L, kruskal_statistic = NA_real_, kruskal_p_value = NA_real_,
      spearman_rho = NA_real_, spearman_p_value = NA_real_, analysis_status = status, reason = reason
    )
    if (!gene %in% rownames(cnv_object$matrix)) return(empty("unavailable", "missing_cnv_gene"))
    if (!gene %in% names(expression) || !is.numeric(expression[[gene]])) {
      return(empty("unavailable", "missing_or_non_numeric_expression_gene"))
    }
    cnv_columns <- which(as.character(cnv_object$sample_metadata$Cancer) == cancer)
    expr_cohort <- expression[as.character(expression$Cancer) == cancer, , drop = FALSE]
    expr_index <- exact_match$index[cnv_columns]
    included <- !is.na(expr_index)
    cnv_values <- cnv_object$matrix[gene, cnv_columns[included]]
    expression_values <- as.numeric(expression[[gene]][expr_index[included]])
    finite <- is.finite(expression_values)
    cnv_values <- cnv_values[finite]
    expression_values <- expression_values[finite]
    counts <- c(loss_n = sum(cnv_values == -1L), neutral_n = sum(cnv_values == 0L), gain_n = sum(cnv_values == 1L))
    observed_state_n <- sum(counts > 0L)
    status <- "ok"
    reason <- NA_character_
    kruskal_statistic <- kruskal_p_value <- spearman_rho <- spearman_p_value <- NA_real_
    if (!length(cnv_values)) {
      status <- "insufficient"
      reason <- "no_matched_expression_and_cnv_patients"
    } else if (observed_state_n < 2L) {
      status <- "insufficient"
      reason <- "invariant_cnv_state"
    } else if (any(counts[counts > 0L] < 5L)) {
      status <- "insufficient"
      reason <- "cnv_state_group_smaller_than_five"
    } else if (length(unique(expression_values)) < 2L) {
      status <- "insufficient"
      reason <- "constant_expression"
    } else {
      kruskal <- tryCatch(
        suppressWarnings(stats::kruskal.test(expression_values ~ factor(cnv_values))), error = identity
      )
      spearman <- tryCatch(
        suppressWarnings(stats::cor.test(cnv_values, expression_values, method = "spearman", exact = FALSE)), error = identity
      )
      if (inherits(kruskal, "error") || inherits(spearman, "error")) {
        status <- "error"
        errors <- c(
          if (inherits(kruskal, "error")) paste0("kruskal_error: ", conditionMessage(kruskal)),
          if (inherits(spearman, "error")) paste0("spearman_error: ", conditionMessage(spearman))
        )
        reason <- paste(errors, collapse = "; ")
      } else {
        kruskal_statistic <- unname(kruskal$statistic)
        kruskal_p_value <- unname(kruskal$p.value)
        spearman_rho <- unname(spearman$estimate)
        spearman_p_value <- unname(spearman$p.value)
        if (!all(is.finite(c(kruskal_statistic, kruskal_p_value, spearman_rho, spearman_p_value)))) {
          status <- "insufficient"
          reason <- "non_finite_cnv_test_result"
          kruskal_statistic <- kruskal_p_value <- spearman_rho <- spearman_p_value <- NA_real_
        }
      }
    }
    pancancer_result_table(
      cancer = cancer, gene = gene, matched_n = as.integer(length(cnv_values)),
      focal_loss_n = as.integer(counts[["loss_n"]]), neutral_n = as.integer(counts[["neutral_n"]]), focal_gain_n = as.integer(counts[["gain_n"]]),
      observed_state_n = as.integer(observed_state_n), kruskal_statistic = kruskal_statistic,
      kruskal_p_value = kruskal_p_value, spearman_rho = spearman_rho,
      spearman_p_value = spearman_p_value, analysis_status = status, reason = reason
    )
  }))
  result <- data.table::rbindlist(unlist(rows, recursive = FALSE), use.names = TRUE, fill = TRUE)
  result <- pancancer_adjust_bh(result, "kruskal_p_value", output_column = "kruskal_p_adjusted")
  result <- pancancer_adjust_bh(result, "spearman_p_value", output_column = "spearman_p_adjusted")
  attr(result, "match_audit") <- exact_match$audit
  result
}

## Somatic mutation preparation and association -----------------------------

assert_mutation_source_contract <- function(mutation, expected_unique_samples) {
  pancancer_require_columns(mutation, "Sample_ID", "assert_mutation_source_contract")
  expected_unique_samples <- as.integer(expected_unique_samples)
  if (length(expected_unique_samples) != 1L || is.na(expected_unique_samples) ||
      expected_unique_samples < 1L) {
    stop("expected_unique_samples must be one positive integer.")
  }
  raw_sample_ids <- unique(as.character(mutation$Sample_ID))
  if (anyNA(raw_sample_ids) || any(!nzchar(raw_sample_ids))) {
    stop("Mutation source contract forbids missing or empty Sample_ID values.")
  }
  canonical <- sub("\\.[0-9]+$", "", raw_sample_ids)
  validate_tcga_sample_ids(canonical, "mutation source Sample_ID values")
  observed <- length(raw_sample_ids)
  if (observed != expected_unique_samples) {
    stop(sprintf(
      "Mutation source contract expected %d unique samples but observed %d.",
      expected_unique_samples, observed
    ))
  }
  list(
    contract = "authoritative event file has >=1 raw row per profiled sample",
    expected_unique_samples = expected_unique_samples,
    observed_unique_samples = as.integer(observed),
    reconciled = TRUE
  )
}

prepare_mutation_slc <- function(mutation, gene_catalogue, phenotype,
                                 profiled_sample_ids = NULL) {
  stopifnot(is.data.frame(mutation), is.data.frame(gene_catalogue), is.data.frame(phenotype))
  pancancer_require_columns(mutation, c("Sample_ID", "gene", "effect", "filter"), "prepare_mutation_slc")
  pancancer_require_columns(gene_catalogue, "Gene", "prepare_mutation_slc")
  pancancer_require_columns(
    phenotype, c("sample", "project.project_id", "samples.sample_type"), "prepare_mutation_slc"
  )

  catalogue_genes <- as.character(gene_catalogue$Gene)
  catalogue_genes <- catalogue_genes[!is.na(catalogue_genes) & nzchar(catalogue_genes)]
  if (anyDuplicated(catalogue_genes)) {
    stop("gene_catalogue has duplicate gene symbols.")
  }
  phenotype_samples <- as.character(phenotype$sample)
  if (anyNA(phenotype_samples) || any(!nzchar(phenotype_samples))) {
    stop("phenotype sample IDs must be non-missing and non-empty.")
  }
  validate_tcga_sample_ids(phenotype_samples, "phenotype sample IDs")
  if (anyDuplicated(phenotype_samples)) stop("phenotype contains duplicate sample IDs.")

  ## The assayed denominator is deliberately constructed from raw rows before
  ## the PASS filter: patients with only rejected calls remain profiled WT.
  raw_sample_ids <- unique(as.character(mutation$Sample_ID))
  raw_sample_ids <- raw_sample_ids[!is.na(raw_sample_ids) & nzchar(raw_sample_ids)]
  canonical_raw_sample_ids <- sub("\\.[0-9]+$", "", raw_sample_ids)
  validate_tcga_sample_ids(canonical_raw_sample_ids, "mutation Sample_ID values")
  if (is.null(profiled_sample_ids)) {
    profiled_sample_ids <- raw_sample_ids
  } else {
    profiled_sample_ids <- unique(as.character(profiled_sample_ids))
    if (anyNA(profiled_sample_ids) || any(!nzchar(profiled_sample_ids))) {
      stop("profiled_sample_ids must be non-missing and non-empty.")
    }
    canonical_profiled <- sub("\\.[0-9]+$", "", profiled_sample_ids)
    validate_tcga_sample_ids(canonical_profiled, "profiled mutation sample IDs")
    if (any(!canonical_raw_sample_ids %in% canonical_profiled)) {
      stop("profiled_sample_ids must include every sample represented by raw mutation rows.")
    }
  }
  canonical_sample_ids <- sub("\\.[0-9]+$", "", profiled_sample_ids)
  phenotype_index <- match(canonical_sample_ids, phenotype_samples)
  cancer <- rep(NA_character_, length(profiled_sample_ids))
  type <- rep(NA_character_, length(profiled_sample_ids))
  matched <- !is.na(phenotype_index)
  cancer[matched] <- sub(
    "^TCGA-", "", as.character(phenotype[["project.project_id"]][phenotype_index[matched]])
  )
  type[matched] <- pancancer_cnv_phenotype_type(
    phenotype[["samples.sample_type"]][phenotype_index[matched]]
  )
  raw_universe <- data.frame(
    source_sample_id = profiled_sample_ids, sample_id = canonical_sample_ids,
    patient_id = tcga_patient_id(canonical_sample_ids), Cancer = cancer, Type = type,
    stringsAsFactors = FALSE
  )
  universe <- select_patient_tumor(raw_universe)
  selection_audit <- attr(universe, "selection_audit")
  rownames(universe) <- NULL

  pass_rows <- which(as.character(mutation$filter) == "PASS")
  pass_genes <- as.character(mutation$gene[pass_rows])
  pass_sample_ids <- as.character(mutation$Sample_ID[pass_rows])
  selected_index <- match(pass_sample_ids, as.character(universe$source_sample_id))
  event_rows <- pass_rows[
    !is.na(selected_index) & pass_genes %in% catalogue_genes
  ]
  selected_index <- selected_index[!is.na(selected_index) & pass_genes %in% catalogue_genes]
  events <- mutation[event_rows, , drop = FALSE]
  events$source_sample_id <- as.character(universe$source_sample_id[selected_index])
  events$sample_id <- as.character(universe$sample_id[selected_index])
  events$patient_id <- as.character(universe$patient_id[selected_index])
  events$Cancer <- as.character(universe$Cancer[selected_index])
  events$Type <- as.character(universe$Type[selected_index])
  events$mutation_type <- classify_mutation_effect(events$effect)
  events$protein_altering <- is_protein_altering(events$effect)
  rownames(events) <- NULL

  list(
    events = events,
    universe = universe,
    audit = list(
      raw_unique_samples = as.integer(length(raw_sample_ids)),
      profiled_roster_unique_samples = as.integer(length(profiled_sample_ids)),
      zero_raw_call_samples = as.integer(sum(!canonical_sample_ids %in% canonical_raw_sample_ids)),
      phenotype_matched_samples = as.integer(sum(!is.na(phenotype_index))),
      tumor_samples = as.integer(selection_audit$tumor_rows),
      patients_selected = as.integer(selection_audit$patients_selected),
      duplicate_tumor_samples = as.integer(selection_audit$duplicate_tumor_rows),
      phenotype_unmatched_samples = as.integer(sum(is.na(phenotype_index))),
      pass_rows = as.integer(length(pass_rows)),
      selected_pass_events = as.integer(nrow(events)),
      curated_genes = unname(catalogue_genes)
    )
  )
}

pancancer_validate_mutation_object <- function(mutation_object) {
  if (!is.list(mutation_object) || !all(c("events", "universe", "audit") %in% names(mutation_object))) {
    stop("mutation_object must contain events, universe, and audit.")
  }
  if (!is.data.frame(mutation_object$events) || !is.data.frame(mutation_object$universe)) {
    stop("mutation_object events and universe must be data frames.")
  }
  pancancer_require_columns(
    mutation_object$universe, c("source_sample_id", "sample_id", "patient_id", "Cancer", "Type"),
    "mutation_object$universe"
  )
  pancancer_require_columns(
    mutation_object$events,
    c("gene", "filter", "effect", "patient_id", "Cancer", "mutation_type", "protein_altering"),
    "mutation_object$events"
  )
  if (anyDuplicated(as.character(mutation_object$universe$patient_id))) {
    stop("mutation_object universe must have one selected tumor sample per patient.")
  }
  if (any(as.character(mutation_object$events$filter) != "PASS")) {
    stop("mutation_object events must contain only exact PASS calls.")
  }
  invisible(mutation_object)
}

compute_mutation_frequency <- function(mutation_object, genes) {
  pancancer_validate_mutation_object(mutation_object)
  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  cancers <- sort(unique(as.character(mutation_object$universe$Cancer)))
  cancers <- cancers[!is.na(cancers) & nzchar(cancers)]
  rows <- lapply(genes, function(gene) lapply(cancers, function(cancer) {
    universe_patients <- as.character(mutation_object$universe$patient_id[
      as.character(mutation_object$universe$Cancer) == cancer
    ])
    event_patients <- unique(as.character(mutation_object$events$patient_id[
      as.character(mutation_object$events$Cancer) == cancer &
        as.character(mutation_object$events$gene) == gene &
        !is.na(mutation_object$events$protein_altering) &
        mutation_object$events$protein_altering
    ]))
    mutated_n <- sum(universe_patients %in% event_patients)
    profiled_n <- length(universe_patients)
    pancancer_result_table(
      cancer = cancer, gene = gene, profiled_n = as.integer(profiled_n),
      mutated_n = as.integer(mutated_n),
      mutated_pct = if (profiled_n) 100 * mutated_n / profiled_n else NA_real_
    )
  }))
  data.table::rbindlist(unlist(rows, recursive = FALSE), use.names = TRUE, fill = TRUE)
}

compute_mutation_type_counts <- function(mutation_object) {
  pancancer_validate_mutation_object(mutation_object)
  events <- mutation_object$events
  if (!nrow(events)) {
    return(data.table::data.table(
      cancer = character(), gene = character(), mutation_type = character(), event_n = integer()
    ))
  }
  counts <- as.data.frame(table(
    cancer = as.character(events$Cancer), gene = as.character(events$gene),
    mutation_type = as.character(events$mutation_type)
  ), stringsAsFactors = FALSE)
  counts <- counts[counts$Freq > 0L, , drop = FALSE]
  data.table::as.data.table(data.frame(
    cancer = counts$cancer, gene = counts$gene, mutation_type = counts$mutation_type,
    event_n = as.integer(counts$Freq), stringsAsFactors = FALSE
  ))
}

compute_mutation_expression_statistics <- function(mutation_object, patient_expression, genes) {
  pancancer_validate_mutation_object(mutation_object)
  stopifnot(is.data.frame(patient_expression))
  expression <- pancancer_cnv_expression_patients(patient_expression)
  exact_match <- pancancer_exact_sample_match(mutation_object$universe, expression)
  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  cancers <- sort(unique(as.character(mutation_object$universe$Cancer)))
  cancers <- cancers[!is.na(cancers) & nzchar(cancers)]
  rows <- lapply(genes, function(gene) lapply(cancers, function(cancer) {
    empty <- function(status, reason) pancancer_result_table(
      cancer = cancer, gene = gene, matched_n = 0L, mutant_n = 0L, wt_n = 0L,
      wilcoxon_statistic = NA_real_, wilcoxon_p_value = NA_real_,
      analysis_status = status, reason = reason
    )
    if (!gene %in% names(expression) || !is.numeric(expression[[gene]])) {
      return(empty("unavailable", "missing_or_non_numeric_expression_gene"))
    }
    universe_rows <- which(as.character(mutation_object$universe$Cancer) == cancer)
    universe_patients <- as.character(mutation_object$universe$patient_id[universe_rows])
    expression_index <- exact_match$index[universe_rows]
    included <- !is.na(expression_index)
    patient_ids <- universe_patients[included]
    expression_values <- as.numeric(expression[[gene]][expression_index[included]])
    finite <- is.finite(expression_values)
    patient_ids <- patient_ids[finite]
    expression_values <- expression_values[finite]
    mutant_patients <- unique(as.character(mutation_object$events$patient_id[
      as.character(mutation_object$events$Cancer) == cancer &
        as.character(mutation_object$events$gene) == gene &
        !is.na(mutation_object$events$protein_altering) & mutation_object$events$protein_altering
    ]))
    group <- ifelse(patient_ids %in% mutant_patients, "Mutant", "WT")
    mutant_n <- sum(group == "Mutant")
    wt_n <- sum(group == "WT")
    status <- "ok"
    reason <- NA_character_
    wilcoxon_statistic <- wilcoxon_p_value <- NA_real_
    if (!length(expression_values)) {
      status <- "insufficient"
      reason <- "no_matched_expression_and_mutation_patients"
    } else if (mutant_n < 5L || wt_n < 5L) {
      status <- "insufficient"
      reason <- "mutant_or_wt_group_smaller_than_five"
    } else {
      wilcoxon <- tryCatch(
        suppressWarnings(stats::wilcox.test(expression_values ~ factor(group), alternative = "two.sided")),
        error = identity
      )
      if (inherits(wilcoxon, "error") || !is.finite(unname(wilcoxon$p.value))) {
        status <- if (inherits(wilcoxon, "error")) "error" else "insufficient"
        reason <- if (inherits(wilcoxon, "error")) {
          paste0("wilcoxon_error: ", conditionMessage(wilcoxon))
        } else {
          "non_finite_wilcoxon_result"
        }
      } else {
        wilcoxon_statistic <- unname(wilcoxon$statistic)
        wilcoxon_p_value <- unname(wilcoxon$p.value)
      }
    }
    pancancer_result_table(
      cancer = cancer, gene = gene, matched_n = as.integer(length(expression_values)),
      mutant_n = as.integer(mutant_n), wt_n = as.integer(wt_n),
      wilcoxon_statistic = wilcoxon_statistic, wilcoxon_p_value = wilcoxon_p_value,
      analysis_status = status, reason = reason
    )
  }))
  result <- data.table::rbindlist(unlist(rows, recursive = FALSE), use.names = TRUE, fill = TRUE)
  result <- pancancer_adjust_bh(result, "wilcoxon_p_value", output_column = "wilcoxon_p_adjusted")
  attr(result, "match_audit") <- exact_match$audit
  result
}

## Statistical result tables -------------------------------------------------

pancancer_result_table <- function(...) {
  if (!requireNamespace("data.table", quietly = TRUE)) {
    stop("The data.table package is required for statistical result tables.")
  }
  data.table::as.data.table(list(...))
}

pancancer_require_columns <- function(data, columns, function_name) {
  stopifnot(is.data.frame(data))
  missing <- setdiff(columns, names(data))
  if (length(missing)) {
    stop(sprintf("%s requires column(s): %s.", function_name, paste(missing, collapse = ", ")))
  }
}

pancancer_cancers <- function(data) {
  cancers <- unique(as.character(data$Cancer))
  sort(cancers[!is.na(cancers) & nzchar(cancers)])
}

pancancer_is_tumor <- function(x) {
  !is.na(x) & toupper(trimws(as.character(x))) == "TUMOR"
}

pancancer_is_normal <- function(x) {
  !is.na(x) & toupper(trimws(as.character(x))) == "NORMAL"
}

pancancer_adjust_bh <- function(result, p_column, by_columns = "gene", output_column) {
  result <- data.table::as.data.table(result)
  result[, (output_column) := NA_real_]
  if (!nrow(result)) {
    return(result)
  }
  result[, (output_column) := {
    values <- get(p_column)
    adjusted <- rep(NA_real_, .N)
    valid <- is.finite(values)
    if (any(valid)) {
      adjusted[valid] <- stats::p.adjust(values[valid], method = "BH")
    }
    adjusted
  }, by = by_columns]
  result
}

pancancer_add_probability_metadata <- function(result, p_column, underflow_column,
                                                log_column) {
  result <- data.table::as.data.table(result)
  values <- result[[p_column]]
  invalid <- !is.na(values) & (!is.finite(values) | values < 0 | values > 1)
  if (any(invalid)) stop(sprintf("%s contains invalid probabilities.", p_column))
  underflow <- !is.na(values) & values == 0
  bounded <- values
  bounded[underflow] <- .Machine$double.xmin
  result[, (p_column) := bounded]
  result[, (underflow_column) := underflow]
  result[, (log_column) := ifelse(is.na(bounded), NA_real_, -log10(bounded))]
  result
}

build_tumor_normal_availability <- function(data) {
  pancancer_require_columns(data, c("Cancer", "Type"), "build_tumor_normal_availability")
  cancers <- pancancer_cancers(data)
  rows <- lapply(cancers, function(cancer) {
    cohort <- data[as.character(data$Cancer) == cancer, , drop = FALSE]
    tumor_n <- sum(pancancer_is_tumor(cohort$Type))
    normal_n <- sum(pancancer_is_normal(cohort$Type))
    enabled <- tumor_n > 0L && normal_n > 0L
    reason <- if (enabled) {
      NA_character_
    } else if (tumor_n == 0L && normal_n == 0L) {
      "missing_tumor_and_normal_samples"
    } else if (tumor_n == 0L) {
      "missing_tumor_samples"
    } else {
      "missing_normal_samples"
    }
    pancancer_result_table(
      cancer = cancer, tumor_n = as.integer(tumor_n), normal_n = as.integer(normal_n),
      diy_enabled = enabled, low_normal_n = normal_n > 0L && normal_n < 5L,
      analysis_status = if (enabled) "ok" else "insufficient", reason = reason
    )
  })
  data.table::rbindlist(rows, use.names = TRUE, fill = TRUE)
}

compute_differential_statistics <- function(data, genes) {
  pancancer_require_columns(data, c("Cancer", "Type"), "compute_differential_statistics")
  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  cancers <- pancancer_cancers(data)
  rows <- lapply(genes, function(gene) lapply(cancers, function(cancer) {
    cohort <- data[as.character(data$Cancer) == cancer, , drop = FALSE]
    if (!gene %in% names(data) || !is.numeric(data[[gene]])) {
      return(pancancer_result_table(
        cancer = cancer, gene = gene, tumor_n = 0L, normal_n = 0L,
        tumor_mean = NA_real_, normal_mean = NA_real_, tumor_median = NA_real_, normal_median = NA_real_,
        wilcoxon_statistic = NA_real_, p_value = NA_real_, analysis_status = "unavailable",
        reason = "missing_or_non_numeric_gene_column"
      ))
    }
    values <- cohort[[gene]]
    tumor_values <- values[pancancer_is_tumor(cohort$Type) & is.finite(values)]
    normal_values <- values[pancancer_is_normal(cohort$Type) & is.finite(values)]
    tumor_n <- length(tumor_values)
    normal_n <- length(normal_values)
    status <- "ok"
    reason <- NA_character_
    statistic <- NA_real_
    p_value <- NA_real_
    if (!tumor_n || !normal_n) {
      status <- "insufficient"
      reason <- if (!tumor_n && !normal_n) "missing_tumor_and_normal_expression" else if (!tumor_n) "missing_tumor_expression" else "missing_normal_expression"
    } else if (length(unique(c(tumor_values, normal_values))) < 2L) {
      status <- "insufficient"
      reason <- "constant_expression"
    } else {
      tested <- tryCatch(stats::wilcox.test(tumor_values, normal_values, alternative = "two.sided", exact = FALSE), error = identity)
      if (inherits(tested, "error")) {
        status <- "error"
        reason <- paste0("wilcoxon_error: ", conditionMessage(tested))
      } else {
        statistic <- unname(tested$statistic)
        p_value <- unname(tested$p.value)
      }
    }
    pancancer_result_table(
      cancer = cancer, gene = gene, tumor_n = as.integer(tumor_n), normal_n = as.integer(normal_n),
      tumor_mean = mean(tumor_values), normal_mean = mean(normal_values),
      tumor_median = stats::median(tumor_values), normal_median = stats::median(normal_values),
      wilcoxon_statistic = statistic, p_value = p_value, analysis_status = status, reason = reason
    )
  }))
  result <- data.table::rbindlist(unlist(rows, recursive = FALSE), use.names = TRUE, fill = TRUE)
  result <- pancancer_add_probability_metadata(
    result, "p_value", "p_value_underflow", "neg_log10_p_value"
  )
  result <- pancancer_adjust_bh(result, "p_value", output_column = "p_adjusted")
  result <- pancancer_add_probability_metadata(
    result, "p_adjusted", "p_adjusted_underflow", "neg_log10_p_adjusted"
  )
  data.table::setcolorder(result, c(
    "cancer", "gene", "tumor_n", "normal_n", "tumor_mean", "normal_mean",
    "tumor_median", "normal_median", "wilcoxon_statistic", "p_value",
    "p_value_underflow", "neg_log10_p_value", "analysis_status", "reason",
    "p_adjusted", "p_adjusted_underflow", "neg_log10_p_adjusted"
  ))
  result
}

build_stage_counts <- function(data) {
  pancancer_require_columns(data, c("Cancer", "Type", "stage"), "build_stage_counts")
  stages <- c("Stage I", "Stage II", "Stage III", "Stage IV")
  cancers <- pancancer_cancers(data)
  rows <- lapply(cancers, function(cancer) {
    cohort <- data[as.character(data$Cancer) == cancer & pancancer_is_tumor(data$Type), , drop = FALSE]
    normalized <- normalize_stage(cohort$stage)
    observed_n <- length(unique(normalized[!is.na(normalized)]))
    status <- if (observed_n >= 2L) "ok" else "insufficient"
    reason <- if (observed_n >= 2L) NA_character_ else "fewer_than_two_observed_stages"
    data.table::rbindlist(lapply(stages, function(stage) pancancer_result_table(
      cancer = cancer, stage = stage, n_samples = as.integer(sum(normalized == stage, na.rm = TRUE)),
      observed_stage_n = as.integer(observed_n), analysis_status = status, reason = reason
    )))
  })
  data.table::rbindlist(rows, use.names = TRUE, fill = TRUE)
}

compute_stage_statistics <- function(data, genes) {
  pancancer_require_columns(data, c("Cancer", "Type", "stage"), "compute_stage_statistics")
  stages <- c("Stage I", "Stage II", "Stage III", "Stage IV")
  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  cancers <- pancancer_cancers(data)
  rows <- lapply(genes, function(gene) lapply(cancers, function(cancer) {
    cohort <- data[as.character(data$Cancer) == cancer & pancancer_is_tumor(data$Type), , drop = FALSE]
    empty_counts <- setNames(rep(0L, length(stages)), stages)
    if (!gene %in% names(data) || !is.numeric(data[[gene]])) {
      return(pancancer_result_table(
        cancer = cancer, gene = gene, n_stage_i = empty_counts[["Stage I"]], n_stage_ii = empty_counts[["Stage II"]],
        n_stage_iii = empty_counts[["Stage III"]], n_stage_iv = empty_counts[["Stage IV"]], observed_stage_n = 0L,
        stage_i_mean = NA_real_, stage_ii_mean = NA_real_, stage_iii_mean = NA_real_, stage_iv_mean = NA_real_,
        stage_i_median = NA_real_, stage_ii_median = NA_real_, stage_iii_median = NA_real_, stage_iv_median = NA_real_,
        anova_f_statistic = NA_real_, anova_p_value = NA_real_, kruskal_statistic = NA_real_, kruskal_p_value = NA_real_,
        analysis_status = "unavailable", reason = "missing_or_non_numeric_gene_column"
      ))
    }
    cohort_stage <- normalize_stage(cohort$stage)
    values <- cohort[[gene]]
    included <- !is.na(cohort_stage) & is.finite(values)
    cohort_stage <- cohort_stage[included]
    values <- values[included]
    counts <- setNames(vapply(stages, function(stage) sum(cohort_stage == stage), integer(1)), stages)
    stage_means <- setNames(vapply(stages, function(stage) {
      stage_values <- values[cohort_stage == stage]
      if (length(stage_values)) mean(stage_values) else NA_real_
    }, numeric(1)), stages)
    stage_medians <- setNames(vapply(stages, function(stage) {
      stage_values <- values[cohort_stage == stage]
      if (length(stage_values)) stats::median(stage_values) else NA_real_
    }, numeric(1)), stages)
    observed_n <- sum(counts > 0L)
    status <- "ok"
    reason <- NA_character_
    anova_f <- anova_p <- kruskal_statistic <- kruskal_p <- NA_real_
    if (observed_n < 2L) {
      status <- "insufficient"
      reason <- "fewer_than_two_observed_stages"
    } else if (length(unique(values)) < 2L) {
      status <- "insufficient"
      reason <- "constant_expression"
    } else {
      model_data <- data.frame(expression = values, stage = factor(cohort_stage, levels = stages))
      anova_result <- tryCatch(stats::aov(expression ~ stage, data = model_data), error = identity)
      kruskal_result <- tryCatch(stats::kruskal.test(expression ~ stage, data = model_data), error = identity)
      if (inherits(anova_result, "error") || inherits(kruskal_result, "error")) {
        status <- "error"
        errors <- c(if (inherits(anova_result, "error")) paste0("anova_error: ", conditionMessage(anova_result)), if (inherits(kruskal_result, "error")) paste0("kruskal_error: ", conditionMessage(kruskal_result)))
        reason <- paste(errors, collapse = "; ")
      } else {
        anova_summary <- summary(anova_result)[[1]]
        anova_f <- unname(anova_summary["stage", "F value"])
        anova_p <- unname(anova_summary["stage", "Pr(>F)"])
        kruskal_statistic <- unname(kruskal_result$statistic)
        kruskal_p <- unname(kruskal_result$p.value)
        if (!is.finite(anova_f) || !is.finite(anova_p) || !is.finite(kruskal_statistic) || !is.finite(kruskal_p)) {
          status <- "insufficient"
          reason <- "non_finite_stage_test_result"
          anova_f <- anova_p <- kruskal_statistic <- kruskal_p <- NA_real_
        }
      }
    }
    pancancer_result_table(
      cancer = cancer, gene = gene, n_stage_i = as.integer(counts[["Stage I"]]), n_stage_ii = as.integer(counts[["Stage II"]]),
      n_stage_iii = as.integer(counts[["Stage III"]]), n_stage_iv = as.integer(counts[["Stage IV"]]),
      stage_i_mean = stage_means[["Stage I"]], stage_ii_mean = stage_means[["Stage II"]],
      stage_iii_mean = stage_means[["Stage III"]], stage_iv_mean = stage_means[["Stage IV"]],
      stage_i_median = stage_medians[["Stage I"]], stage_ii_median = stage_medians[["Stage II"]],
      stage_iii_median = stage_medians[["Stage III"]], stage_iv_median = stage_medians[["Stage IV"]],
      observed_stage_n = as.integer(observed_n), anova_f_statistic = anova_f, anova_p_value = anova_p,
      kruskal_statistic = kruskal_statistic, kruskal_p_value = kruskal_p, analysis_status = status, reason = reason
    )
  }))
  result <- data.table::rbindlist(unlist(rows, recursive = FALSE), use.names = TRUE, fill = TRUE)
  result <- pancancer_adjust_bh(result, "anova_p_value", output_column = "anova_p_adjusted")
  pancancer_adjust_bh(result, "kruskal_p_value", output_column = "kruskal_p_adjusted")
}

pancancer_selected_survival_data <- function(data, cancer, gene) {
  required <- c("Cancer", "Type", "patient_id", "status", "time", gene)
  pancancer_require_columns(data, required, "survival analysis")
  if (!"sample_id" %in% names(data) && !"ID" %in% names(data)) {
    stop("survival analysis requires a sample_id or ID column.")
  }
  cohort <- data[as.character(data$Cancer) == cancer & pancancer_is_tumor(data$Type), , drop = FALSE]
  selected <- select_patient_tumor(cohort)
  expression <- selected[[gene]]
  status <- selected$status
  time <- selected$time
  included <- is.finite(expression) & is.finite(status) & status %in% c(0, 1) & is.finite(time) & time > 0
  selected <- selected[included, , drop = FALSE]
  selected$expression <- as.numeric(expression[included])
  selected$status <- as.numeric(status[included])
  selected$time_months <- if ("time_months" %in% names(selected)) as.numeric(selected$time_months) else as.numeric(time[included]) / 30
  selected
}

build_survival_availability <- function(data) {
  pancancer_require_columns(data, c("Cancer", "Type", "patient_id", "status", "time"), "build_survival_availability")
  if (!"sample_id" %in% names(data) && !"ID" %in% names(data)) {
    stop("build_survival_availability requires a sample_id or ID column.")
  }
  rows <- lapply(pancancer_cancers(data), function(cancer) {
    cohort <- data[as.character(data$Cancer) == cancer & pancancer_is_tumor(data$Type), , drop = FALSE]
    selected <- select_patient_tumor(cohort)
    eligible <- is.finite(selected$status) & selected$status %in% c(0, 1) & is.finite(selected$time) & selected$time > 0
    n <- sum(eligible)
    pancancer_result_table(
      cancer = cancer, tumor_patient_n = as.integer(nrow(selected)), survival_eligible_n = as.integer(n),
      event_n = as.integer(sum(selected$status[eligible] == 1)), analysis_status = if (n > 0L) "ok" else "insufficient",
      reason = if (n > 0L) NA_character_ else "no_survival_eligible_patients"
    )
  })
  data.table::rbindlist(rows, use.names = TRUE, fill = TRUE)
}

compute_survival_one <- function(data, gene, cancer, method = c("Median", "Quartile", "Custom"), low_percentile = NULL, high_percentile = NULL) {
  method <- match.arg(method)
  gene <- as.character(gene)[1L]
  cancer <- as.character(cancer)[1L]
  reported_low_percentile <- if (method == "Quartile") 25 else if (method == "Custom") as.numeric(low_percentile) else NA_real_
  reported_high_percentile <- if (method == "Quartile") 75 else if (method == "Custom") as.numeric(high_percentile) else NA_real_
  if (!gene %in% names(data) || !is.numeric(data[[gene]])) {
    return(pancancer_result_table(cancer = cancer, gene = gene, method = method, eligible_n = 0L, low_n = 0L, high_n = 0L,
      low_event_n = 0L, high_event_n = 0L, low_median_followup_months = NA_real_, high_median_followup_months = NA_real_,
      logrank_statistic = NA_real_, logrank_p_value = NA_real_, low_percentile = reported_low_percentile,
      high_percentile = reported_high_percentile, analysis_status = "unavailable", reason = "missing_or_non_numeric_gene_column"))
  }
  selected <- pancancer_selected_survival_data(data, cancer, gene)
  eligible_n <- nrow(selected)
  status <- "ok"
  reason <- NA_character_
  statistic <- p_value <- NA_real_
  grouped <- assign_survival_groups(selected[, c("sample_id", "expression"), drop = FALSE], method, low_percentile, high_percentile)
  grouped <- merge(grouped[, c("sample_id", "group"), drop = FALSE], selected[, c("sample_id", "status", "time_months", "expression"), drop = FALSE], by = "sample_id", all.x = TRUE, sort = FALSE)
  low <- grouped[!is.na(grouped$group) & grouped$group == "Low", , drop = FALSE]
  high <- grouped[!is.na(grouped$group) & grouped$group == "High", , drop = FALSE]
  if (!eligible_n) {
    status <- "insufficient"
    reason <- "no_survival_eligible_patients"
  } else if (length(unique(selected$expression)) < 2L) {
    status <- "insufficient"
    reason <- "constant_expression"
  } else if (!nrow(low) || !nrow(high)) {
    status <- "insufficient"
    reason <- if (all(is.na(grouped$group))) "cutoffs_not_separable_due_to_ties" else "missing_survival_group"
  } else if (!any(c(low$status, high$status) == 1)) {
    status <- "insufficient"
    reason <- "no_observed_events"
  } else {
    model_data <- grouped[!is.na(grouped$group), c("time_months", "status", "group"), drop = FALSE]
    tested <- tryCatch(survival::survdiff(survival::Surv(time_months, status) ~ group, data = model_data), error = identity)
    if (inherits(tested, "error")) {
      status <- "error"
      reason <- paste0("logrank_error: ", conditionMessage(tested))
    } else if (!is.finite(tested$chisq)) {
      status <- "insufficient"
      reason <- "non_finite_logrank_result"
    } else {
      statistic <- unname(tested$chisq)
      p_value <- stats::pchisq(statistic, df = length(tested$n) - 1L, lower.tail = FALSE)
      if (!is.finite(p_value) || p_value < 0 || p_value > 1) {
        status <- "insufficient"
        reason <- "non_finite_logrank_result"
        statistic <- p_value <- NA_real_
      }
    }
  }
  pancancer_result_table(
    cancer = cancer, gene = gene, method = method, eligible_n = as.integer(eligible_n),
    low_n = as.integer(nrow(low)), high_n = as.integer(nrow(high)),
    low_event_n = as.integer(sum(low$status == 1)), high_event_n = as.integer(sum(high$status == 1)),
    low_median_followup_months = if (nrow(low)) reverse_km_median_followup(low$time_months, low$status) else NA_real_,
    high_median_followup_months = if (nrow(high)) reverse_km_median_followup(high$time_months, high$status) else NA_real_,
    logrank_statistic = statistic, logrank_p_value = p_value, low_percentile = reported_low_percentile,
    high_percentile = reported_high_percentile, analysis_status = status, reason = reason
  )
}

compute_survival_statistics <- function(data, genes, methods = c("Median", "Quartile")) {
  pancancer_require_columns(data, c("Cancer", "Type", "patient_id", "status", "time"), "compute_survival_statistics")
  genes <- unique(as.character(genes))
  genes <- genes[!is.na(genes) & nzchar(genes)]
  methods <- as.character(methods)
  supported_methods <- c("Median", "Quartile", "Custom")
  unsupported_methods <- unique(methods[is.na(methods) | !(methods %in% supported_methods)])
  if (length(unsupported_methods)) {
    stop(sprintf(
      "Unsupported survival method(s): %s. Supported methods are: %s.",
      paste(ifelse(is.na(unsupported_methods), "<NA>", unsupported_methods), collapse = ", "),
      paste(supported_methods, collapse = ", ")
    ))
  }
  if (!length(methods)) {
    stop("methods must include Median, Quartile, or Custom.")
  }
  rows <- lapply(genes, function(gene) lapply(methods, function(method) lapply(pancancer_cancers(data), function(cancer) {
    if (identical(method, "Custom")) {
      return(pancancer_result_table(cancer = cancer, gene = gene, method = method, eligible_n = 0L, low_n = 0L, high_n = 0L,
        low_event_n = 0L, high_event_n = 0L, low_median_followup_months = NA_real_, high_median_followup_months = NA_real_,
        logrank_statistic = NA_real_, logrank_p_value = NA_real_, low_percentile = NA_real_, high_percentile = NA_real_,
        analysis_status = "insufficient", reason = "custom_cutoffs_required"))
    }
    compute_survival_one(data, gene, cancer, method)
  })))
  ## rows is gene -> method -> cancer; flatten both list layers while
  ## preserving the data.table leaves for rbindlist().
  result <- data.table::rbindlist(
    unlist(unlist(rows, recursive = FALSE), recursive = FALSE),
    use.names = TRUE, fill = TRUE
  )
  pancancer_adjust_bh(result, "logrank_p_value", by_columns = c("gene", "method"), output_column = "logrank_p_adjusted")
}
