<script setup lang="ts">
import '@/styles/resources.css'
definePage({ meta: { icon: 'mdi-help-circle-outline', title: 'Help', drawerIndex: 8 } })
const sections = [
  ['getting-started','Getting started'], ['gene-information','General Information'],
  ['query-expression','Query Gene Expression'], ['diy-expression','DIY Gene Expression'],
  ['degs','DEGs Exploration'], ['pan-cancer','Pan Cancer'], ['boxplots','Boxplots'],
  ['stage-plots','Stage Plots'], ['survival-analysis','Survival Analysis'], ['mutation','Mutation Analysis'], ['faq','Frequently asked questions'],
]
</script>
<template>
  <article class="resource-page help-page">
    <h1>Help</h1>
    <p class="muted">A practical guide to exploring solute carriers in SLC Atlas. Start with a gene, choose a dataset, and interpret its expression in context.</p>
    <nav class="resource-card help-contents" aria-label="Help contents"><h2>On this page</h2><a v-for="[id,label] in sections" :key="id" :href="'#'+id">{{ label }}</a></nav>

    <section id="getting-started" class="resource-card">
      <h2>Getting started</h2>
      <ol><li>Use the Home search to select a human SLC symbol or search its aliases.</li><li>Click <strong>Explore</strong> to open General Information.</li><li>Use Single-cell Analysis to investigate tissues and cell types, or TCGA Analysis to explore cancer-associated patterns.</li></ol>
      <p>Try <strong>GLUT1</strong> for a tissue-expression example or <strong>SLC22A12</strong> for kidney and KIRC analyses. An alias is resolved to its canonical human symbol (GLUT1 resolves to SLC2A1). For other species, use the symbols offered in the selected single-cell dataset.</p>
      <figure><a href="/help/home.webp" target="_blank" rel="noopener"><img src="/help/home.webp" alt="Home page with the SLC gene search and Explore button" loading="lazy" width="1020" height="656" /></a><figcaption>Home: search for a symbol or alias, then click Explore. Click any guide image to view it at full size.</figcaption></figure>
    </section>

    <section id="gene-information" class="resource-card">
      <h2>General Information</h2>
      <p>Search a human SLC and click Explore to view its full name, identifiers, aliases, summary and external database links.</p>
      <h3>Expression overview</h3>
      <p><strong>Top tissues</strong> ranks tissues with detectable expression by source Log2FC in the current Human atlas; tissues without reported Log2FC appear last. <strong>Enriched cell types</strong> lists tissue–cell-type combinations with at least 30 cells satisfying the current overview rule: Log2FC &gt; 1, source DEG percent expressed ≥ 5%, and adjusted P &lt; 0.05. Each table shows five rows initially; expand it to inspect additional entries.</p>
      <p>Average expression is the mean of back-transformed normalized expression, including zero-expression cells. Displayed expression percentages come from expression summaries; filtering uses the original DEG table’s pct.1. Cell-type enrichment is evaluated within the corresponding tissue, not against every cell in the entire atlas. Source adjusted P values of zero are displayed as 0 and may reflect numerical underflow.</p>
      <p>Click <strong>Show all</strong> to expand either table, or <strong>Show top 5</strong> to collapse it. If fewer than five entries qualify, all are shown. Open <strong>About these values and comparisons</strong> below the tables for the current enrichment filters and explanations of the values.</p>
      <p>Use <strong>View DotPlot</strong> or <strong>View FeaturePlot</strong> to open the associated single-cell dataset with the gene selected and the query submitted. High average expression and statistical enrichment are different properties.</p>
      <figure><a href="/help/expression-overview-20260926.webp" target="_blank" rel="noopener"><img src="/help/expression-overview-20260926.webp" alt="Human expression overview with top-five tissue and enriched cell-type tables for SLC2A1" loading="lazy" /></a><figcaption>Expression overview for SLC2A1 (GLUT1): tissue rankings, enriched cell types and direct exploration links. Expand the tables with Show all.</figcaption></figure>
    </section>

    <section id="query-expression" class="resource-card">
      <h2>Query Gene Expression</h2>
      <ol><li>Select <strong>Species</strong>. For Mouse, also choose FACS or Droplet.</li><li>Select a <strong>Dataset</strong> and choose or enter a <strong>Gene Name</strong>.</li><li>Click <strong>Submit</strong> once and wait for the loading indicator to finish.</li></ol>
      <p>The default example is Human / All tissues / SLC2A1. Human queries also display gene annotations. Results are arranged vertically: a DimPlot with a separate legend, a FeaturePlot, and a single-gene Dotplot.</p>
      <ul><li><strong>DimPlot:</strong> UMAP coordinates colored by the dataset’s tissue or cell-type annotations.</li><li><strong>FeaturePlot:</strong> the same cells colored by the selected gene’s expression. Coordinate orientation and expression limits belong to that dataset; do not directly compare colors across species or sequencing methods.</li><li><strong>Dotplot:</strong> a summary of average expression and the fraction of expressing cells in each group.</li></ul>
      <p>Download the available PDF figures using the buttons below the results. If a dataset has no UMAP coordinates, only its Dotplot is provided.</p>
      <figure><a href="/help/query.webp" target="_blank" rel="noopener"><img src="/help/query.webp" alt="Query Gene Expression form with species dataset gene and Submit controls" loading="lazy" width="1020" height="656" /></a><figcaption>Select a species, dataset and gene before submitting.</figcaption></figure>
    </section>

    <section id="diy-expression" class="resource-card">
      <h2>DIY Gene Expression</h2>
      <ol><li>Choose <strong>Single Gene</strong> or <strong>Multi Genes</strong>, then select a species, method if applicable, and dataset.</li><li>For multiple genes, enter exact species-specific symbols separated by English commas, for example <code>SLC25A39,SLC12A6,SLC2A1</code> for Human. Validation occurs after Submit.</li><li>Choose <strong>Dotplot</strong> or <strong>Dotplot (Scaled)</strong> and set Figure parameter to Default or Custom.</li><li>Click Submit. Download the result as PDF or PNG (300 dpi).</li></ol>
      <p><strong>Group by</strong> is fixed by the dataset: Tissue for merged All tissues datasets and Cell type for individual tissues. Dot area represents the percentage of cells with expression &gt; 0 in the group; all cells in that group form the denominator.</p>
      <p><strong>Dotplot</strong> uses log1p(mean expression) from the precomputed expression table, with the color scale beginning at zero. <strong>Dotplot (Scaled)</strong> uses per-gene standardized values across groups, clipped to −2.5 to 2.5. Negative scaled values mean below that gene’s mean across groups, not negative expression. Scaling helps compare spatial patterns, not absolute expression between genes.</p>
      <p><strong>Custom dimensions:</strong> use the width and height sliders in inches when long labels or many groups make a plot cramped. Height ranges from 2 to 20 inches and defaults to 6. Switching back to Custom resets its dimensions. Default uses automatic sizing. The same requested dimensions apply to the downloads.</p>
      <figure><a href="/help/diy.webp" target="_blank" rel="noopener"><img src="/help/diy.webp" alt="DIY Gene Expression with single and multiple gene tabs and figure settings" loading="lazy" width="1020" height="656" /></a><figcaption>DIY controls provide scaled expression, custom figure dimensions, and PDF/PNG downloads.</figcaption></figure>
    </section>

    <section id="degs" class="resource-card">
      <h2>DEGs Exploration</h2>
      <p>DEGs are differentially expressed genes. Use an All tissues dataset to explore tissue-specific SLCs (TS SLCs), or an individual tissue to explore cell type-specific SLCs (CTS SLCs).</p>
      <p>Both analysis tabs select <strong>All tissues</strong> by default when available for the selected species and method. Otherwise, the first available tissue is selected. If the Dotplot is too narrow or too short, adjust <strong>Width</strong> and <strong>Height</strong> under Image Size (px), then click <strong>Plot</strong> again.</p>
      <h3>Gene Exploration</h3>
      <ol><li>Select the species, method if relevant, and dataset.</li><li>Set Log2FC Cutoff (default 4), Top N (default 3), Minimum Percent Expressed (default 5%), and adjusted P cutoff (default 0.05).</li><li>Choose Standard or Scaled, then run the query using the plot button.</li></ol>
      <p>Genes must have Log2FC strictly above the cutoff and pct.1 at least the selected percentage. If a P cutoff is selected, adjusted P must be strictly below it. “No filter” disables only the P-value filter. Eligible genes are ranked by descending Log2FC within each group, then Top N are selected. The plot shows expression profiles of the selected genes across all groups, including groups where they were not selected as DEGs.</p>
      <h3>Specific Gene Query</h3>
      <p>Enter comma-separated symbols such as <code>SLC2A1,SLC8A1</code>, choose the dataset and query the genes directly without applying the Gene Exploration cutoffs. Inspect the table beneath the controls and result for the corresponding evidence.</p>
      <h3>Reading plots and tables</h3>
      <p>Color shows expression, not Log2FC: Standard uses log10(mean expression + 1); Scaled standardizes this per gene across groups and clips values to −2.5 to 2.5. Dot area represents percent expressed from the expression summary. Hover over a dot for the gene, Tissue/Cell type, source Log2FC, percent expressed and expression value.</p>
      <p>Log2FC describes source differential expression between the target group and its reference population. Adjusted P is taken from the source marker analysis. The table’s percent expressed is the source DEG pct.1, which may differ from the expression-summary percentage used for dots. Missing marker values are shown as unavailable, not as zero. The displayed enrichment is dataset- and threshold-dependent and does not establish exclusive expression.</p>
      <figure><a href="/help/degs.webp" target="_blank" rel="noopener"><img src="/help/degs.webp" alt="DEGs Exploration showing gene selection filters figure type and result panel" loading="lazy" width="1020" height="656" /></a><figcaption>Filter and rank DEGs, then inspect their expression profiles and source evidence.</figcaption></figure>
    </section>

    <section id="pan-cancer" class="resource-card">
      <h2>Pan Cancer</h2>
      <p>Under TCGA Analysis, open Pan Cancer, select an available SLC gene and click <strong>Plot</strong>. The default gene is SLC22A12.</p>
      <p>Compare expression across cancer cohorts and their available normal tissues. Tumor-only cohorts remain visible but do not receive tumor–normal significance tests. The overview uses within-gene, across-cancer BH-adjusted Wilcoxon significance.</p>
      <p>Download the displayed result using the buttons below the figure. Rerun the query after changing the gene.</p>
      <figure><a href="/help/pan-cancer.webp" target="_blank" rel="noopener"><img src="/help/pan-cancer.webp" alt="Pan Cancer page showing SLC22A12 expression across TCGA cohorts" loading="lazy" width="1020" height="656" /></a><figcaption>Pan-cancer expression overview for SLC22A12.</figcaption></figure>
    </section>

    <section id="boxplots" class="resource-card">
      <h2>Boxplots</h2>
      <p>Select an SLC gene and a cancer type, then click <strong>Plot</strong> to compare tumor and normal expression. The default example is SLC22A12 in KIRC. Cancer types without normal controls are disabled.</p>
      <p>Significance stars represent the raw two-sided Wilcoxon P value: * P &lt; 0.05, ** P &lt; 0.01, *** P &lt; 0.001, **** P &lt; 0.0001; ns denotes not significant. These are group comparisons, not a claim that every tumor has a matched normal sample.</p>
      <figure><a href="/help/tcga.webp" target="_blank" rel="noopener"><img src="/help/tcga.webp" alt="TCGA Boxplots page showing the gene cancer type controls and expression comparison" loading="lazy" width="1020" height="656" /></a><figcaption>Tumor–normal expression comparison for SLC22A12 in KIRC.</figcaption></figure>
    </section>

    <section id="stage-plots" class="resource-card">
      <h2>Stage Plots</h2>
      <p>Select an SLC gene and a cancer type, then click <strong>Plot</strong>. The default example is SLC22A12 in KIRC.</p>
      <p>Compare tumor expression across available Stage I–IV groups. Substages such as IA and IB are combined into Stage I. Cancer options without an eligible analysis for the gene are disabled. The plot reports overall stage-group tests rather than evidence of a monotonic trend or a causal effect of stage.</p>
      <figure><a href="/help/stage-plots.webp" target="_blank" rel="noopener"><img src="/help/stage-plots.webp" alt="Stage Plots page comparing SLC22A12 expression across KIRC stages" loading="lazy" width="1020" height="656" /></a><figcaption>Expression across available clinical stages of KIRC.</figcaption></figure>
    </section>

    <section id="survival-analysis" class="resource-card">
      <h2>Survival Analysis</h2>
      <p>Select an SLC gene, a cancer type and a Group Cutoff, then click <strong>Plot</strong>. The default example is SLC22A12 in KIRC with Median grouping.</p>
      <p>Compare overall survival between high- and low-expression groups. Median splits the ordered samples into two groups. Quartile uses the 25th and 75th percentile thresholds and excludes intermediate values; ties may affect group sizes. Custom allows percentile cutoffs; choose non-overlapping upper and lower tails. Time is displayed in months (days / 30). The plot shows group sizes, the curves and the log-rank P value.</p>
      <figure><a href="/help/survival-analysis.webp" target="_blank" rel="noopener"><img src="/help/survival-analysis.webp" alt="Survival Analysis page showing SLC22A12 high and low expression groups in KIRC" loading="lazy" width="1020" height="656" /></a><figcaption>Overall survival by SLC22A12 expression group in KIRC.</figcaption></figure>
    </section>

    <section id="mutation" class="resource-card">
      <h2>Mutation Analysis</h2>
      <p>Choose an SLC gene, cancer cohort and variant scope, then click <strong>Query</strong>. Analyses use the GDC MuTect2 data and hg38 coordinates. The two scopes are Protein-altering / essential splice and All PASS variants; results depend on the selected scope.</p>
      <ul><li><strong>Mutation Overview:</strong> mutation frequency counts patients with qualifying events among profiled patients. Consequence composition counts retained events; one patient can contribute more than one event.</li><li><strong>Variant Explorer:</strong> inspect genomic positions and the distinct-variant or sample-event table, including chromosome, start/end coordinates and alleles where available. Coordinates describe variants, not the entire gene’s boundaries. Variant allele fraction (VAF), when available, is not a patient percentage.</li><li><strong>Mutant vs WT:</strong> compare expression for samples with versus without a detected qualifying variant, using matched sample identifiers. WT means no qualifying variant was detected under this dataset and scope, not proof that the gene is mutation-free. Groups below five are descriptive only.</li></ul>
      <p>Use PNG, PDF or CSV downloads for the displayed query. Rare mutations and incomplete coverage limit interpretation; mutation frequency is not a measure of functional impact.</p>
      <figure><a href="/help/mutation.webp" target="_blank" rel="noopener"><img src="/help/mutation.webp" alt="Mutation Analysis with overview variant explorer and mutant versus WT tabs" loading="lazy" width="1020" height="656" /></a><figcaption>Three complementary views connect mutation prevalence, genomic events and expression.</figcaption></figure>
    </section>

    <section id="faq" class="resource-card">
      <h2>Frequently asked questions</h2>
      <h3>Why is a gene or result unavailable?</h3><p>SLC catalogues, measured genes, clinical data and sample sizes differ among datasets. Use the gene selector for the selected species and preserve capitalization in DIY queries. No qualifying DEG or clinical comparison does not mean the gene has no biological role.</p>
      <h3>Why does a plot take time to load?</h3><p>Large datasets and generated plots can take longer. Wait for the loading indicator; avoid repeated submissions. If an error persists, retry once and report the species, dataset, gene and analysis to XXX.XX.</p>
      <h3>Where can I obtain source data?</h3><p>Open <a href="/slcatlas/data-table">Data Table</a> for tissue-level cell counts and links to original providers. Downloads may include the full transcriptome, not just the SLC subset. Source availability and licensing are controlled by the original providers.</p>
    </section>
  </article>
</template>
<style scoped>
.help-page { max-width: 1300px; }.help-contents a { display: inline-block; margin: 4px 22px 4px 0; }
section[id] { scroll-margin-top: 90px; }figure { margin-top: 22px; }figure img { display: block; width: 100%; height: auto; border: 1px solid rgba(var(--v-theme-on-surface),.16); border-radius: 8px; }figcaption { font-size: .87rem; opacity: .75; margin-top: 8px; }code { overflow-wrap: anywhere; }
</style>
