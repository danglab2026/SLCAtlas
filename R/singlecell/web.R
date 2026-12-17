# Website runtime: only TSV/JSON and precomputed PDFs, never Seurat or source RDS.
sw_species <- c(human="Human",mouse="Mouse",macaca_fascicularis="Crab-eating macaque",
 zebrafish="Zebrafish",microcebus="Microcebus",cat="Cat",pangolin="Pangolin",tiger="Tiger",
 deer="Deer",dog="Dog",duck="Duck",goat="Goat",hamster="Hamster",lizard="Lizard",pigeon="Pigeon",rabbit="Rabbit")

sw_registry <- function(data_root="data") {
  human<-list.dirs(file.path(data_root,"SingleCell_PDF"),recursive=FALSE,full.names=TRUE)
  other_root<-file.path(data_root,"SingleCell_NonHuman")
  families<-list.dirs(other_root,recursive=FALSE,full.names=TRUE)
  dirs<-c(human,unlist(lapply(families,list.dirs,recursive=FALSE,full.names=TRUE)))
  rows<-lapply(dirs,function(dir){
    if(!all(file.exists(file.path(dir,c("features.tsv","dotplot.tsv","groups.tsv"))))) return(NULL)
    is_human<-dir %in% human
    family<-if(is_human) "human" else basename(dirname(dir))
    species<-if(startsWith(family,"mouse_")) "mouse" else family
    if(!species %in% names(sw_species)) return(NULL)
    id<-if(is_human) basename(dir) else paste(family,basename(dir),sep="__")
    atlas<-id=="human_atlas" || basename(dir)=="All_Tissue"
    label<-if(atlas) "All tissue" else gsub("_"," ",sub("^(human_|TS_|Seurat4[.]0_|facs_|droplet_)","",basename(dir)))
    label<-sub("^(facs|droplet) ","",label)
    data.frame(id=id,species=species,species_label=unname(sw_species[species]),
      method=if(startsWith(family,"mouse_")) sub("mouse_","",family) else "",
      label=label,group_by=if(atlas) "tissue" else "cell_type",
      group_label=if(atlas) "Tissue" else "Cell type",dir=dir)
  })
  d<-as.data.frame(data.table::rbindlist(rows))
  if(!nrow(d) || anyDuplicated(d$id)) stop("No valid single-cell registry or duplicate IDs")
  d[order(match(d$species,names(sw_species)),d$method,d$group_by!="tissue",d$label),]
}

sw_dataset <- function(registry,id) {
  if(length(id)!=1L || !id %in% registry$id) stop("Unknown single-cell dataset.")
  registry[registry$id==id,,drop=FALSE]
}

sw_features <- function(row) data.table::fread(file.path(row$dir,"features.tsv"),data.table=FALSE)

sw_validate_genes <- function(input,available,catalogue) {
  if(length(input)!=1L || nchar(input)>5000) stop("Enter a comma-separated gene list (up to 100 genes).")
  genes<-unique(trimws(strsplit(input,",",fixed=TRUE)[[1]]))
  if(!length(genes) || any(!nzchar(genes)) || grepl(",$",trimws(input))) stop("Enter a gene name in every comma-separated position.")
  if(length(genes)>100) stop("Please submit no more than 100 genes at once.")
  errors<-character()
  for(g in genes) {
    if(g %in% available) next
    if(g %in% catalogue) errors<-c(errors,paste0(g,": known SLC gene, but not available in this dataset.")) else {
      case<-catalogue[tolower(catalogue)==tolower(g)]
      if(length(case)) errors<-c(errors,paste0(g,": check capitalization; use ",paste(case,collapse=", "),".")) else {
        distances<-as.numeric(utils::adist(g,catalogue,ignore.case=TRUE))
        suggestions<-head(catalogue[order(distances)][sort(distances)<=2],3)
        errors<-c(errors,paste0(g,": not found in this species SLC catalogue. Check spelling.",
          if(length(suggestions)) paste0(" Possible matches: ",paste(suggestions,collapse=", "),".") else ""))
      }
    }
  }
  if(length(errors)) stop(paste(errors,collapse="\n"),call.=FALSE)
  genes
}

sw_selection <- function(registry,id,input) {
  row<-sw_dataset(registry,id); ft<-sw_features(row)
  # Index all species symbols, including genes missing in this specific tissue.
  same<-registry[registry$species==row$species,,drop=FALSE]
  catalogue<-unique(unlist(lapply(seq_len(nrow(same)),function(i) sw_features(same[i,,drop=FALSE])$gene)))
  genes<-sw_validate_genes(input,ft$gene[ft$available %in% TRUE],catalogue)
  list(row=row,genes=genes,features=ft)
}

sw_query <- function(registry,id,gene) {
  s<-sw_selection(registry,id,gene)
  if(length(s$genes)!=1L) stop("Select one gene.")
  r<-s$row; key<-r$group_by
  manifest_path <- file.path(r$dir,"manifest.json")
  manifest <- if(file.exists(manifest_path)) jsonlite::read_json(manifest_path,simplifyVector=TRUE) else list()
  # Only an explicit offline capability permits a query without UMAP assets.
  # Missing files in an ordinary dataset remain errors rather than hidden failures.
  if(identical(manifest$umap_available,FALSE))
    return(list(gene=s$genes,species=r$species,dataset=r$label,umap_available=FALSE,
                dimplot=NA_character_,legend=NA_character_,featureplot=NA_character_))
  paths<-file.path(r$dir,c(paste0("dimplot/",key,".pdf"),paste0("dimplot/",key,"_legend.pdf"),paste0("featureplot/",s$genes,".pdf")))
  if(!all(file.exists(paths))) stop("Precomputed PDF is unavailable for this selection.")
  urls<-vapply(paths,function(p) paste0("/assets/",paste(vapply(strsplit(sub("^data/","",p),"/",fixed=TRUE)[[1]],utils::URLencode,character(1),reserved=TRUE),collapse="/")),character(1))
  list(gene=s$genes,species=r$species,dataset=r$label,umap_available=TRUE,
       dimplot=unname(urls[1]),legend=unname(urls[2]),featureplot=unname(urls[3]))
}

sw_dotplot <- function(table,genes,scaled=FALSE) {
  d<-table[table$gene %in% genes,,drop=FALSE]
  if(!nrow(d) || length(unique(d$group_by))!=1L || anyDuplicated(d[c("gene","group")])) stop("Invalid gene/group table")
  groups<-unique(d$group[order(d$group_order)])
  # Keep the original single-line, 45 degree x-axis text. The left margin
  # still adapts to long labels, while the bottom margin stays compact so a
  # single-gene panel is not compressed into a line.
  group_labels <- gsub("_", " ", groups, fixed = TRUE)
  names(group_labels) <- groups
  d$group<-factor(d$group,levels=groups); d$gene<-factor(d$gene,levels=rev(genes))
  d$value<-if(scaled) d$scaled_expression else d$color_value
  if(any(!is.finite(d$value))) stop("Expression values are unavailable.")
  limits<-if(scaled) c(-2.5,2.5) else c(0,max(0.01,d$value))
  p<-ggplot2::ggplot(d,ggplot2::aes(x=group,y=gene))+
    ggplot2::geom_point(ggplot2::aes(size=pct_expressed,color=value))+
    ggplot2::scale_size_area(name="Percent\nExpressed",limits=c(0,100),breaks=c(0,25,50,75,100),max_size=8)+
    ggplot2::scale_color_gradientn(colors=c("#313695","#4575B4","#66BD63","#FEE08B","#F4C542"),limits=limits,
      name=if(scaled) "Scaled Average\nExpression" else "Average\nExpression")+
    ggplot2::scale_x_discrete(labels=group_labels, drop=FALSE)+
    ggplot2::coord_cartesian(clip="off")+
    ggplot2::theme_classic(base_size=16)+ggplot2::labs(x=NULL,y=NULL)+
    ggplot2::theme(plot.title=ggplot2::element_text(size=16,face="bold",hjust=0.5),
      axis.text=ggplot2::element_text(color="black",size=12),axis.text.x=ggplot2::element_text(angle=45,hjust=1),
      axis.line=ggplot2::element_blank(),panel.border=ggplot2::element_rect(colour="black",fill=NA,linewidth=1.5),
      plot.margin=ggplot2::margin(t=8,r=16,b=8,
        l=min(120,20+max(0,max(nchar(group_labels))-12)*2.5),unit="pt"),
      legend.position="top",legend.title=ggplot2::element_text(size=10),legend.text=ggplot2::element_text(size=9),
      legend.key.size=grid::unit(.4,"cm"),legend.spacing.y=grid::unit(.1,"cm"))+ 
    ggplot2::guides(color=ggplot2::guide_colorbar(title.position="left",barwidth=grid::unit(3,"cm"),order=1),
      size=ggplot2::guide_legend(order=2))
  longest<-max(nchar(group_labels))
  list(plot=p,width=max(7,2.1+length(groups)*.42),
       height=max(4.2,2.1+length(genes)*.35+
         min(4.5,longest*.045+max(0,longest-40)*.07)))
}

sw_dot_custom_dimensions <- function(width=NULL,height=NULL) {
  absent <- function(x) is.null(x) || !length(x) || all(is.na(x)) ||
    (length(x)==1L && !nzchar(trimws(as.character(x))))
  width_absent <- absent(width); height_absent <- absent(height)
  if(width_absent && height_absent) return(NULL)
  if(width_absent || height_absent) stop("Custom figure width and height must be provided together.")
  width <- suppressWarnings(as.numeric(width)); height <- suppressWarnings(as.numeric(height))
  if(length(width)!=1L || length(height)!=1L || !is.finite(width) || !is.finite(height))
    stop("Custom figure width and height must be finite numbers.")
  if(width<6 || width>30) stop("Custom figure width must be between 6 and 30 inches.")
  if(height<2 || height>20) stop("Custom figure height must be between 2 and 20 inches.")
  list(width=width,height=height)
}

sw_dot_size <- function(plot_info,width=NULL,height=NULL) {
  custom <- sw_dot_custom_dimensions(width,height)
  if(is.null(custom)) return(list(width=plot_info$width,height=plot_info$height,custom=FALSE))
  list(width=custom$width,height=custom$height,custom=TRUE)
}

# Raster previews need a little more vertical room than the compact PDF.  The
# PDF dimensions remain unchanged; this minimum only prevents a single-gene
# plot's panel from collapsing when the browser scales the PNG to its width.
sw_dot_preview_height <- function(plot_info, size=sw_dot_size(plot_info), min_height = 4.8) {
  if(size$custom) size$height else max(size$height, min_height)
}

.sw_dot_cache <- new.env(parent=emptyenv())
.sw_dot_cache_order <- character()
.sw_dot_cache_limit <- 16L

sw_dot_cache_key <- function(registry, id, input, scaled = FALSE, width=NULL, height=NULL) {
  # Validate and canonicalise the same way as the plotting path so that
  # equivalent comma-separated input does not create duplicate entries.
  s <- sw_selection(registry, id, input)
  custom <- sw_dot_custom_dimensions(width,height)
  size_key <- if(is.null(custom)) "default" else paste(format(custom$width,trim=TRUE),format(custom$height,trim=TRUE),sep="x")
  paste(id, paste(s$genes, collapse = ","), as.logical(scaled), size_key, sep = "|")
}

sw_dot_artifact <- function(registry, id, input, scaled = FALSE, width=NULL, height=NULL) {
  key <- sw_dot_cache_key(registry, id, input, scaled, width, height)
  if (exists(key, envir = .sw_dot_cache, inherits = FALSE)) {
    .sw_dot_cache_order <<- c(key, setdiff(.sw_dot_cache_order, key))
    return(get(key, envir = .sw_dot_cache, inherits = FALSE))
  }

  # Build the ggplot once, then materialise both the downloadable PDF and the
  # browser preview from the same object. This avoids two expensive TSV reads
  # and plot builds when the page requests both representations.
  s <- sw_selection(registry, id, input)
  d <- data.table::fread(file.path(s$row$dir, "dotplot.tsv"), data.table = FALSE)
  d <- d[d$group_by == s$row$group_by, , drop = FALSE]
  p <- sw_dotplot(d, s$genes, scaled)
  size <- sw_dot_size(p,width,height)

  pdf_path <- tempfile(fileext = ".pdf")
  png_path <- tempfile(fileext = ".png")
  on.exit(unlink(c(pdf_path, png_path)), add = TRUE)
  ggplot2::ggsave(pdf_path, p$plot, width = size$width, height = size$height,
                  device = "pdf", limitsize = FALSE)
  # A moderate-resolution PNG is only used for in-page preview. The original
  # PDF remains available through the download buttons. Give the preview a
  # slightly taller canvas so the single-gene panel is not compressed to a
  # line by the large rotated x-axis labels.
  ggplot2::ggsave(png_path, p$plot, width = size$width,
                  height = sw_dot_preview_height(p,size),
                  units = "in", dpi = 160, device = "png", limitsize = FALSE)
  artifact <- list(
    pdf = readBin(pdf_path, "raw", file.info(pdf_path)$size),
    png = readBin(png_path, "raw", file.info(png_path)$size)
  )
  assign(key, artifact, envir = .sw_dot_cache)
  .sw_dot_cache_order <<- c(key, setdiff(.sw_dot_cache_order, key))
  while (length(.sw_dot_cache_order) > .sw_dot_cache_limit) {
    old <- tail(.sw_dot_cache_order, 1L)
    .sw_dot_cache_order <<- head(.sw_dot_cache_order, -1L)
    if (exists(old, envir = .sw_dot_cache, inherits = FALSE)) rm(list = old, envir = .sw_dot_cache)
  }
  artifact
}

sw_dot_bytes <- function(registry, id, input, scaled = FALSE, width=NULL, height=NULL) {
  sw_dot_artifact(registry, id, input, scaled, width, height)$pdf
}

sw_dot_preview_bytes <- function(registry, id, input, scaled = FALSE, width=NULL, height=NULL) {
  sw_dot_artifact(registry, id, input, scaled, width, height)$png
}

sw_dot_png_bytes <- function(registry,id,input,scaled=FALSE,width=NULL,height=NULL) {
  s<-sw_selection(registry,id,input)
  d<-data.table::fread(file.path(s$row$dir,"dotplot.tsv"),data.table=FALSE)
  d<-d[d$group_by==s$row$group_by,,drop=FALSE]
  p<-sw_dotplot(d,s$genes,scaled); size<-sw_dot_size(p,width,height)
  tmp<-tempfile(fileext=".png"); on.exit(unlink(tmp),add=TRUE)
  ggplot2::ggsave(tmp,p$plot,width=size$width,height=size$height,units="in",dpi=300,
    device="png",bg="white",limitsize=FALSE)
  readBin(tmp,"raw",file.info(tmp)$size)
}
