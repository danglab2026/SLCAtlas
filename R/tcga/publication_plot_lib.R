## Helpers for the isolated publication-plot entry point.

.validate_publication_dimension <- function(value, name) {
  if (!is.numeric(value) || length(value) != 1L || is.na(value) ||
      !is.finite(value) || value <= 0) {
    stop(name, " must be one positive finite number.", call. = FALSE)
  }
  value
}

.validate_publication_flag <- function(value, name) {
  if (!is.logical(value) || length(value) != 1L || is.na(value)) {
    stop(name, " must be TRUE or FALSE.", call. = FALSE)
  }
  value
}

.validate_publication_format <- function(value) {
  if (!is.character(value) || length(value) != 1L || is.na(value)) {
    stop("format must be png or pdf.", call. = FALSE)
  }
  value <- tolower(trimws(value))
  if (!value %in% c("png", "pdf")) {
    stop("format must be png or pdf.", call. = FALSE)
  }
  value
}

.validate_publication_output <- function(value) {
  if (is.null(value)) return(NULL)
  if (!is.character(value) || length(value) != 1L || is.na(value) ||
      !nzchar(trimws(value))) {
    stop("output must be NULL or one non-empty character path.", call. = FALSE)
  }
  trimws(value)
}

.publication_significance <- function(p) {
  ifelse(p < 0.0001, "****",
    ifelse(p < 0.001, "***",
      ifelse(p < 0.01, "**", ifelse(p < 0.05, "*", "ns"))))
}

.publication_theme <- function(legend_position = "top") {
  ggplot2::theme_bw(base_size = 14) +
    ggplot2::theme(
      text = ggplot2::element_text(size = 14, colour = "black"),
      axis.text = ggplot2::element_text(colour = "black"),
      axis.text.x = ggplot2::element_text(colour = "black"),
      axis.text.y = ggplot2::element_text(colour = "black"),
      panel.border = ggplot2::element_rect(
        colour = "black", fill = NA, linewidth = 1.1
      ),
      legend.position = legend_position,
      plot.title.position = "plot"
    )
}

.build_publication_geneplot <- function(base_result) {
  plot_data <- base_result$plot$data
  summary <- base_result$summary
  group_n <- table(plot_data$group)
  axis_labels <- c(
    Tumor = sprintf("Tumor\n(n=%d)", group_n[["Tumor"]]),
    Normal = sprintf("Normal\n(n=%d)", group_n[["Normal"]])
  )
  data_range <- range(plot_data$expression, finite = TRUE)
  span <- diff(data_range)
  if (!is.finite(span) || span <= 0) {
    span <- max(1, abs(data_range[[2L]]) * 0.1)
  }
  bracket_y <- data_range[[2L]] + 0.08 * span
  tip_y <- bracket_y - 0.025 * span
  palette <- c(Tumor = "#E45756", Normal = "#4C78A8")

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
    ggplot2::annotate(
      "text", x = 1.5, y = bracket_y + 0.02 * span,
      label = .publication_significance(as.numeric(summary$p_value)),
      colour = "#E45756", vjust = 0, size = 6
    ) +
    ggplot2::scale_fill_manual(values = palette, drop = FALSE) +
    ggplot2::scale_color_manual(values = palette, drop = FALSE) +
    ggplot2::scale_x_discrete(labels = axis_labels) +
    ggplot2::expand_limits(y = bracket_y + 0.14 * span) +
    ggplot2::labs(
      title = paste(summary$gene, "expression in", summary$cancer),
      subtitle = NULL, caption = NULL,
      x = NULL, y = "Expression - log2(CPM+1)", fill = NULL
    ) +
    .publication_theme(legend_position = "none") +
    ggplot2::theme(
      plot.title = ggplot2::element_text(hjust = 0.5)
    )

  .publication_base_api$new_plot_result(plot, 4, 6, summary)
}

.style_publication_result <- function(base_result, analysis, view) {
  supported <-
    (identical(analysis, "differential") && identical(view, "pancancer")) ||
    (identical(analysis, "stage") && identical(view, "stage")) ||
    (identical(analysis, "survival") && identical(view, "survival"))
  if (!supported) {
    stop(
      "This publication entry currently supports differential, stage, and survival plots only.",
      call. = FALSE
    )
  }

  legend_position <- if (identical(analysis, "stage")) "none" else "top"
  plot <- base_result$plot +
    ggplot2::labs(subtitle = NULL, caption = NULL) +
    .publication_theme(legend_position = legend_position)
  if (identical(analysis, "differential") && identical(view, "pancancer")) {
    original_x_text <- base_result$plot$theme$axis.text.x
    plot <- plot + ggplot2::theme(
      axis.text.x = ggplot2::element_text(
        colour = "black", angle = original_x_text$angle,
        hjust = original_x_text$hjust, vjust = original_x_text$vjust
      )
    )
  }

  for (index in seq_along(plot$layers)) {
    layer <- plot$layers[[index]]
    if (!inherits(layer$geom, "GeomText")) next
    size <- layer$aes_params$size
    layer$aes_params$size <- if (is.numeric(size) && length(size) == 1L &&
                                 is.finite(size)) max(size, 4) else 4
    plot$layers[[index]] <- layer
  }

  .publication_base_api$new_plot_result(
    plot, base_result$width, base_result$height, base_result$summary
  )
}

.build_publication_plot <- function(bundle, options) {
  supported <-
    (identical(options$analysis, "differential") &&
       options$view %in% c("single", "pancancer")) ||
    (identical(options$analysis, "stage") && identical(options$view, "stage")) ||
    (identical(options$analysis, "survival") && identical(options$view, "survival"))
  if (!supported) {
    stop(
      "This publication entry currently supports differential, stage, and survival plots only.",
      call. = FALSE
    )
  }
  base_result <- .publication_base_api$build_pancancer_plot(bundle, options)
  if (identical(options$analysis, "differential") &&
      identical(options$view, "single")) {
    return(.build_publication_geneplot(base_result))
  }
  .style_publication_result(base_result, options$analysis, options$view)
}

.run_publication_plot <- function(options, width, height, save = TRUE,
                                  format = "png", output = NULL,
                                  show = TRUE) {
  if (missing(width)) stop("width must be one positive finite number.", call. = FALSE)
  if (missing(height)) stop("height must be one positive finite number.", call. = FALSE)
  width <- .validate_publication_dimension(width, "width")
  height <- .validate_publication_dimension(height, "height")
  save <- .validate_publication_flag(save, "save")
  show <- .validate_publication_flag(show, "show")
  if (!save && !show) stop("At least one of save or show must be TRUE.", call. = FALSE)

  format <- .validate_publication_format(format)
  output <- .validate_publication_output(output)
  options$format <- format
  options$output <- if (is.null(output)) "" else output
  options <- .publication_base_api$normalize_plot_options(options)
  result <- .build_publication_plot(.get_publication_bundle(), options)
  result$width <- width
  result$height <- height

  saved_path <- NULL
  if (save) {
    path <- if (is.null(output)) {
      file.path(
        .publication_output_dir,
        .publication_base_api$default_plot_filename(options)
      )
    } else {
      output
    }
    saved_path <- .publication_base_api$save_pancancer_plot(result, path, format)
  }
  if (show) print(result$plot)
  result["saved_path"] <- list(saved_path)
  invisible(result)
}
