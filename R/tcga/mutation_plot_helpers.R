# Pure mutation preparation and plotting helpers. No I/O on source.
mp_qualifying <- function(x) {
  !is.na(x) & grepl(paste(c("missense_variant", "frameshift", "stop_gained", "stop_lost",
    "start_lost", "splice_acceptor_variant", "splice_donor_variant",
    "inframe_insertion", "inframe_deletion", "protein_altering_variant"), collapse="|"), x)
}

mp_primary_type <- function(x) {
  x[is.na(x)] <- ""
  out <- rep("Other / non-coding", length(x))
  # Later assignments have higher precedence. Splice-region alone is not splice-disrupting.
  rules <- c("Synonymous"="synonymous_variant", "Other protein-altering"="protein_altering_variant",
    "Missense"="missense_variant", "In-frame indel"="inframe_insertion|inframe_deletion",
    "Essential splice"="splice_acceptor_variant|splice_donor_variant",
    "Start / stop lost"="start_lost|stop_lost", "Stop gained"="stop_gained", "Frameshift"="frameshift")
  for (label in names(rules)) out[grepl(rules[[label]], x)] <- label
  out
}

mp_deduplicate <- function(x) {
  x <- data.table::as.data.table(data.table::copy(x))
  key <- c("Sample_ID","gene","chrom","start","end","ref","alt")
  if (!nrow(x)) {
    x[, `:=`(source_rows=integer(), annotation_conflict=logical(), mutation_type=character())]
    return(x)
  }
  combine <- function(z) paste(sort(unique(z[!is.na(z) & nzchar(z)])),collapse=";")
  x <- x[, {
    row <- .SD[1]
    row$source_rows <- .N
    row$annotation_conflict <- data.table::uniqueN(paste(effect,Amino_Acid_Change,dna_vaf)) > 1L
    row$effect <- combine(unlist(strsplit(effect,";",fixed=TRUE)))
    row$Amino_Acid_Change <- combine(Amino_Acid_Change)
    # Conflicting VAFs must not silently be collapsed into a trusted value.
    v <- unique(dna_vaf[is.finite(dna_vaf)])
    row$dna_vaf <- if(length(v)==1L) v else NA_real_
    row
  }, by=key]
  x[, mutation_type := mp_primary_type(effect)]
  x[]
}

mp_frequency <- function(events, universe) {
  u <- data.table::as.data.table(universe)
  e <- data.table::as.data.table(events)
  f <- u[, list(profiled_n=data.table::uniqueN(patient_id)),by=Cancer]
  n <- e[, list(mutated_n=data.table::uniqueN(patient_id)),by=Cancer]
  f <- merge(f,n,by="Cancer",all.x=TRUE)
  f[is.na(mutated_n),mutated_n:=0L]
  f[, mutated_pct := 100*mutated_n/profiled_n]
  stopifnot(all(f$mutated_n <= f$profiled_n))
  f[order(Cancer)]
}

mp_expression_stats <- function(d) {
  nwt <- sum(d$group=="WT"); nmut <- sum(d$group=="Mutant")
  p <- NA_real_
  note <- ""
  if (!nrow(d)) note <- "No matched expression samples are available."
  else if (!nmut) note <- "No qualifying mutation detected in matched samples; comparison unavailable."
  else if (!nwt) note <- "No WT samples in the matched cohort; comparison unavailable."
  else if (min(nwt,nmut)<5) note <- "Insufficient sample size (fewer than 5 in a group); no significance test."
  else if (length(unique(d$expression))<2) note <- "Expression is invariant; no significance test."
  else p <- stats::wilcox.test(d$expression[d$group=="Mutant"],
                                d$expression[d$group=="WT"],exact=FALSE)$p.value
  data.frame(wt_n=nwt,mutant_n=nmut,p_value=p,note=note)
}

mp_select <- function(bundle,gene,cancer,scope) {
  gene <- toupper(trimws(gene))
  if(length(gene)!=1L || is.na(gene) || !gene %in% bundle$genes)
    stop("Choose a gene from the 378-gene TCGA catalogue.",call.=FALSE)
  scope <- match.arg(scope,c("protein_altering","all_pass"))
  cancer <- if(is.null(cancer)) NULL else toupper(trimws(cancer))
  if(!is.null(cancer) && (length(cancer)!=1L || is.na(cancer) || !cancer %in% bundle$universe$Cancer))
    stop("Unknown cancer type. See mutationcancers().",call.=FALSE)
  gene_rows <- which(bundle$events$gene==gene)
  e <- bundle$events[gene_rows]
  u <- data.table::copy(bundle$universe)
  if(scope=="protein_altering") e <- e[mp_qualifying(effect)]
  if(!is.null(cancer)) { e <- e[e$Cancer==cancer]; u <- u[u$Cancer==cancer] }
  list(events=e,universe=u,gene=gene,cancer=cancer,scope=scope)
}

mp_tables <- function(s) {
  e <- s$events
  types <- e[,list(event_n=.N,patient_n=data.table::uniqueN(patient_id)),by=list(Cancer,mutation_type)]
  variants <- e[,list(patient_n=data.table::uniqueN(patient_id),
    cancers=paste(sort(unique(Cancer)),collapse=","),
    protein_changes=paste(sort(unique(Amino_Acid_Change[!is.na(Amino_Acid_Change)])),collapse=";"),
    consequences=paste(sort(unique(effect)),collapse=";"),
    mutation_type=mp_primary_type(paste(effect,collapse=";"))),by=list(gene,chrom,start,end,ref,alt)]
  data.table::setorderv(variants,c("chrom","start","end","ref","alt"))
  variants[,variant_id:=paste0("V",seq_len(.N))]
  list(events=e,variants=variants,types=types,frequency=mp_frequency(e,s$universe))
}

mp_palette <- c("Missense"="#4C78A8","Frameshift"="#E45756","Stop gained"="#B279A2",
  "Essential splice"="#F2CF5B","In-frame indel"="#59A14F","Start / stop lost"="#F28E2B",
  "Other protein-altering"="#76B7B2","Synonymous"="#9D755D","Other / non-coding"="#BAB0AC")

mp_theme <- function() ggplot2::theme_bw(base_size=14) + ggplot2::theme(
  panel.grid.minor=ggplot2::element_blank(),panel.border=ggplot2::element_rect(linewidth=.8),
  axis.text=ggplot2::element_text(colour="black"),plot.title=ggplot2::element_text(hjust=.5,face="bold"),
  legend.position="bottom",plot.caption=ggplot2::element_text(hjust=0,size=10),
  plot.margin=ggplot2::margin(12,16,12,12))

mp_plot <- function(bundle,s,view) {
  t <- mp_tables(s)
  title <- paste(s$gene,if(is.null(s$cancer)) "across TCGA cancers" else paste("in",s$cancer))
  note <- if(s$scope=="protein_altering") "PASS protein-altering / essential-splice events" else "All PASS events"
  if(view=="frequency") {
    d <- t$frequency
    p <- ggplot2::ggplot(d,ggplot2::aes(Cancer,mutated_pct)) +
      ggplot2::geom_col(fill="#4C78A8",width=.72) +
      ggplot2::geom_text(ggplot2::aes(label=paste0(mutated_n,"/",profiled_n)),angle=90,hjust=-.12,size=3) +
      ggplot2::scale_y_continuous(expand=ggplot2::expansion(mult=c(0,.32)),limits=c(0,NA)) +
      ggplot2::labs(title=title,x=NULL,y="Patients with mutation (%)",caption=paste(note,
        "Denominator: eligible patients represented in the source mutation dataset.",sep="\n")) +
      mp_theme() + ggplot2::theme(axis.text.x=ggplot2::element_text(angle=60,hjust=1))
  } else if(view=="type") {
    d <- t$types
    if(nrow(d)) {
      p <- ggplot2::ggplot(d,ggplot2::aes(Cancer,event_n,fill=mutation_type)) +
        ggplot2::geom_col(width=.72) + ggplot2::scale_fill_manual(values=mp_palette) +
        ggplot2::labs(title=title,x=NULL,y="Mutation events",fill=NULL,caption=note) +
        mp_theme() + ggplot2::theme(axis.text.x=ggplot2::element_text(angle=60,hjust=1))
    } else p <- mp_empty(title,"No qualifying mutation events.")
  } else if(view=="position") {
    d <- t$variants
    if(nrow(d)) {
      overlap <- d[,list(n_alleles=.N,variant_ids=paste(variant_id,collapse="/")),
                   by=list(chrom,start,patient_n)][n_alleles>1]
      p <- ggplot2::ggplot(d,ggplot2::aes(start,patient_n,colour=mutation_type)) +
        ggplot2::geom_segment(ggplot2::aes(xend=start,y=0,yend=patient_n),alpha=.6) +
        ggplot2::geom_point(size=2.5,alpha=.8) + ggplot2::facet_wrap(~chrom,scales="free_x") +
        ggrepel::geom_text_repel(data=overlap,ggplot2::aes(start,patient_n,label=variant_ids),
          inherit.aes=FALSE,nudge_y=.8,size=3,colour="black",seed=42,
          max.overlaps=Inf,box.padding=.5,min.segment.length=0) +
        ggplot2::scale_color_manual(values=mp_palette) +
        ggplot2::scale_x_continuous(labels=scales::label_number(big.mark=",",accuracy=1)) +
        ggplot2::scale_y_continuous(breaks=function(x) unique(pmax(0,round(pretty(x)))),
                                  expand=ggplot2::expansion(mult=c(0,.15))) +
        ggplot2::labs(title=title,x="Genomic start coordinate (hg38; source convention)",
          y="Patients per variant",colour=NULL,caption=paste(note,
          "Overlapping alleles are labelled by variant IDs; see variants CSV for end/ref/alt.",sep="\n")) + mp_theme()
    } else p <- mp_empty(title,"No qualifying mutation events.")
  } else {
    u <- s$universe[!is.na(expression_index)]
    values <- bundle$expression[[s$gene]][u$expression_index]
    keep <- is.finite(values)
    d <- data.table::data.table(sample_id=u$sample_id[keep],patient_id=u$patient_id[keep],
      Cancer=u$Cancer[keep],expression=values[keep],
      group=factor(ifelse(u$patient_id[keep] %in% s$events$patient_id,"Mutant","WT"),levels=c("WT","Mutant")))
    st <- mp_expression_stats(d)
    if(nrow(d)) {
      p <- ggplot2::ggplot(d,ggplot2::aes(group,expression,fill=group))
      counts <- table(d$group)
      large <- d[as.character(group) %in% names(counts[counts>=5])]
      if(nrow(large)) p <- p + ggplot2::geom_violin(data=large,trim=TRUE,alpha=.25,colour=NA) +
        ggplot2::geom_boxplot(data=large,width=.18,outlier.shape=NA,alpha=.7)
      p <- p + ggplot2::geom_point(position=ggplot2::position_jitter(width=.13,height=0,seed=42),
        shape=21,size=1.6,alpha=.55,stroke=.2) +
        ggplot2::scale_fill_manual(values=c(WT="#4C78A8",Mutant="#E45756"),drop=FALSE) +
        ggplot2::scale_x_discrete(drop=FALSE,labels=c(WT=paste0("WT\n(n=",st$wt_n,")"),
          Mutant=paste0("Mutant\n(n=",st$mutant_n,")"))) +
        ggplot2::labs(title=title,x=NULL,y="Expression [log2(CPM+1)]",
          subtitle=if(is.finite(st$p_value)) paste0("Wilcoxon P = ",format.pval(st$p_value,digits=3)) else NULL,
          caption=paste(strwrap(paste(st$note,note),width=65),collapse="\n")) +
        mp_theme() + ggplot2::theme(legend.position="none",plot.subtitle=ggplot2::element_text(hjust=.5))
    } else p <- mp_empty(title,st$note)
    t$statistics <- st
    t$match_counts <- data.frame(selected_n=nrow(s$universe),
      exact_matched_n=sum(!is.na(s$universe$expression_index)),finite_expression_n=nrow(d))
  }
  list(plot=p,data=d,tables=t)
}

mp_empty <- function(title,note) {
  ggplot2::ggplot() + ggplot2::annotate("text",x=0,y=0,label=note,size=4) +
    ggplot2::labs(title=title) + ggplot2::theme_void(base_size=14) +
    ggplot2::theme(plot.title=ggplot2::element_text(hjust=.5))
}

