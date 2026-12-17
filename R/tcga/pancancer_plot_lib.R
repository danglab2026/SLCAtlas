## Shared loading, option, formatting, and save contracts for pan-cancer plots.
## Sourcing this file defines functions only; it performs no plotting or I/O.

pancancer_plot_required_packages <- c(
  "data.table", "ggplot2", "survival", "survminer", "scales"
)

.pancancer_plot_library_dir <- local({
  source_file <- tryCatch({
    source_files <- lapply(sys.frames(), function(frame) frame$ofile)
    source_files <- Filter(
      function(path) is.character(path) && length(path) == 1L && nzchar(path),
      source_files
    )
    if (length(source_files)) source_files[[length(source_files)]] else NULL
  }, error = function(...) NULL)
  if (is.null(source_file) || length(source_file) != 1L || !nzchar(source_file)) {
    NA_character_
  } else {
    normalizePath(dirname(source_file), winslash = "/", mustWork = TRUE)
  }
})

plot_require_packages <- function() {
  missing <- pancancer_plot_required_packages[
    !vapply(pancancer_plot_required_packages, requireNamespace, logical(1), quietly = TRUE)
  ]
  if (length(missing)) {
    stop("Missing R package(s): ", paste(missing, collapse = ", "))
  }
  invisible(TRUE)
}

load_pancancer_plot_bundle <- function(results_dir) {
  plot_require_packages()
  results_dir <- normalizePath(results_dir, winslash = "/", mustWork = TRUE)
  files <- c(
    expression = "pancancer_drawdata_SLC_enriched.rds",
    expression_genes = "expression_gene_availability.tsv",
    tumor_normal = "tumor_normal_availability.tsv",
    differential = "differential_statistics.tsv",
    stage_counts = "stage_sample_counts.tsv",
    stage = "stage_statistics.tsv",
    survival_availability = "survival_availability.tsv",
    survival = "survival_statistics.tsv",
    cnv = "cnv_slc_matrix.rds",
    cnv_frequency = "cnv_frequency.tsv",
    cnv_expression = "cnv_expression_statistics.tsv",
    mutation_events = "mutation_slc_events.tsv.gz",
    mutation_universe = "mutation_sample_universe.tsv.gz",
    mutation_frequency = "mutation_frequency.tsv",
    mutation_types = "mutation_type_counts.tsv",
    mutation_expression = "mutation_expression_statistics.tsv"
  )
  paths <- file.path(results_dir, unname(files))
  missing <- files[!file.exists(paths)]
  if (length(missing)) {
    stop("Missing validated result file(s): ", paste(unname(missing), collapse = ", "))
  }
  read_tsv <- function(name) {
    data.table::fread(file.path(results_dir, name), data.table = FALSE)
  }
  bundle <- list(
    expression = readRDS(file.path(results_dir, files[["expression"]])),
    expression_genes = read_tsv(files[["expression_genes"]]),
    tumor_normal = read_tsv(files[["tumor_normal"]]),
    differential = read_tsv(files[["differential"]]),
    stage_counts = read_tsv(files[["stage_counts"]]),
    stage = read_tsv(files[["stage"]]),
    survival_availability = read_tsv(files[["survival_availability"]]),
    survival = read_tsv(files[["survival"]]),
    cnv = readRDS(file.path(results_dir, files[["cnv"]])),
    cnv_frequency = read_tsv(files[["cnv_frequency"]]),
    cnv_expression = read_tsv(files[["cnv_expression"]]),
    mutation_events = read_tsv(files[["mutation_events"]]),
    mutation_universe = read_tsv(files[["mutation_universe"]]),
    mutation_frequency = read_tsv(files[["mutation_frequency"]]),
    mutation_types = read_tsv(files[["mutation_types"]]),
    mutation_expression = read_tsv(files[["mutation_expression"]])
  )
  if (!identical(attr(bundle$expression, "expression_unit"), "log2(CPM+1)")) {
    stop("Validated expression must use log2(CPM+1).")
  }
  bundle
}

normalize_plot_options <- function(options) {
  if (!is.list(options) || is.null(names(options)) || any(!nzchar(names(options)))) {
    stop("Plot options must be a named list.")
  }
  required <- c("analysis", "view", "gene", "cancer", "cutoff", "low", "high",
                "format", "output", "preview")
  missing <- setdiff(required, names(options))
  if (length(missing)) {
    stop("Missing plot option(s): ", paste(missing, collapse = ", "))
  }

  scalar_character <- function(value, name) {
    if (length(value) != 1L || is.na(value) || !is.character(value)) {
      stop(name, " must be one character value.")
    }
    trimws(value)
  }
  canonical <- function(value, choices, name) {
    index <- match(tolower(scalar_character(value, name)), tolower(choices))
    if (is.na(index)) {
      stop(name, " must be one of: ", paste(choices, collapse = ", "), ".")
    }
    choices[[index]]
  }

  options$analysis <- canonical(
    options$analysis, c("differential", "stage", "survival", "cnv", "mutation"),
    "analysis"
  )
  valid_views <- list(
    differential = c("pancancer", "single"),
    stage = "stage",
    survival = "survival",
    cnv = c("frequency", "expression"),
    mutation = c("frequency", "type", "expression")
  )
  options$view <- canonical(options$view, valid_views[[options$analysis]], "view")
  options$gene <- toupper(scalar_character(options$gene, "gene"))
  options$cancer <- toupper(scalar_character(options$cancer, "cancer"))
  options$cutoff <- canonical(options$cutoff, c("Median", "Quartile", "Custom"), "cutoff")
  options$format <- canonical(options$format, c("png", "pdf"), "format")
  options$output <- scalar_character(options$output, "output")

  numeric_scalar <- function(value, name) {
    if (is.character(value) && length(value) == 1L && nzchar(trimws(value))) {
      value <- suppressWarnings(as.numeric(value))
    }
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value)) {
      stop(name, " must be one finite number.")
    }
    value
  }
  options$low <- numeric_scalar(options$low, "low")
  options$high <- numeric_scalar(options$high, "high")
  if (options$low < 1 || options$high > 99 || options$low >= options$high) {
    stop("Cutoffs must satisfy 1 <= low < high <= 99.")
  }
  if (!is.logical(options$preview) || length(options$preview) != 1L || is.na(options$preview)) {
    stop("preview must be true or false.")
  }

  cancer_required <- options$analysis %in% c("stage", "survival") ||
    (options$analysis == "differential" && options$view == "single") ||
    (options$analysis %in% c("cnv", "mutation") && options$view == "expression")
  if (cancer_required && !nzchar(options$cancer)) {
    stop("cancer is required for ", options$analysis, "/", options$view, ".")
  }
  if (!nzchar(options$gene)) stop("gene is required.")
  options
}

parse_plot_cli <- function(args, defaults) {
  if (!is.character(args)) stop("Command-line arguments must be character values.")
  if (!is.list(defaults) || is.null(names(defaults)) || any(!nzchar(names(defaults)))) {
    stop("defaults must be a named list.")
  }
  values <- defaults
  seen <- character()
  for (argument in args) {
    matched <- regexec("^--([^=]+)=(.*)$", argument)
    pieces <- regmatches(argument, matched)[[1L]]
    if (length(pieces) != 3L) {
      stop("Arguments must use --key=value syntax: ", argument)
    }
    key <- pieces[[2L]]
    value <- pieces[[3L]]
    if (!key %in% names(defaults)) stop("Unknown option: --", key)
    if (key %in% seen) stop("Duplicate option: --", key)
    seen <- c(seen, key)

    default <- defaults[[key]]
    if (is.logical(default)) {
      if (!tolower(value) %in% c("true", "false")) {
        stop("--", key, " must be true or false.")
      }
      value <- identical(tolower(value), "true")
    } else if (is.numeric(default)) {
      parsed <- suppressWarnings(as.numeric(value))
      if (length(parsed) != 1L || !is.finite(parsed)) {
        stop("--", key, " must be numeric.")
      }
      value <- parsed
    } else if (!is.character(default) || length(default) != 1L) {
      stop("Unsupported default type for --", key, ".")
    }
    values[[key]] <- value
  }
  if ("analysis" %in% seen && !"view" %in% seen) {
    default_views <- c(
      differential = "single", stage = "stage", survival = "survival",
      cnv = "frequency", mutation = "frequency"
    )
    analysis_key <- tolower(trimws(as.character(values$analysis)))
    if (analysis_key %in% names(default_views)) {
      values$view <- unname(default_views[[analysis_key]])
    }
  }
  normalize_plot_options(values)
}

format_plot_p <- function(value, underflow = FALSE) {
  if (!is.logical(underflow) || length(underflow) != 1L || is.na(underflow)) {
    stop("underflow must be TRUE or FALSE.")
  }
  if (!is.numeric(value) || length(value) != 1L) {
    stop("value must be one numeric P value.")
  }
  if (is.na(value) && !is.nan(value)) {
    return("P unavailable")
  }
  if (!is.finite(value)) {
    stop("value must be finite or NA.")
  }
  if (value < 0 || value > 1) {
    stop("value must be between 0 and 1.")
  }
  if (underflow) {
    sprintf("P < %.2e", .Machine$double.xmin)
  } else {
    sprintf("P = %.2e", value)
  }
}

.canonical_percentile_label <- function(value) {
  format(value, digits = 15L, trim = TRUE, scientific = FALSE)
}

default_plot_filename <- function(options) {
  options <- normalize_plot_options(options)
  pieces <- if (identical(options$analysis, options$view)) {
    c(options$analysis, options$gene)
  } else {
    c(options$analysis, options$view, options$gene)
  }
  cancer_relevant <- options$analysis %in% c("stage", "survival") ||
    (options$analysis == "differential" && options$view == "single") ||
    (options$analysis %in% c("cnv", "mutation") && options$view == "expression")
  if (cancer_relevant) pieces <- c(pieces, options$cancer)
  if (options$analysis == "survival") {
    pieces <- c(pieces, options$cutoff)
    if (identical(options$cutoff, "Custom")) {
      pieces <- c(
        pieces,
        paste0("low", .canonical_percentile_label(options$low)),
        paste0("high", .canonical_percentile_label(options$high))
      )
    }
  }
  paste0(paste(pieces, collapse = "_"), ".", options$format)
}

new_plot_result <- function(plot, width, height, summary) {
  stopifnot(
    inherits(plot, "ggplot"), is.numeric(width), length(width) == 1L,
    is.finite(width), width > 0, is.numeric(height), length(height) == 1L,
    is.finite(height), height > 0, is.list(summary)
  )
  structure(
    list(plot = plot, width = width, height = height, summary = summary),
    class = "pancancer_plot_result"
  )
}

save_pancancer_plot <- function(result, path, format, dpi = 160) {
  stopifnot(inherits(result, "pancancer_plot_result"))
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    stop("path must be one non-empty character value.")
  }
  format <- tolower(format)
  if (!format %in% c("png", "pdf")) stop("format must be png or pdf.")
  if (!is.numeric(dpi) || length(dpi) != 1L || !is.finite(dpi) || dpi <= 0) {
    stop("dpi must be one positive finite number.")
  }

  normalize_future_path <- function(candidate) {
    candidate <- path.expand(candidate)
    if (!grepl("^(?:/|[A-Za-z]:[/\\\\])", candidate)) {
      candidate <- file.path(getwd(), candidate)
    }
    suffix <- character()
    ancestor <- candidate
    while (!file.exists(ancestor)) {
      parent <- dirname(ancestor)
      if (identical(parent, ancestor)) stop("Unable to normalize output path.")
      suffix <- c(basename(ancestor), suffix)
      ancestor <- parent
    }
    normalized <- normalizePath(ancestor, winslash = "/", mustWork = TRUE)
    if (length(suffix)) {
      for (component in suffix) {
        if (identical(component, ".")) next
        normalized <- if (identical(component, "..")) {
          dirname(normalized)
        } else {
          file.path(normalized, component)
        }
      }
    }
    normalized
  }

  normalized_path <- normalize_future_path(path)
  if (is.na(.pancancer_plot_library_dir)) {
    stop("Unable to locate the validated results directory safely.")
  }
  validated_dir <- normalizePath(
    file.path(.pancancer_plot_library_dir, "pancancer_test_results"),
    winslash = "/", mustWork = TRUE
  )
  compare_path <- if (.Platform$OS.type == "windows") tolower(normalized_path) else normalized_path
  compare_dir <- if (.Platform$OS.type == "windows") tolower(validated_dir) else validated_dir
  if (identical(compare_path, compare_dir) || startsWith(compare_path, paste0(compare_dir, "/"))) {
    stop("Refusing to save inside the validated results directory.")
  }

  extension <- tolower(tools::file_ext(normalized_path))
  if (!identical(extension, format)) {
    stop("path extension must match the requested format.")
  }
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  ## Base pdf() is the portable vector device here. The macOS R 4.6 runtime
  ## reports Cairo support but cairo_pdf() cannot load without XQuartz dylibs.
  device <- if (identical(format, "pdf")) grDevices::pdf else "png"
  ggplot2::ggsave(
    path, result$plot, width = result$width, height = result$height,
    units = "in", dpi = dpi, device = device, bg = "white"
  )
  saved_path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  if (identical(format, "pdf")) {
    connection <- file(saved_path, open = "rb")
    header <- tryCatch(
      rawToChar(readBin(connection, what = "raw", n = 5L)),
      finally = close(connection)
    )
    if (!identical(header, "%PDF-")) {
      stop("Saved PDF does not contain a valid %PDF- header.")
    }
  }
  saved_path
}

validate_expression_gene <- function(bundle, gene) {
  if (!is.list(bundle) || !all(c("expression", "expression_genes") %in% names(bundle))) {
    stop("bundle must contain expression and expression_genes.")
  }
  if (!is.data.frame(bundle$expression) || !is.data.frame(bundle$expression_genes)) {
    stop("Expression bundle entries must be data frames.")
  }
  if (!all(c("gene", "available") %in% names(bundle$expression_genes))) {
    stop("expression_genes must contain gene and available columns.")
  }
  if (!is.character(gene) || length(gene) != 1L || is.na(gene) || !nzchar(trimws(gene))) {
    stop("gene must be one non-empty character value.")
  }

  gene <- toupper(trimws(gene))
  gene_rows <- which(toupper(as.character(bundle$expression_genes$gene)) == gene)
  if (length(gene_rows) != 1L) {
    stop("Gene is not in the curated expression catalogue: ", gene, ".")
  }
  available <- isTRUE(as.logical(bundle$expression_genes$available[[gene_rows]]))
  if (!available || !gene %in% names(bundle$expression)) {
    stop("Expression is unavailable for gene ", gene, ".")
  }
  if (!is.numeric(bundle$expression[[gene]])) {
    stop("Expression values must be numeric for gene ", gene, ".")
  }
  gene
}

.normalize_plot_cancer <- function(cancer) {
  if (!is.character(cancer) || length(cancer) != 1L || is.na(cancer) ||
      !nzchar(trimws(cancer))) {
    stop("cancer must be one non-empty character value.")
  }
  toupper(trimws(cancer))
}

.require_columns <- function(data, columns, name) {
  if (!is.data.frame(data)) stop(name, " must be a data frame.")
  missing <- setdiff(columns, names(data))
  if (length(missing)) {
    stop(name, " is missing column(s): ", paste(missing, collapse = ", "), ".")
  }
  invisible(TRUE)
}

stable_wilcox_two_sided <- function(x, y) {
  if (!is.numeric(x) || !is.numeric(y) || !is.null(dim(x)) || !is.null(dim(y))) {
    stop("x and y must be numeric vectors.")
  }
  if (!length(x) || !length(y)) {
    stop("x and y must both contain at least one value.")
  }
  if (any(!is.finite(x)) || any(!is.finite(y))) {
    stop("x and y must contain only finite values.")
  }

  less <- stats::wilcox.test(x, y, alternative = "less", exact = FALSE)
  greater <- stats::wilcox.test(x, y, alternative = "greater", exact = FALSE)
  less_statistic <- unname(as.numeric(less$statistic))
  greater_statistic <- unname(as.numeric(greater$statistic))
  probabilities <- c(less$p.value, greater$p.value)
  if (any(!is.finite(c(less_statistic, greater_statistic, probabilities))) ||
      any(probabilities < 0 | probabilities > 1)) {
    stop("Wilcoxon calculation returned a nonfinite or invalid result.")
  }
  if (!isTRUE(all.equal(less_statistic, greater_statistic, tolerance = 0))) {
    stop("One-sided Wilcoxon calls returned different W statistics.")
  }

  method <- paste(
    "Two-sided Wilcoxon rank-sum via twice the smaller of independently",
    "evaluated one-sided asymptotic tails (exact = FALSE)"
  )
  list(
    wilcoxon_statistic = less_statistic,
    less_statistic = less_statistic,
    greater_statistic = greater_statistic,
    p_less = as.numeric(less$p.value),
    p_greater = as.numeric(greater$p.value),
    p_value = min(1, 2 * min(probabilities)),
    method = method
  )
}

prepare_differential_plot_data <- function(bundle, gene, cancer = NULL) {
  gene <- validate_expression_gene(bundle, gene)
  if (!all(c("tumor_normal", "differential") %in% names(bundle))) {
    stop("bundle must contain tumor_normal and differential tables.")
  }
  .require_columns(bundle$expression, c("Cancer", "Type", gene), "expression")
  .require_columns(bundle$tumor_normal, c("cancer", "diy_enabled"), "tumor_normal")

  cancer_values <- toupper(trimws(as.character(bundle$expression$Cancer)))
  group_values <- tools::toTitleCase(tolower(trimws(as.character(bundle$expression$Type))))
  expression_values <- bundle$expression[[gene]]
  keep <- !is.na(cancer_values) & nzchar(cancer_values) &
    group_values %in% c("Tumor", "Normal") & is.finite(expression_values)

  if (!is.null(cancer)) {
    cancer <- .normalize_plot_cancer(cancer)
    availability_rows <- which(
      toupper(as.character(bundle$tumor_normal$cancer)) == cancer
    )
    if (length(availability_rows) != 1L) {
      stop("Unknown cancer cohort: ", cancer, ".")
    }
    if (!isTRUE(as.logical(bundle$tumor_normal$diy_enabled[[availability_rows]]))) {
      stop("Tumor-normal differential plotting is unavailable for ", cancer, ".")
    }
    keep <- keep & cancer_values == cancer
  }

  result <- data.frame(
    cancer = cancer_values[keep],
    group = factor(group_values[keep], levels = c("Tumor", "Normal")),
    expression = expression_values[keep],
    stringsAsFactors = FALSE
  )
  if (!nrow(result)) stop("No finite expression values are available for this request.")

  if (is.null(cancer)) {
    cancer_levels <- unique(toupper(as.character(bundle$tumor_normal$cancer)))
    cancer_levels <- cancer_levels[cancer_levels %in% result$cancer]
    result$cancer <- factor(result$cancer, levels = cancer_levels)
  }
  result
}

.stable_differential_statistics <- function(bundle, gene) {
  gene <- validate_expression_gene(bundle, gene)
  .require_columns(
    bundle$differential,
    c(
      "cancer", "gene", "tumor_n", "normal_n", "wilcoxon_statistic",
      "p_value", "p_value_underflow", "neg_log10_p_value", "analysis_status",
      "p_adjusted", "p_adjusted_underflow", "neg_log10_p_adjusted"
    ),
    "differential"
  )
  source_statistics <- bundle$differential[
    toupper(as.character(bundle$differential$gene)) == gene, , drop = FALSE
  ]
  if (!nrow(source_statistics)) {
    stop("Differential statistics are unavailable for ", gene, ".")
  }

  plot_data <- prepare_differential_plot_data(bundle, gene, NULL)
  statistics <- source_statistics
  statistics$cancer <- toupper(as.character(statistics$cancer))
  statistics$source_p_value <- as.numeric(source_statistics$p_value)
  statistics$source_p_value_underflow <- as.logical(
    source_statistics$p_value_underflow
  )
  statistics$source_p_adjusted <- as.numeric(source_statistics$p_adjusted)
  statistics$source_p_adjusted_underflow <- as.logical(
    source_statistics$p_adjusted_underflow
  )
  statistics$source_neg_log10_p_value <- as.numeric(
    source_statistics$neg_log10_p_value
  )
  statistics$source_neg_log10_p_adjusted <- as.numeric(
    source_statistics$neg_log10_p_adjusted
  )
  statistics$p_value <- NA_real_
  statistics$p_value_underflow <- FALSE
  statistics$neg_log10_p_value <- NA_real_
  statistics$p_adjusted <- NA_real_
  statistics$p_adjusted_underflow <- FALSE
  statistics$neg_log10_p_adjusted <- NA_real_
  statistics$method <- NA_character_
  statistics$source_table_discrepancy <- NA_character_

  eligible <- which(as.character(statistics$analysis_status) == "ok")
  if (!length(eligible)) {
    stop("No eligible differential comparisons are available for ", gene, ".")
  }
  for (row_index in eligible) {
    cancer <- statistics$cancer[[row_index]]
    cancer_data <- plot_data[as.character(plot_data$cancer) == cancer, , drop = FALSE]
    tumor <- cancer_data$expression[cancer_data$group == "Tumor"]
    normal <- cancer_data$expression[cancer_data$group == "Normal"]
    displayed_n <- as.integer(c(length(tumor), length(normal)))
    protected_n <- as.integer(c(
      statistics$tumor_n[[row_index]], statistics$normal_n[[row_index]]
    ))
    if (!identical(displayed_n, protected_n)) {
      stop(
        "Displayed tumor/normal counts do not match the protected differential row for ",
        gene, " in ", cancer, "."
      )
    }

    stable <- stable_wilcox_two_sided(tumor, normal)
    protected_w <- as.numeric(statistics$wilcoxon_statistic[[row_index]])
    if (!is.finite(protected_w) ||
        !isTRUE(all.equal(stable$wilcoxon_statistic, protected_w, tolerance = 0))) {
      stop(
        "Displayed Wilcoxon W does not match the protected differential row for ",
        gene, " in ", cancer, "."
      )
    }
    statistics$p_value[[row_index]] <- stable$p_value
    statistics$p_value_underflow[[row_index]] <- identical(stable$p_value, 0)
    statistics$neg_log10_p_value[[row_index]] <- -log10(stable$p_value)
    statistics$method[[row_index]] <- stable$method
  }

  statistics$p_adjusted[eligible] <- stats::p.adjust(
    statistics$p_value[eligible], method = "BH"
  )
  statistics$p_adjusted_underflow[eligible] <-
    statistics$p_adjusted[eligible] == 0
  statistics$neg_log10_p_adjusted[eligible] <-
    -log10(statistics$p_adjusted[eligible])

  probability_equal <- function(source, source_underflow, stable) {
    if (isTRUE(source_underflow) && identical(stable, 0)) return(TRUE)
    if (isTRUE(source_underflow) || !is.finite(source) || !is.finite(stable)) {
      return(FALSE)
    }
    if (source == 0 || stable == 0) return(identical(source, stable))
    isTRUE(all.equal(log(as.numeric(source)), log(as.numeric(stable)),
                     tolerance = 1e-12))
  }
  format_probability <- function(value) {
    format(value, digits = 17L, scientific = TRUE, trim = TRUE)
  }
  for (row_index in eligible) {
    differences <- character()
    if (!probability_equal(
      statistics$source_p_value[[row_index]],
      statistics$source_p_value_underflow[[row_index]],
      statistics$p_value[[row_index]]
    )) {
      differences <- c(differences, sprintf(
        "protected p_value=%s (underflow=%s) differs from stable p_value=%s",
        format_probability(statistics$source_p_value[[row_index]]),
        toupper(as.character(statistics$source_p_value_underflow[[row_index]])),
        format_probability(statistics$p_value[[row_index]])
      ))
    }
    if (!probability_equal(
      statistics$source_p_adjusted[[row_index]],
      statistics$source_p_adjusted_underflow[[row_index]],
      statistics$p_adjusted[[row_index]]
    )) {
      differences <- c(differences, sprintf(
        "protected p_adjusted=%s (underflow=%s) differs from stable p_adjusted=%s",
        format_probability(statistics$source_p_adjusted[[row_index]]),
        toupper(as.character(statistics$source_p_adjusted_underflow[[row_index]])),
        format_probability(statistics$p_adjusted[[row_index]])
      ))
    }
    statistics$source_table_discrepancy[[row_index]] <- if (length(differences)) {
      paste(differences, collapse = "; ")
    } else {
      "none"
    }
  }
  statistics
}

.differential_significance <- function(p_value, status) {
  result <- rep(NA_character_, length(p_value))
  eligible <- !is.na(status) & status == "ok" & is.finite(p_value)
  result[eligible & p_value >= 0.05] <- "ns"
  result[eligible & p_value < 0.05] <- "*"
  result[eligible & p_value < 0.01] <- "**"
  result[eligible & p_value < 0.001] <- "***"
  result[eligible & p_value < 0.0001] <- "****"
  result
}

.differential_plot_caption <- function() {
  paste(
    "Stable two-sided P: twice the smaller independently evaluated one-sided tail.",
    "Asymptotic Wilcoxon, exact = FALSE.",
    "Displayed counts and W verified against the protected table.",
    sep = "\n"
  )
}

plot_differential <- function(bundle, gene, view, cancer = NULL) {
  gene <- validate_expression_gene(bundle, gene)
  if (!is.character(view) || length(view) != 1L || is.na(view)) {
    stop("view must be single or pancancer.")
  }
  view <- tolower(trimws(view))
  if (!view %in% c("single", "pancancer")) {
    stop("view must be single or pancancer.")
  }
  .require_columns(
    bundle$differential,
    c("cancer", "gene", "tumor_n", "normal_n", "wilcoxon_statistic",
      "p_value", "p_value_underflow", "analysis_status", "p_adjusted",
      "p_adjusted_underflow"),
    "differential"
  )
  statistics <- .stable_differential_statistics(bundle, gene)
  differential_method <- unique(stats::na.omit(statistics$method))
  if (length(differential_method) != 1L) {
    stop("Eligible differential rows do not share one stable statistical method.")
  }

  palette <- c(Tumor = "#D95F59", Normal = "#4C78A8")
  if (identical(view, "single")) {
    cancer <- .normalize_plot_cancer(cancer)
    plot_data <- prepare_differential_plot_data(bundle, gene, cancer)
    statistic_row <- statistics[
      toupper(as.character(statistics$cancer)) == cancer, , drop = FALSE
    ]
    if (nrow(statistic_row) != 1L) {
      stop("Differential statistics are unavailable for ", gene, " in ", cancer, ".")
    }
    if (!identical(as.character(statistic_row$analysis_status[[1L]]), "ok")) {
      stop("Differential analysis is unavailable for ", gene, " in ", cancer, ".")
    }

    group_n <- table(plot_data$group)
    axis_labels <- c(
      Tumor = sprintf("Tumor\n(n=%d)", group_n[["Tumor"]]),
      Normal = sprintf("Normal\n(n=%d)", group_n[["Normal"]])
    )
    raw_p <- statistic_row$p_value[[1L]]
    adjusted_p <- statistic_row$p_adjusted[[1L]]
    bracket_label <- paste0(
      "Wilcoxon ", format_plot_p(raw_p, isTRUE(statistic_row$p_value_underflow[[1L]])),
      "\nBH-adjusted ",
      format_plot_p(adjusted_p, isTRUE(statistic_row$p_adjusted_underflow[[1L]]))
    )
    data_range <- range(plot_data$expression, finite = TRUE)
    span <- diff(data_range)
    if (!is.finite(span) || span <= 0) span <- max(1, abs(data_range[[2L]]) * 0.1)
    bracket_y <- data_range[[2L]] + 0.08 * span
    tip_y <- bracket_y - 0.025 * span

    plot <- ggplot2::ggplot(
      plot_data, ggplot2::aes(group, expression, fill = group)
    ) +
      ggplot2::geom_boxplot(width = 0.55, outlier.shape = NA, linewidth = 0.4) +
      ggplot2::geom_point(
        ggplot2::aes(color = group), alpha = 0.45, size = 1.1,
        position = ggplot2::position_jitter(width = 0.12, seed = 20260905),
        show.legend = FALSE
      ) +
      ggplot2::geom_segment(
        data = data.frame(x = c(1, 1, 2), xend = c(1, 2, 2),
                          y = c(tip_y, bracket_y, bracket_y),
                          yend = c(bracket_y, bracket_y, tip_y)),
        ggplot2::aes(x = x, xend = xend, y = y, yend = yend),
        inherit.aes = FALSE, linewidth = 0.4
      ) +
      ggplot2::annotate("text", x = 1.5, y = bracket_y + 0.02 * span,
                        label = bracket_label, vjust = 0, size = 3.3) +
      ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
      ggplot2::scale_color_manual(values = palette, drop = FALSE) +
      ggplot2::scale_x_discrete(labels = axis_labels) +
      ggplot2::expand_limits(y = bracket_y + 0.14 * span) +
      ggplot2::labs(
        title = paste(gene, "tumor-normal expression in", cancer),
        subtitle = "Two-sided Wilcoxon rank-sum test; BH adjustment is within gene across cancers",
        caption = .differential_plot_caption(),
        x = NULL, y = "Expression - log2(CPM+1)", fill = NULL
      ) +
      ggplot2::theme_bw(base_size = 11) +
      ggplot2::theme(legend.position = "none", plot.title.position = "plot")

    return(new_plot_result(plot, 6.5, 5.5, as.list(statistic_row[1L, , drop = FALSE])))
  }

  if (!is.null(cancer)) {
    stop("cancer must be NULL for the pancancer differential view.")
  }
  plot_data <- prepare_differential_plot_data(bundle, gene, NULL)
  cancer_levels <- levels(plot_data$cancer)
  statistics$cancer <- toupper(as.character(statistics$cancer))
  statistics <- statistics[match(cancer_levels, statistics$cancer), , drop = FALSE]
  if (anyNA(statistics$cancer)) {
    stop("Differential statistics do not cover every expression cancer cohort.")
  }
  statistics$significance_label <- .differential_significance(
    statistics$p_adjusted, statistics$analysis_status
  )
  maxima <- stats::aggregate(expression ~ cancer, plot_data, max)
  annotation <- merge(
    maxima, statistics[, c("cancer", "significance_label"), drop = FALSE],
    by = "cancer", all.x = TRUE, sort = FALSE
  )
  annotation <- annotation[!is.na(annotation$significance_label), , drop = FALSE]
  annotation$cancer <- factor(annotation$cancer, levels = cancer_levels)
  expression_span <- diff(range(plot_data$expression, finite = TRUE))
  if (!is.finite(expression_span) || expression_span <= 0) expression_span <- 1
  annotation$expression <- annotation$expression + 0.025 * expression_span

  plot <- ggplot2::ggplot(
    plot_data, ggplot2::aes(cancer, expression, fill = group)
  ) +
    ggplot2::geom_boxplot(
      position = ggplot2::position_dodge(width = 0.75), width = 0.65,
      outlier.shape = NA, linewidth = 0.3
    ) +
    ggplot2::geom_text(
      data = annotation,
      ggplot2::aes(cancer, expression, label = significance_label),
      inherit.aes = FALSE, size = 3, vjust = 0
    ) +
    ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
    ggplot2::expand_limits(y = max(plot_data$expression) + 0.08 * expression_span) +
    ggplot2::labs(
      title = paste(gene, "expression across TCGA cancers"),
      subtitle = "Tumor-only cohorts remain visible; symbols show within-gene BH-adjusted Wilcoxon significance",
      caption = .differential_plot_caption(),
      x = NULL, y = "Expression - log2(CPM+1)", fill = NULL
    ) +
    ggplot2::theme_bw(base_size = 10) +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 55, hjust = 1, vjust = 1),
      legend.position = "top", plot.title.position = "plot"
    )

  new_plot_result(
    plot, 15, 6.5,
    list(
      gene = gene, cancers = cancer_levels,
      method = unname(differential_method), statistics = statistics
    )
  )
}

prepare_stage_plot_data <- function(bundle, gene, cancer) {
  gene <- validate_expression_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  .require_columns(
    bundle$expression, c("Cancer", "Type", "patient_id", "sample_id", gene),
    "expression"
  )

  selected <- select_patient_tumor(bundle$expression)
  selected_cancer <- toupper(trimws(as.character(selected$Cancer))) == cancer
  selected <- selected[selected_cancer, , drop = FALSE]
  stage_source <- if ("stage_raw" %in% names(selected)) selected$stage_raw else selected$stage
  normalized_stage <- normalize_stage(stage_source)
  keep <- !is.na(normalized_stage) & is.finite(selected[[gene]])
  stages <- c("Stage I", "Stage II", "Stage III", "Stage IV")
  result <- data.frame(
    cancer = rep(cancer, sum(keep)),
    stage = factor(normalized_stage[keep], levels = stages, ordered = TRUE),
    expression = selected[[gene]][keep],
    stringsAsFactors = FALSE
  )
  if (!nrow(result)) stop("No finite staged tumor expression values are available.")
  result
}

plot_stage <- function(bundle, gene, cancer) {
  gene <- validate_expression_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  if (!"stage" %in% names(bundle)) stop("bundle must contain stage statistics.")
  .require_columns(
    bundle$stage,
    c("cancer", "gene", "n_stage_i", "n_stage_ii", "n_stage_iii", "n_stage_iv",
      "anova_p_value", "kruskal_p_value", "analysis_status"),
    "stage"
  )
  statistic_row <- bundle$stage[
    toupper(as.character(bundle$stage$cancer)) == cancer &
      toupper(as.character(bundle$stage$gene)) == gene,
    , drop = FALSE
  ]
  if (nrow(statistic_row) != 1L) {
    stop("Stage statistics are unavailable for ", gene, " in ", cancer, ".")
  }
  if (!identical(as.character(statistic_row$analysis_status[[1L]]), "ok")) {
    stop("Stage analysis is unavailable for ", gene, " in ", cancer, ".")
  }

  stage_data <- prepare_stage_plot_data(bundle, gene, cancer)
  stages <- c("Stage I", "Stage II", "Stage III", "Stage IV")
  stage_n <- as.integer(table(factor(stage_data$stage, levels = stages)))
  names(stage_n) <- stages
  stage_labels <- stats::setNames(
    sprintf("%s\n(n=%d)", stages, stage_n), stages
  )
  p_label <- paste0(
    "ANOVA ", format_plot_p(statistic_row$anova_p_value[[1L]]),
    "\nKruskal-Wallis ", format_plot_p(statistic_row$kruskal_p_value[[1L]])
  )

  plot <- ggplot2::ggplot(stage_data, ggplot2::aes(stage, expression, fill = stage)) +
    ggplot2::geom_violin(scale = "width", trim = TRUE, color = "#303030", linewidth = 0.35) +
    ggplot2::geom_boxplot(width = 0.12, outlier.shape = NA, fill = "white", linewidth = 0.35) +
    ggplot2::scale_fill_manual(values = c("#4C78A8", "#72B7B2", "#F2CF5B", "#E45756")) +
    ggplot2::labs(x = NULL, y = "Expression - log2(CPM+1)") +
    ggplot2::scale_x_discrete(labels = stage_labels, drop = FALSE) +
    ggplot2::annotate(
      "text", x = 4, y = Inf, label = p_label,
      hjust = 1.05, vjust = 1.25, size = 3.4
    ) +
    ggplot2::labs(
      title = paste(gene, "expression by pathological Stage in", cancer),
      subtitle = "One tumor sample per patient; raw omnibus P values",
      fill = NULL
    ) +
    ggplot2::theme_bw(base_size = 11) +
    ggplot2::theme(legend.position = "none", plot.title.position = "plot")

  summary <- as.list(statistic_row[1L, , drop = FALSE])
  summary$stage_n <- stage_n
  new_plot_result(plot, 7, 5.5, summary)
}

pancancer_plot_theme <- function() {
  ggplot2::theme_bw(base_size = 11) +
    ggplot2::theme(
      legend.position = "top",
      plot.title.position = "plot"
    )
}

prepare_survival_plot_data <- function(bundle, gene, cancer, cutoff, low, high) {
  gene <- validate_expression_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  if (!is.character(cutoff) || length(cutoff) != 1L || is.na(cutoff)) {
    stop("cutoff must be Median, Quartile, or Custom.")
  }
  cutoff_choices <- c("Median", "Quartile", "Custom")
  cutoff_index <- match(tolower(trimws(cutoff)), tolower(cutoff_choices))
  if (is.na(cutoff_index)) stop("cutoff must be Median, Quartile, or Custom.")
  cutoff <- cutoff_choices[[cutoff_index]]

  selected <- pancancer_selected_survival_data(bundle$expression, cancer, gene)
  groups <- assign_survival_groups(
    selected[, c("sample_id", "expression"), drop = FALSE],
    cutoff, low_percentile = low, high_percentile = high
  )
  grouped <- merge(
    groups[, c("sample_id", "group"), drop = FALSE],
    selected[, c("sample_id", "expression", "status", "time_months"), drop = FALSE],
    by = "sample_id", all.x = TRUE, sort = FALSE
  )
  grouped <- grouped[!is.na(grouped$group), , drop = FALSE]
  grouped$group <- factor(grouped$group, levels = c("Low", "High"))

  statistic <- compute_survival_one(
    bundle$expression, gene, cancer, cutoff,
    low_percentile = low, high_percentile = high
  )
  summary <- as.list(statistic[1L, , drop = FALSE])
  if (!identical(as.character(summary$analysis_status), "ok")) {
    stop(as.character(summary$reason), call. = FALSE)
  }

  list(data = grouped, summary = summary)
}

plot_survival <- function(bundle, gene, cancer, cutoff, low, high) {
  prepared <- prepare_survival_plot_data(bundle, gene, cancer, cutoff, low, high)
  grouped <- prepared$data
  summary <- prepared$summary
  group_definition <- if (identical(as.character(summary$method), "Custom")) {
    paste0(
      "Custom expression groups (percentiles: low=",
      .canonical_percentile_label(as.numeric(summary$low_percentile)),
      "; high=",
      .canonical_percentile_label(as.numeric(summary$high_percentile)),
      ")"
    )
  } else {
    paste(summary$method, "expression groups")
  }
  fit <- survival::survfit(
    survival::Surv(time_months, status) ~ group,
    data = grouped
  )
  plot <- survminer::ggsurvplot(
    fit, data = grouped, risk.table = FALSE, conf.int = FALSE,
    censor = TRUE, pval = FALSE,
    palette = unname(c("Low" = "#4C78A8", "High" = "#E45756")),
    xlab = "Time (months)", ylab = "Overall survival probability",
    legend.title = NULL,
    legend.labs = c(
      sprintf("Low (n=%d)", summary$low_n),
      sprintf("High (n=%d)", summary$high_n)
    ),
    ggtheme = pancancer_plot_theme()
  )$plot +
    ggplot2::annotate(
      "text", x = Inf, y = Inf,
      label = paste("Log-rank", format_plot_p(summary$logrank_p_value)),
      hjust = 1.08, vjust = 1.35, size = 3.4
    ) +
    ggplot2::labs(
      title = paste(summary$gene, "overall survival in", summary$cancer),
      subtitle = paste0(group_definition, "; one tumor sample per patient"),
      colour = NULL
    )

  new_plot_result(plot, 7, 5.5, summary)
}

.validate_cnv_gene <- function(bundle, gene) {
  if (!is.list(bundle) || !"cnv" %in% names(bundle)) {
    stop("bundle must contain cnv data.")
  }
  if (!is.character(gene) || length(gene) != 1L || is.na(gene) ||
      !nzchar(trimws(gene))) {
    stop("gene must be one non-empty character value.")
  }
  gene <- toupper(trimws(gene))
  pancancer_validate_cnv_object(bundle$cnv)
  if (!gene %in% rownames(bundle$cnv$matrix)) {
    stop("CNV is unavailable for gene ", gene, ".")
  }
  gene
}

.prepare_cnv_frequency_plot_data <- function(bundle, gene) {
  gene <- .validate_cnv_gene(bundle, gene)
  if (!"cnv_frequency" %in% names(bundle)) {
    stop("bundle must contain cnv_frequency.")
  }
  .require_columns(
    bundle$cnv_frequency,
    c("cancer", "gene", "profiled_n", "focal_loss_pct", "neutral_pct",
      "focal_gain_pct"),
    "cnv_frequency"
  )
  frequency <- bundle$cnv_frequency[
    toupper(as.character(bundle$cnv_frequency$gene)) == gene, , drop = FALSE
  ]
  if (!nrow(frequency)) {
    stop("CNV frequency is unavailable for gene ", gene, ".")
  }
  cancers <- toupper(trimws(as.character(frequency$cancer)))
  if (anyNA(cancers) || any(!nzchar(cancers)) || anyDuplicated(cancers)) {
    stop("CNV frequency must contain one row per non-missing cancer cohort.")
  }
  percentages <- cbind(
    "Focal loss" = as.numeric(frequency$focal_loss_pct),
    "Neutral" = as.numeric(frequency$neutral_pct),
    "Focal gain" = as.numeric(frequency$focal_gain_pct)
  )
  if (any(!is.finite(percentages)) || any(percentages < 0 | percentages > 100)) {
    stop("CNV frequency percentages must be finite values from 0 to 100.")
  }

  state_levels <- c("Focal loss", "Neutral", "Focal gain")
  result <- data.frame(
    cancer = factor(rep(cancers, times = length(state_levels)), levels = cancers),
    state = factor(rep(state_levels, each = length(cancers)), levels = state_levels),
    percentage = as.vector(percentages),
    stringsAsFactors = FALSE
  )
  attr(result, "profiled_n") <- as.integer(frequency$profiled_n)
  result
}

prepare_cnv_expression_plot_data <- function(bundle, gene, cancer) {
  gene <- validate_expression_gene(bundle, gene)
  gene <- .validate_cnv_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  .require_columns(
    bundle$cnv$sample_metadata,
    c("sample_id", "patient_id", "Cancer"),
    "cnv$sample_metadata"
  )
  .require_columns(
    bundle$expression,
    c("sample_id", "patient_id", "Cancer", gene),
    "expression"
  )

  rows <- which(toupper(as.character(bundle$cnv$sample_metadata$Cancer)) == cancer)
  if (!length(rows)) stop("Unknown CNV cancer cohort: ", cancer, ".")
  expression <- pancancer_cnv_expression_patients(bundle$expression)
  match_info <- pancancer_exact_sample_match(bundle$cnv$sample_metadata, expression)
  keep <- rows[!is.na(match_info$index[rows])]
  expression_values <- as.numeric(expression[[gene]][match_info$index[keep]])
  finite <- is.finite(expression_values)
  keep <- keep[finite]
  expression_values <- expression_values[finite]

  result <- data.frame(
    sample_id = as.character(bundle$cnv$sample_metadata$sample_id[keep]),
    state = factor(
      bundle$cnv$matrix[gene, keep], levels = -1:1,
      labels = c("Focal loss", "Neutral", "Focal gain")
    ),
    expression = expression_values,
    stringsAsFactors = FALSE
  )
  attr(result, "match_audit") <- match_info$audit
  result
}

plot_cnv_frequency <- function(bundle, gene) {
  gene <- .validate_cnv_gene(bundle, gene)
  plot_data <- .prepare_cnv_frequency_plot_data(bundle, gene)
  palette <- c(
    "Focal loss" = "#4C78A8", "Neutral" = "#D9D9D9",
    "Focal gain" = "#E45756"
  )

  plot <- ggplot2::ggplot(
    plot_data, ggplot2::aes(cancer, percentage, fill = state)
  ) +
    ggplot2::geom_col(
      width = 0.82, color = "white", linewidth = 0.15,
      position = ggplot2::position_stack(reverse = TRUE)
    ) +
    ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
    ggplot2::scale_y_continuous(
      breaks = seq(0, 100, by = 20),
      labels = function(value) paste0(value, "%"), expand = c(0, 0)
    ) +
    ggplot2::coord_cartesian(ylim = c(0, 100)) +
    ggplot2::labs(
      title = paste(gene, "focal CNV frequency across TCGA cancers"),
      subtitle = "Percentage of profiled patients; one selected tumor sample per patient",
      x = NULL, y = "Percentage of profiled patients", fill = "Focal CNV state"
    ) +
    pancancer_plot_theme() +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 55, hjust = 1, vjust = 1)
    )

  new_plot_result(
    plot, 12, 6,
    list(
      gene = gene,
      cancer_n = as.integer(length(unique(as.character(plot_data$cancer)))),
      profiled_n = as.integer(sum(attr(plot_data, "profiled_n")))
    )
  )
}

plot_cnv_expression <- function(bundle, gene, cancer) {
  gene <- validate_expression_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  if (!"cnv_expression" %in% names(bundle)) {
    stop("bundle must contain cnv_expression statistics.")
  }
  .require_columns(
    bundle$cnv_expression,
    c("cancer", "gene", "matched_n", "focal_loss_n", "neutral_n",
      "focal_gain_n", "kruskal_p_value", "spearman_rho",
      "spearman_p_value", "analysis_status", "reason"),
    "cnv_expression"
  )
  statistic_row <- bundle$cnv_expression[
    toupper(as.character(bundle$cnv_expression$gene)) == gene &
      toupper(as.character(bundle$cnv_expression$cancer)) == cancer,
    , drop = FALSE
  ]
  if (nrow(statistic_row) != 1L) {
    stop("CNV-expression statistics are unavailable for ", gene, " in ", cancer, ".")
  }
  analysis_status <- as.character(statistic_row$analysis_status[[1L]])
  if (!identical(analysis_status, "ok")) {
    reason <- as.character(statistic_row$reason[[1L]])
    if (is.na(reason) || !nzchar(reason)) reason <- "cnv_expression_analysis_unavailable"
    stop(reason, call. = FALSE)
  }

  plot_data <- prepare_cnv_expression_plot_data(bundle, gene, cancer)
  state_levels <- c("Focal loss", "Neutral", "Focal gain")
  state_n <- as.integer(table(factor(plot_data$state, levels = state_levels)))
  validated_n <- as.integer(c(
    statistic_row$focal_loss_n[[1L]], statistic_row$neutral_n[[1L]],
    statistic_row$focal_gain_n[[1L]]
  ))
  if (!identical(state_n, validated_n) || nrow(plot_data) != statistic_row$matched_n[[1L]]) {
    stop("Validated CNV-expression counts do not match exact-matched plot data.")
  }
  axis_labels <- stats::setNames(
    sprintf("%s\n(n=%d)", state_levels, state_n), state_levels
  )
  statistic_label <- paste0(
    "Kruskal-Wallis ", format_plot_p(statistic_row$kruskal_p_value[[1L]]),
    "\nSpearman rho = ", sprintf("%.3f", statistic_row$spearman_rho[[1L]]),
    "; ", format_plot_p(statistic_row$spearman_p_value[[1L]])
  )
  palette <- c(
    "Focal loss" = "#4C78A8", "Neutral" = "#D9D9D9",
    "Focal gain" = "#E45756"
  )

  plot <- ggplot2::ggplot(
    plot_data, ggplot2::aes(state, expression, fill = state)
  ) +
    ggplot2::geom_violin(
      scale = "width", trim = TRUE, color = "#303030", linewidth = 0.35
    ) +
    ggplot2::geom_boxplot(
      width = 0.12, outlier.shape = NA, fill = "white", linewidth = 0.35
    ) +
    ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
    ggplot2::scale_x_discrete(labels = axis_labels, drop = FALSE) +
    ggplot2::annotate(
      "text", x = Inf, y = Inf, label = statistic_label,
      hjust = 1.05, vjust = 1.25, size = 3.4
    ) +
    ggplot2::labs(
      title = paste(gene, "expression by focal CNV state in", cancer),
      subtitle = "Exact full-sample matches; validated raw Kruskal-Wallis and Spearman statistics",
      x = NULL, y = "Expression - log2(CPM+1)", fill = NULL
    ) +
    pancancer_plot_theme() +
    ggplot2::theme(legend.position = "none")

  new_plot_result(plot, 7, 5.5, as.list(statistic_row[1L, , drop = FALSE]))
}

## Somatic-mutation plots ----------------------------------------------------

.validate_mutation_gene <- function(bundle, gene) {
  if (!is.list(bundle) || !"mutation_frequency" %in% names(bundle)) {
    stop("bundle must contain mutation_frequency.")
  }
  if (!is.character(gene) || length(gene) != 1L || is.na(gene) ||
      !nzchar(trimws(gene))) {
    stop("gene must be one non-empty character value.")
  }
  .require_columns(bundle$mutation_frequency, c("gene", "cancer"),
                   "mutation_frequency")
  gene <- toupper(trimws(gene))
  if (!gene %in% toupper(as.character(bundle$mutation_frequency$gene))) {
    stop("Mutation data are unavailable for gene ", gene, ".")
  }
  gene
}

.prepare_mutation_frequency_plot_data <- function(bundle, gene) {
  gene <- .validate_mutation_gene(bundle, gene)
  .require_columns(
    bundle$mutation_frequency,
    c("cancer", "gene", "profiled_n", "mutated_n", "mutated_pct"),
    "mutation_frequency"
  )
  frequency <- bundle$mutation_frequency[
    toupper(as.character(bundle$mutation_frequency$gene)) == gene,
    , drop = FALSE
  ]
  cancers <- toupper(trimws(as.character(frequency$cancer)))
  if (!nrow(frequency) || anyNA(cancers) || any(!nzchar(cancers)) ||
      anyDuplicated(cancers)) {
    stop("Mutation frequency must contain one row per non-missing cancer cohort.")
  }
  profiled_n <- as.integer(frequency$profiled_n)
  mutated_n <- as.integer(frequency$mutated_n)
  mutated_pct <- as.numeric(frequency$mutated_pct)
  if (anyNA(profiled_n) || anyNA(mutated_n) || any(profiled_n < 0L) ||
      any(mutated_n < 0L | mutated_n > profiled_n) ||
      any(!is.finite(mutated_pct)) || any(mutated_pct < 0 | mutated_pct > 100)) {
    stop("Mutation frequency counts or percentages are invalid.")
  }
  expected_pct <- ifelse(profiled_n > 0L, 100 * mutated_n / profiled_n, NA_real_)
  if (any(profiled_n == 0L) || !isTRUE(all.equal(mutated_pct, expected_pct))) {
    stop("Mutation frequency percentages do not match mutated/profiled counts.")
  }

  data.frame(
    cancer = factor(cancers, levels = cancers),
    profiled_n = profiled_n,
    mutated_n = mutated_n,
    mutated_pct = mutated_pct,
    count_label = paste0(mutated_n, "/", profiled_n),
    stringsAsFactors = FALSE
  )
}

.prepare_mutation_type_plot_data <- function(bundle, gene) {
  gene <- .validate_mutation_gene(bundle, gene)
  if (!"mutation_types" %in% names(bundle)) {
    stop("bundle must contain mutation_types.")
  }
  .require_columns(
    bundle$mutation_types,
    c("cancer", "gene", "mutation_type", "event_n"),
    "mutation_types"
  )
  type_levels <- c(
    "Missense", "Truncating", "Splice", "In-frame", "Synonymous",
    "Other protein-altering", "Other/non-coding"
  )
  type_data <- bundle$mutation_types[
    toupper(as.character(bundle$mutation_types$gene)) == gene,
    , drop = FALSE
  ]
  if (!nrow(type_data)) {
    stop("Mutation type counts are unavailable for gene ", gene, ".")
  }
  cancers <- toupper(trimws(as.character(type_data$cancer)))
  mutation_types <- as.character(type_data$mutation_type)
  event_n <- as.integer(type_data$event_n)
  if (anyNA(cancers) || any(!nzchar(cancers)) ||
      anyNA(mutation_types) || any(!mutation_types %in% type_levels) ||
      anyNA(event_n) || any(event_n <= 0L)) {
    stop("Mutation type counts contain invalid cancer, category, or event values.")
  }
  frequency_cancers <- toupper(as.character(bundle$mutation_frequency$cancer[
    toupper(as.character(bundle$mutation_frequency$gene)) == gene
  ]))
  if (any(!cancers %in% frequency_cancers)) {
    stop("Mutation type counts contain a cancer outside the profiled universe.")
  }

  data.frame(
    cancer = factor(cancers, levels = unique(frequency_cancers)),
    mutation_type = factor(mutation_types, levels = type_levels),
    event_n = event_n,
    stringsAsFactors = FALSE
  )
}

prepare_mutation_expression_plot_data <- function(bundle, gene, cancer) {
  gene <- validate_expression_gene(bundle, gene)
  gene <- .validate_mutation_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  if (!all(c("mutation_universe", "mutation_events") %in% names(bundle))) {
    stop("bundle must contain mutation_universe and mutation_events.")
  }
  .require_columns(
    bundle$mutation_universe,
    c("sample_id", "patient_id", "Cancer"),
    "mutation_universe"
  )
  .require_columns(
    bundle$mutation_events,
    c("gene", "filter", "patient_id", "Cancer", "protein_altering"),
    "mutation_events"
  )
  .require_columns(
    bundle$expression,
    c("sample_id", "patient_id", "Cancer", gene),
    "expression"
  )

  universe_rows <- which(
    toupper(as.character(bundle$mutation_universe$Cancer)) == cancer
  )
  if (!length(universe_rows)) stop("Unknown mutation cancer cohort: ", cancer, ".")
  expression <- pancancer_cnv_expression_patients(bundle$expression)
  match_info <- pancancer_exact_sample_match(bundle$mutation_universe, expression)
  keep <- universe_rows[!is.na(match_info$index[universe_rows])]
  expression_values <- as.numeric(expression[[gene]][match_info$index[keep]])
  finite <- is.finite(expression_values)
  keep <- keep[finite]
  expression_values <- expression_values[finite]

  event_gene <- toupper(as.character(bundle$mutation_events$gene))
  event_cancer <- toupper(as.character(bundle$mutation_events$Cancer))
  exact_pass <- !is.na(bundle$mutation_events$filter) &
    as.character(bundle$mutation_events$filter) == "PASS"
  protein_altering <- !is.na(bundle$mutation_events$protein_altering) &
    as.logical(bundle$mutation_events$protein_altering)
  mutant_patients <- unique(as.character(bundle$mutation_events$patient_id[
    event_gene == gene & event_cancer == cancer & exact_pass & protein_altering
  ]))
  mutant_patients <- mutant_patients[
    !is.na(mutant_patients) & nzchar(mutant_patients)
  ]
  patient_ids <- as.character(bundle$mutation_universe$patient_id[keep])
  result <- data.frame(
    sample_id = as.character(bundle$mutation_universe$sample_id[keep]),
    patient_id = patient_ids,
    group = factor(
      ifelse(patient_ids %in% mutant_patients, "Mutant", "WT"),
      levels = c("WT", "Mutant")
    ),
    expression = expression_values,
    stringsAsFactors = FALSE
  )
  attr(result, "match_audit") <- match_info$audit
  result
}

plot_mutation_frequency <- function(bundle, gene) {
  gene <- .validate_mutation_gene(bundle, gene)
  plot_data <- .prepare_mutation_frequency_plot_data(bundle, gene)

  plot <- ggplot2::ggplot(
    plot_data, ggplot2::aes(cancer, mutated_pct)
  ) +
    ggplot2::geom_col(width = 0.75, fill = "#4C78A8") +
    ggplot2::geom_text(
      ggplot2::aes(label = count_label), vjust = -0.45,
      size = 2.6, color = "#303030"
    ) +
    ggplot2::scale_y_continuous(
      labels = function(value) paste0(value, "%"),
      expand = ggplot2::expansion(mult = c(0, 0.16))
    ) +
    ggplot2::labs(
      title = paste(gene, "somatic-mutation frequency across TCGA cancers"),
      subtitle = paste(
        "Unique patients with a protein-altering exact-PASS event;",
        "labels show mutated/profiled"
      ),
      x = NULL, y = "Patients mutated"
    ) +
    pancancer_plot_theme() +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 55, hjust = 1, vjust = 1),
      legend.position = "none"
    )

  new_plot_result(
    plot, 13, 6.5,
    list(
      gene = gene,
      cancer_n = as.integer(length(unique(as.character(plot_data$cancer)))),
      profiled_n = as.integer(sum(plot_data$profiled_n)),
      mutated_n = as.integer(sum(plot_data$mutated_n))
    )
  )
}

plot_mutation_type <- function(bundle, gene) {
  gene <- .validate_mutation_gene(bundle, gene)
  plot_data <- .prepare_mutation_type_plot_data(bundle, gene)
  palette <- c(
    "Missense" = "#4C78A8", "Truncating" = "#E45756",
    "Splice" = "#72B7B2", "In-frame" = "#F2CF5B",
    "Synonymous" = "#B279A2", "Other protein-altering" = "#F28E2B",
    "Other/non-coding" = "#BAB0AC"
  )

  plot <- ggplot2::ggplot(
    plot_data, ggplot2::aes(cancer, event_n, fill = mutation_type)
  ) +
    ggplot2::geom_col(
      width = 0.78, color = "white", linewidth = 0.15,
      position = ggplot2::position_stack(reverse = TRUE)
    ) +
    ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
    ggplot2::scale_x_discrete(drop = FALSE) +
    ggplot2::scale_y_continuous(
      expand = ggplot2::expansion(mult = c(0, 0.05))
    ) +
    ggplot2::labs(
      title = paste(gene, "somatic-mutation events across TCGA cancers"),
      subtitle = "Retained exact-PASS event counts; multiple events per patient are preserved",
      x = NULL, y = "Retained event count", fill = "Mutation category"
    ) +
    pancancer_plot_theme() +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 55, hjust = 1, vjust = 1)
    )

  new_plot_result(
    plot, 13, 6.5,
    list(
      gene = gene,
      cancer_n = as.integer(length(unique(as.character(plot_data$cancer)))),
      event_n = as.integer(sum(plot_data$event_n))
    )
  )
}

plot_mutation_expression <- function(bundle, gene, cancer) {
  gene <- validate_expression_gene(bundle, gene)
  cancer <- .normalize_plot_cancer(cancer)
  if (!"mutation_expression" %in% names(bundle)) {
    stop("bundle must contain mutation_expression statistics.")
  }
  .require_columns(
    bundle$mutation_expression,
    c("cancer", "gene", "matched_n", "mutant_n", "wt_n",
      "wilcoxon_p_value", "wilcoxon_p_adjusted", "analysis_status", "reason"),
    "mutation_expression"
  )
  statistic_row <- bundle$mutation_expression[
    toupper(as.character(bundle$mutation_expression$gene)) == gene &
      toupper(as.character(bundle$mutation_expression$cancer)) == cancer,
    , drop = FALSE
  ]
  if (nrow(statistic_row) != 1L) {
    stop("Mutation-expression statistics are unavailable for ", gene,
         " in ", cancer, ".")
  }
  analysis_status <- as.character(statistic_row$analysis_status[[1L]])
  if (!identical(analysis_status, "ok")) {
    reason <- as.character(statistic_row$reason[[1L]])
    if (is.na(reason) || !nzchar(reason)) {
      reason <- "mutation_expression_analysis_unavailable"
    }
    stop(reason, call. = FALSE)
  }

  plot_data <- prepare_mutation_expression_plot_data(bundle, gene, cancer)
  group_levels <- c("WT", "Mutant")
  group_n <- as.integer(table(factor(plot_data$group, levels = group_levels)))
  validated_n <- as.integer(c(
    statistic_row$wt_n[[1L]], statistic_row$mutant_n[[1L]]
  ))
  if (!identical(group_n, validated_n) ||
      nrow(plot_data) != as.integer(statistic_row$matched_n[[1L]])) {
    stop("Validated mutation-expression counts do not match exact-matched plot data.")
  }
  raw_p <- as.numeric(statistic_row$wilcoxon_p_value[[1L]])
  adjusted_p <- as.numeric(statistic_row$wilcoxon_p_adjusted[[1L]])
  if (!is.finite(raw_p) || !is.finite(adjusted_p)) {
    stop("Validated mutation-expression P values must be finite when status is ok.")
  }
  axis_labels <- stats::setNames(
    sprintf("%s\n(n=%d)", group_levels, group_n), group_levels
  )
  statistic_label <- paste0(
    "Wilcoxon ", format_plot_p(raw_p),
    "\nBH-adjusted ", format_plot_p(adjusted_p)
  )
  palette <- c("WT" = "#4C78A8", "Mutant" = "#E45756")

  plot <- ggplot2::ggplot(
    plot_data, ggplot2::aes(group, expression, fill = group)
  ) +
    ggplot2::geom_boxplot(
      width = 0.55, outlier.shape = NA, linewidth = 0.4
    ) +
    ggplot2::geom_point(
      ggplot2::aes(color = group), alpha = 0.45, size = 1.1,
      position = ggplot2::position_jitter(width = 0.12, seed = 20260905),
      show.legend = FALSE
    ) +
    ggplot2::annotate(
      "text", x = Inf, y = Inf, label = statistic_label,
      hjust = 1.05, vjust = 1.25, size = 3.4
    ) +
    ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
    ggplot2::scale_color_manual(values = palette, drop = FALSE) +
    ggplot2::scale_x_discrete(labels = axis_labels, drop = FALSE) +
    ggplot2::labs(
      title = paste(gene, "expression by somatic-mutation status in", cancer),
      subtitle = paste(
        "Exact full-sample matches; Mutant requires a protein-altering",
        "exact-PASS event"
      ),
      x = NULL, y = "Expression - log2(CPM+1)", fill = NULL
    ) +
    pancancer_plot_theme() +
    ggplot2::theme(legend.position = "none")

  new_plot_result(plot, 6.5, 5.5, as.list(statistic_row[1L, , drop = FALSE]))
}

build_pancancer_plot <- function(bundle, options) {
  options <- normalize_plot_options(options)

  if (identical(options$analysis, "differential")) {
    cancer <- if (identical(options$view, "single")) options$cancer else NULL
    return(plot_differential(bundle, options$gene, options$view, cancer))
  }
  if (identical(options$analysis, "stage")) {
    return(plot_stage(bundle, options$gene, options$cancer))
  }
  if (identical(options$analysis, "survival")) {
    return(plot_survival(
      bundle, options$gene, options$cancer, options$cutoff,
      options$low, options$high
    ))
  }
  if (identical(options$analysis, "cnv")) {
    if (identical(options$view, "frequency")) {
      return(plot_cnv_frequency(bundle, options$gene))
    }
    return(plot_cnv_expression(bundle, options$gene, options$cancer))
  }
  if (identical(options$analysis, "mutation")) {
    if (identical(options$view, "frequency")) {
      return(plot_mutation_frequency(bundle, options$gene))
    }
    if (identical(options$view, "type")) {
      return(plot_mutation_type(bundle, options$gene))
    }
    return(plot_mutation_expression(bundle, options$gene, options$cancer))
  }

  stop("Unsupported analysis/view pair.")
}
