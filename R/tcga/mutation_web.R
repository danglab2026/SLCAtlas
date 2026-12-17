# Website-only adapter. No access to offline inputs and no file writes on query.
load_slc_mutation <- function(tcga,data_dir="data/TCGA/mutation",code_dir="R/tcga") {
  engine <- new.env(parent=globalenv())
  sys.source(file.path(code_dir,"mutation_plot_helpers.R"),engine)
  for(pkg in c("data.table","ggplot2","ggrepel"))
    if(!requireNamespace(pkg,quietly=TRUE)) stop("Mutation Analysis requires R package: ",pkg)
  read_gzip <- function(name) {
    con <- gzfile(file.path(data_dir,name),"rt")
    on.exit(close(con))
    data.table::as.data.table(utils::read.csv(con,stringsAsFactors=FALSE,check.names=FALSE))
  }
  e <- read_gzip("events.csv.gz")
  u <- read_gzip("patients.csv.gz")
  genes <- data.table::fread(file.path(data_dir,"genes.csv"))$Gene
  stopifnot(length(genes)==378,all(e$filter=="PASS"),!anyDuplicated(u$patient_id))
  expression <- tcga$engine$pancancer_cnv_expression_patients(tcga$bundle$expression)
  u$expression_index <- tcga$engine$pancancer_exact_sample_match(u,expression)$index
  list(engine=engine,bundle=list(events=e,universe=u,genes=genes,expression=expression))
}

slc_mutation_select <- function(m,gene,view,cancer,scope) {
  if(length(scope)!=1 || is.na(scope) || !scope %in% c("protein_altering","all_pass")) stop("Unknown variant scope.")
  if(length(view)!=1 || !view %in% c("frequency","type","position","expression")) stop("Unknown mutation view.")
  if(length(cancer)!=1 || is.na(cancer)) stop("Invalid cancer type.")
  if(view=="expression" && !nzchar(cancer)) stop("Select a cancer type for expression comparison.")
  m$engine$mp_select(m$bundle,gene,if(nzchar(cancer)) cancer else NULL,scope)
}

slc_mutation_query <- function(m,gene,view="frequency",cancer="",scope="protein_altering") {
  s <- slc_mutation_select(m,gene,view,cancer,scope)
  r <- m$engine$mp_plot(m$bundle,s,view)
  t <- r$tables
  list(gene=s$gene,view=view,cancer=if(is.null(s$cancer)) "All cancers" else s$cancer,scope=scope,
    events=as.data.frame(t$events),variants=as.data.frame(t$variants),
    frequency=as.data.frame(t$frequency),types=as.data.frame(t$types),
    statistics=if(is.null(t$statistics)) NULL else t$statistics,
    match_counts=if(is.null(t$match_counts)) NULL else t$match_counts,
    event_n=nrow(t$events),mutated_n=data.table::uniqueN(t$events$patient_id),
    profiled_n=nrow(s$universe),variant_n=nrow(t$variants))
}

slc_mutation_download <- function(m,gene,view="frequency",cancer="",scope="protein_altering",format="png") {
  if(length(format)!=1 || !format %in% c("png","pdf","csv")) stop("Unsupported download format.")
  s <- slc_mutation_select(m,gene,view,cancer,scope)
  r <- m$engine$mp_plot(m$bundle,s,view)
  tmp <- tempfile(fileext=paste0(".",format))
  on.exit(unlink(tmp),add=TRUE)
  if(format=="csv") {
    # Position download is event-level, preserving VAF/sample and all coordinates.
    d <- if(view=="position") {
      keys <- c("gene","chrom","start","end","ref","alt")
      merge(r$tables$events,r$tables$variants[,c(keys,"variant_id"),with=FALSE],by=keys,all.x=TRUE,sort=FALSE)
    } else r$data
    data.table::fwrite(d,tmp,na="",bom=TRUE)
  } else {
    device <- if(format=="pdf") grDevices::pdf else if(requireNamespace("ragg",quietly=TRUE)) ragg::agg_png else grDevices::png
    ggplot2::ggsave(tmp,r$plot,device=device,
      width=if(view=="expression") 6 else 12,height=6,units="in",dpi=160,bg="white")
  }
  if(!file.exists(tmp) || file.info(tmp)$size==0) stop("Result export failed.")
  readBin(tmp,"raw",n=file.info(tmp)$size)
}

slc_mutation_response <- function(res,callback) {
  tryCatch(callback(),error=function(e) {
    res$status <- 400L
    res$serializer <- plumber::serializer_json(auto_unbox=TRUE)
    list(message=conditionMessage(e))
  })
}
