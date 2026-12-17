# DEG selection and expression display share one implementation for preview/PDF.
slc_degs_result <- function(species, dataset, method="droplet", log2fc=4, topn=3,
                            min_pct=5, padj_mode="Custom", padj_cutoff=0.05,
                            data_root="data", figure_type="Standard", query_genes=NULL) {
  if(!figure_type %in% c("Standard","Scaled")) stop("Invalid figure type")
  number <- function(x, lo, hi, label) {
    x <- suppressWarnings(as.numeric(x))
    if(length(x)!=1L || !is.finite(x) || x<lo || x>hi) stop(paste("Invalid",label))
    x
  }
  log2fc <- number(log2fc,0,5,"Log2FC cutoff")
  topn <- number(topn,1,30,"Top N"); if(topn!=floor(topn)) stop("Top N must be an integer")
  min_pct <- number(min_pct,1,100,"minimum percent expressed")
  if(!padj_mode %in% c("Default","Custom")) stop("Invalid adjusted P-value mode")
  if(padj_mode=="Custom") {
    padj_cutoff <- number(padj_cutoff,0.0001,0.05,"adjusted P-value cutoff")
    if(!padj_cutoff %in% c(.05,.01,.001,.0001)) stop("Unsupported adjusted P-value cutoff")
  }
  m <- read_slc_marker_data(species,dataset,method,data_root)
  if(is.null(m)) stop("Marker data not found")
  m$cluster <- as.character(m$cluster)
  if(anyDuplicated(m[c("gene","cluster")])) stop("Duplicate marker gene/group records")
  keep <- is.finite(m$avg_log2FC) & m$avg_log2FC>log2fc &
    is.finite(m$pct.1) & m$pct.1>=min_pct/100
  if(padj_mode=="Custom") keep <- keep & is.finite(m$p_val_adj) & m$p_val_adj<padj_cutoff
  selected <- m[keep,,drop=FALSE]
  selected <- selected[order(selected$cluster,-selected$avg_log2FC,selected$gene),,drop=FALSE]
  selected <- selected[ave(seq_len(nrow(selected)),selected$cluster,FUN=seq_along)<=topn,,drop=FALSE]
  if(!nrow(selected) && is.null(query_genes)) stop("No genes match these filters. Try lowering the cutoffs.")
  selected$rank <- ave(seq_len(nrow(selected)),selected$cluster,FUN=seq_along)
  registry <- sw_registry(data_root)
  sp <- if(species=="Macaca fascicularis") "macaca_fascicularis" else tolower(species)
  norm <- function(x) tolower(gsub("[ _]+"," ",trimws(x)))
  row <- registry[registry$species==sp & norm(registry$label)==norm(dataset) &
    (registry$species!="mouse" | registry$method==method),,drop=FALSE]
  if(nrow(row)!=1L) stop("No unambiguous expression dataset matches this marker dataset")
  d <- data.table::fread(file.path(row$dir,"dotplot.tsv"),data.table=FALSE)
  d <- d[d$group_by==row$group_by,,drop=FALSE]
  if(anyDuplicated(d[c("gene","group")])) stop("Duplicate expression gene/group records")
  d$color_value <- log10(d$avg_expression+1)
  d$scaled_value <- ave(d$color_value,d$gene,FUN=function(v) {
    if(length(v)<2L || sd(v)==0) return(rep(0,length(v)))
    pmax(-2.5,pmin(2.5,as.numeric(scale(v))))
  })
  if(!is.null(query_genes)) {
    if(length(query_genes)!=1L || nchar(query_genes)>5000 || grepl("[;\n\r，]",query_genes) || grepl(",$",trimws(query_genes)))
      stop("Separate gene symbols with English commas, for example SLC2A1,SLC8A1.")
    requested <- unique(trimws(strsplit(query_genes,",",fixed=TRUE)[[1]]))
    if(!length(requested) || any(!nzchar(requested)) || length(requested)>100) stop("Enter 1 to 100 comma-separated gene symbols.")
    available <- unique(d$gene)
    if(anyDuplicated(toupper(available))) stop("Ambiguous gene symbols in expression data")
    matched <- match(toupper(requested),toupper(available))
    if(anyNA(matched)) stop(paste("Genes not available in this dataset:",paste(requested[is.na(matched)],collapse=", ")))
    requested <- available[matched]
    grid <- d[d$gene %in% requested,c("gene","group"),drop=FALSE]
    names(grid)[2] <- "cluster"
    selected <- merge(grid,m,by=c("gene","cluster"),all.x=TRUE,sort=FALSE)
    selected <- selected[order(match(selected$gene,requested),selected$cluster),,drop=FALSE]
    selected$rank <- NA_integer_
  }
  idx <- match(paste(selected$gene,selected$cluster,sep="\r"),paste(d$gene,d$group,sep="\r"))
  selected$avg_expression <- d$avg_expression[idx]
  selected$color_value <- d$color_value[idx]
  selected$scaled_value <- d$scaled_value[idx]
  selected$pct_expressed <- d$pct_expressed[idx]
  selected$expression_available <- !is.na(idx)
  selected$marker_percent <- 100*selected$pct.1
  selected$reference_percent <- 100*selected$pct.2
  genes <- unique(selected$gene)
  plotted <- d[d$gene %in% genes,,drop=FALSE]
  if(!nrow(plotted)) stop("Expression data are unavailable for the selected genes")
  mi <- match(paste(plotted$gene,plotted$group,sep="\r"),paste(m$gene,m$cluster,sep="\r"))
  plotted$avg_log2FC <- m$avg_log2FC[mi]
  plotted$display_value <- if(figure_type=="Scaled") plotted$scaled_value else plotted$color_value
  expression_label <- if(figure_type=="Scaled") "Scaled expression" else "Expression"
  plotted$hover <- paste0("Gene: ",plotted$gene,"\n",row$group_label,": ",plotted$group,
    "\nLog2FC: ",ifelse(is.na(plotted$avg_log2FC),"Not reported",sprintf("%.2f",plotted$avg_log2FC)),
    "\nPercent expressed: ",sprintf("%.1f%%",plotted$pct_expressed),
    "\n",expression_label,": ",sprintf("%.1f",plotted$display_value))
  # Complete expression profiles of selected genes, including non-selected groups.
  plotted$gene <- factor(plotted$gene,levels=rev(genes))
  plotted$group <- factor(plotted$group,levels=unique(d$group[order(d$group_order)]))
  p <- ggplot2::ggplot(plotted,ggplot2::aes(x=group,y=gene,text=hover))+
    ggplot2::geom_point(ggplot2::aes(size=pct_expressed,color=display_value))+
    ggplot2::scale_size_area(name="Percent Expressed",limits=c(0,100),breaks=c(0,25,50,75,100),max_size=8)+
    ggplot2::scale_color_gradientn(colors=c("#313695","#4575B4","#66BD63","#FEE08B","#F4C542"),
      limits=if(figure_type=="Scaled") c(-2.5,2.5) else c(0,max(.01,plotted$color_value)),name=expression_label)+
    ggplot2::labs(x=NULL,y=NULL)+ggplot2::theme_classic(base_size=14)+
    ggplot2::theme(axis.text=ggplot2::element_text(color="black"),
      axis.text.x=ggplot2::element_text(angle=45,hjust=1),axis.line=ggplot2::element_blank(),
      panel.border=ggplot2::element_rect(colour="black",fill=NA,linewidth=1.5))
  missing <- unique(paste(selected$gene[is.na(idx)],selected$cluster[is.na(idx)],sep=" / "))
  list(plot=p,table=selected[,c("cluster","rank","gene","avg_log2FC","marker_percent",
    "reference_percent","p_val_adj","avg_expression","color_value","scaled_value","expression_available")],
    warning=if(length(missing)) paste("Expression records unavailable for:",paste(missing,collapse=", ")) else "")
}
