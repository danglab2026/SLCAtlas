# api.R
# ==============================================================================
# 1. 库加载
# ==============================================================================
library(plumber)
library(dplyr)
library(ggplot2)
library(jsonlite)
library(stringr)
library(patchwork)
library(ggpubr)
library(forcats)
library(tidyr)
library(plotly) 

source("slc_helpers.R")

# ==============================================================================
# 2. 全局数据加载
# ==============================================================================
print(">>> [Init] Loading TCGA Analysis Data...")
tcga <- load_slc_tcga()
mutation <- load_slc_mutation(tcga)

print(">>> [Init] Loading SLC Gene Catalogue...")
slc_catalogue <- load_slc_catalogue("data/SLC_list_enriched.xlsx")
singlecell_registry <- sw_registry()

#* @get /singlecell/options
#* @serializer json list(auto_unbox=TRUE, na="null")
function() singlecell_registry[,setdiff(names(singlecell_registry),"dir"),drop=FALSE]

#* @get /singlecell/genes
#* @serializer json list(auto_unbox=TRUE, na="null")
function(dataset="",res) {
  tryCatch({
    row<-sw_dataset(singlecell_registry,dataset); ft<-sw_features(row)
    list(genes=I(ft$gene[ft$available %in% TRUE]))
  },error=function(e){res$status<-400; list(message=conditionMessage(e))})
}

#* @get /singlecell/query
#* @serializer json list(auto_unbox=TRUE, na="null")
function(dataset="",gene="",res) {
  tryCatch(sw_query(singlecell_registry,dataset,gene),
    error=function(e){res$status<-400; list(message=conditionMessage(e))})
}

#* @get /singlecell/dotplot
#* @serializer contentType list(type="application/pdf")
function(dataset="",genes="",scaled="false",width="",height="",res) {
  tryCatch({
    if(!scaled %in% c("true","false")) stop("Invalid figure type")
    sw_dot_bytes(singlecell_registry,dataset,genes,scaled=="true",width,height)
  },error=function(e){
    res$status<-400;res$serializer<-plumber::serializer_json(auto_unbox=TRUE)
    list(message=conditionMessage(e))
  })
}

#* @get /singlecell/dotplot_preview
#* @serializer contentType list(type="image/png")
function(dataset="",genes="",scaled="false",width="",height="",res) {
  tryCatch({
    if(!scaled %in% c("true","false")) stop("Invalid figure type")
    sw_dot_preview_bytes(singlecell_registry,dataset,genes,scaled=="true",width,height)
  },error=function(e){
    res$status<-400;res$serializer<-plumber::serializer_json(auto_unbox=TRUE)
    list(message=conditionMessage(e))
  })
}

#* @get /singlecell/dotplot_png
#* @serializer contentType list(type="image/png")
function(dataset="",genes="",scaled="false",width="",height="",res) {
  tryCatch({
    if(!scaled %in% c("true","false")) stop("Invalid figure type")
    sw_dot_png_bytes(singlecell_registry,dataset,genes,scaled=="true",width,height)
  },error=function(e){
    res$status<-400;res$serializer<-plumber::serializer_json(auto_unbox=TRUE)
    list(message=conditionMessage(e))
  })
}

# ==============================================================================
# 3. 辅助函数
# ==============================================================================

# --- A. 数据读取 ---
get_marker_data <- function(species, dataset, method = "droplet") {
  read_slc_marker_data(species, dataset, method, data_root = "data")
}

# --- B. 高清 PNG 输出 (用于 Pan Cancer 网页显示) ---
save_high_res_plot <- function(plot_obj, width_px, height_px) {
  tmp <- tempfile(fileext = ".png")
  # 自动缩放像素以适应 300 DPI (约为 4.16 倍)
  scale_factor <- 300 / 72 
  png(tmp, width = as.numeric(width_px) * scale_factor, height = as.numeric(height_px) * scale_factor, res = 300)
  print(plot_obj)
  dev.off()
  readBin(tmp, "raw", n = file.info(tmp)$size)
}

# --- C. PDF 输出 (用于下载按钮) ---
save_pdf_plot <- function(plot_obj, width_px, height_px) {
  tmp <- tempfile(fileext = ".pdf")
  # 将像素转换为英寸 (假设 72 dpi)
  pdf(tmp, width = as.numeric(width_px)/72, height = as.numeric(height_px)/72)
  print(plot_obj)
  dev.off()
  readBin(tmp, "raw", n = file.info(tmp)$size)
}

# ==============================================================================
# 4. CORS 过滤器
# ==============================================================================
#* @filter cors
function(res) {
  res$setHeader("Access-Control-Allow-Origin", "*")
  res$setHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
  res$setHeader("Access-Control-Allow-Headers", "Content-Type")
  plumber::forward()
}

# ==============================================================================
# 5. 通用接口
# ==============================================================================

#* @get /health
function() list(status = "OK")

# --- 获取数据集列表 ---
#* @get /meta/datasets
#* @param species
#* @param method
function(species, method = "droplet") {
  list_slc_datasets(species, method, data_root = "data")
}

# --- 获取可搜索的 SLC 基因与别名 ---
#* @get /meta/gene-options
function() {
  options <- data.frame(gene = slc_catalogue$Gene, stringsAsFactors = FALSE)
  options$aliases <- I(lapply(slc_catalogue$Alias, split_slc_aliases))
  options
}

# --- 获取单个 SLC 基因信息 ---
#* @get /meta/gene-info
#* @param gene Canonical SLC gene symbol or exact alias
function(gene = "") {
  record <- resolve_slc_gene(gene, slc_catalogue)
  if (is.null(record)) {
    return(list(
      found = jsonlite::unbox(FALSE),
      message = jsonlite::unbox("SLC gene or alias not found.")
    ))
  }

  list(
    found = jsonlite::unbox(TRUE),
    gene = jsonlite::unbox(record$Gene[[1]]),
    name = jsonlite::unbox(record$Name[[1]]),
    ensembl_id = jsonlite::unbox(record[["Ensembl ID"]][[1]]),
    hgnc_id = jsonlite::unbox(record[["HGNC ID"]][[1]]),
    alias = jsonlite::unbox(record$Alias[[1]]),
    summary = jsonlite::unbox(record$Summary[[1]])
  )
}

# --- 获取 KEGG 列表 ---
#* @get /meta/kegg_list
function() {
  files <- list.files("./data/KEGG", pattern = "\\.pdf$")
  names <- str_replace(files, "KEGGpathway_activity_heatmap_", "")
  names <- str_replace(names, "\\.pdf", "")
  return(names)
}

# ==============================================================================
# 6. Gene Query 模块 (交互式数据)
# ==============================================================================

# --- [Display] DEGs: 返回 JSON ---
# 【修复点】使用 contentType application/json 并强制 force=TRUE 避免报错
#* @get /plot/bubble_degs_json
#* @serializer contentType list(type="application/json")
#* @param species
#* @param dataset
#* @param method
#* @param log2fc
#* @param topn
function(species, dataset, method="droplet", log2fc=4, topn=3,
         min_pct=5, padj_mode="Custom", padj_cutoff=0.05, figure_type="Standard") {
  tryCatch({
    result <- slc_degs_result(species,dataset,method,log2fc,topn,min_pct,padj_mode,padj_cutoff,figure_type=figure_type)
    fig <- plotly_build(ggplotly(result$plot,tooltip="text"))$x
    fig$table <- result$table
    fig$warning <- result$warning
    jsonlite::toJSON(fig,auto_unbox=TRUE,force=TRUE,na="null",digits=NA)
  },error=function(e) jsonlite::toJSON(list(error=conditionMessage(e)),auto_unbox=TRUE))
}

# --- [Display] Specific Query: 返回 JSON ---
#* @get /plot/bubble_specific_json
#* @serializer contentType list(type="application/json")
#* @param species
#* @param dataset
#* @param method
#* @param genes
function(species, dataset, method="droplet", genes, figure_type="Standard") {
  tryCatch({
    result <- slc_degs_result(species,dataset,method,query_genes=genes,figure_type=figure_type)
    fig <- plotly_build(ggplotly(result$plot,tooltip="text"))$x
    fig$table <- result$table
    fig$warning <- result$warning
    jsonlite::toJSON(fig,auto_unbox=TRUE,force=TRUE,na="null",digits=NA)
  },error=function(e) jsonlite::toJSON(list(error=conditionMessage(e)),auto_unbox=TRUE))
}

# ==============================================================================
# 7. Gene Query 模块 (PDF 下载)
# ==============================================================================

# --- [Download] DEGs ---
#* @get /download/bubble_degs
#* @serializer contentType list(type="application/pdf")
#* @param species
#* @param dataset
#* @param method
#* @param log2fc
#* @param topn
#* @param width
#* @param height
function(species, dataset, method="droplet", log2fc=4, topn=3, width=1000, height=800,
         min_pct=5, padj_mode="Custom", padj_cutoff=0.05, figure_type="Standard", res) {
  tryCatch({
    result <- slc_degs_result(species,dataset,method,log2fc,topn,min_pct,padj_mode,padj_cutoff,figure_type=figure_type)
    save_pdf_plot(result$plot,width,height)
  },error=function(e) {
    res$status <- 400L
    res$serializer <- plumber::serializer_json(auto_unbox=TRUE)
    list(message=conditionMessage(e))
  })
}

# --- [Download] Specific Query ---
#* @get /download/bubble_specific
#* @serializer contentType list(type="application/pdf")
#* @param species
#* @param dataset
#* @param method
#* @param genes
#* @param width
#* @param height
function(species, dataset, method="droplet", genes, width=1000, height=800, figure_type="Standard", res) {
  tryCatch({
    result <- slc_degs_result(species,dataset,method,query_genes=genes,figure_type=figure_type)
    save_pdf_plot(result$plot,width,height)
  },error=function(e) {
    res$status <- 400L
    res$serializer <- plumber::serializer_json(auto_unbox=TRUE)
    list(message=conditionMessage(e))
  })
}

# ==============================================================================
# 8. TCGA Analysis
#* @get /check_gene
function(gene_name = "") {
  list(found = jsonlite::unbox(slc_tcga_gene_available(tcga, slc_catalogue, gene_name)))
}

#* @get /tcga/mutation/options
function() {
  list(genes=unname(mutation$bundle$genes),cancers=sort(unique(mutation$bundle$universe$Cancer)))
}

#* @get /tcga/mutation/query
#* @serializer json list(auto_unbox=TRUE, na="null")
function(res,gene_name="SLC22A12",view="frequency",cancer="",scope="protein_altering") {
  slc_mutation_response(res,function() slc_mutation_query(mutation,gene_name,view,cancer,scope))
}

#* @get /tcga/mutation/plot
#* @serializer contentType list(type="image/png")
function(res,gene_name="SLC22A12",view="frequency",cancer="",scope="protein_altering") {
  slc_mutation_response(res,function() slc_mutation_download(mutation,gene_name,view,cancer,scope,"png"))
}

#* @get /tcga/mutation/download
#* @serializer contentType list(type="application/octet-stream")
function(res,gene_name="SLC22A12",view="frequency",cancer="",scope="protein_altering",format="pdf") {
  slc_mutation_response(res,function() {
    bytes <- slc_mutation_download(mutation,gene_name,view,cancer,scope,format)
    res$serializer <- plumber::serializer_content_type(type=switch(format,
      pdf="application/pdf",png="image/png",csv="text/csv; charset=utf-8"))
    bytes
  })
}

#* @get /tcga/options
function() {
  list(
    genes = unname(intersect(slc_catalogue$Gene,
      tcga$bundle$expression_genes$gene[tcga$bundle$expression_genes$available])),
    cancers = tcga$bundle$tumor_normal[, c("cancer", "tumor_n", "normal_n", "diy_enabled")],
    stage_cancers = split(
      tcga$bundle$stage$cancer[tcga$bundle$stage$analysis_status %in% "ok"],
      tcga$bundle$stage$gene[tcga$bundle$stage$analysis_status %in% "ok"]
    )
  )
}

#* @get /tcga/plot
#* @serializer contentType list(type="image/png")
function(res, gene_name = "", view = "pancancer", cancer = "",
         cutoff = "Median", low = 25, high = 75) {
  slc_tcga_response(tcga, slc_catalogue, res, gene_name, view, cancer, cutoff, low, high)
}

#* @get /tcga/download
#* @serializer contentType list(type="application/pdf")
function(res, gene_name = "", view = "pancancer", cancer = "",
         cutoff = "Median", low = 25, high = 75) {
  slc_tcga_response(tcga, slc_catalogue, res, gene_name, view, cancer, cutoff, low, high, "pdf")
}

# Compatibility routes for existing links; use the same new pan-cancer renderer.
#* @get /pancancer_plot_img
#* @serializer contentType list(type="image/png")
function(res, gene_name = "") {
  slc_tcga_response(tcga, slc_catalogue, res, gene_name)
}

#* @get /download/pancancer
#* @serializer contentType list(type="application/pdf")
function(res, gene_name = "") {
  slc_tcga_response(tcga, slc_catalogue, res, gene_name, format = "pdf")
}
