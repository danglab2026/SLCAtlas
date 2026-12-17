<script setup lang="ts">
import axios from 'axios'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { API_BASE } from '@/utils/apiBase'
import { expressionLocation, formatOverviewNumber as number, formatOverviewP as pvalue,
  type ExpressionOverviewData } from '@/utils/expressionOverview'
const props = defineProps<{ gene: string }>()
const data = ref<ExpressionOverviewData | null>(null)
const loading = ref(false)
const error = ref('')
const allTissues = ref(false)
const allCells = ref(false)
let request: AbortController | null = null
let sequence = 0
const positiveTissues = computed(() => (data.value?.tissues.filter(row => row.avg_expression > 0) || [])
  .sort((a, b) => (b.avg_log2FC ?? -Infinity) - (a.avg_log2FC ?? -Infinity) ||
    b.avg_expression - a.avg_expression || a.tissue.localeCompare(b.tissue)))
const tissueRows = computed(() => allTissues.value ? positiveTissues.value : positiveTissues.value.slice(0, 5))
const eligibleCells = computed(() => data.value?.cell_types.filter(row => row.n_cells >= 30) || [])
const cellRows = computed(() => allCells.value ? eligibleCells.value : eligibleCells.value.slice(0, 5))
async function load() {
  const seq = ++sequence
  request?.abort(); request = new AbortController()
  data.value = null; error.value = ''; allTissues.value = false; allCells.value = false
  loading.value = true
  try {
    const response = await axios.get<ExpressionOverviewData>(
      `${API_BASE}/assets/ExpressionOverview/human/${encodeURIComponent(props.gene)}.json`,
      { signal: request.signal, params: { v: 'human-overview-20260923-v2' } },
    )
    if (seq !== sequence) return
    if (response.data.schema_version !== 1 || response.data.gene !== props.gene ||
        !Array.isArray(response.data.tissues) || !Array.isArray(response.data.cell_types)) throw new Error('Invalid overview data')
    data.value = response.data
  } catch {
    if (seq === sequence) error.value = 'Expression overview is temporarily unavailable. Gene information above is still available.'
  } finally { if (seq === sequence) loading.value = false }
}
watch(() => props.gene, load, { immediate: true })
onBeforeUnmount(() => { sequence++; request?.abort() })
</script>

<template>
  <section class="expression-overview mt-8" aria-labelledby="overview-heading">
    <div class="overview-heading">
      <div><h2 id="overview-heading" class="text-h5 font-weight-bold">Expression overview <span class="species-tag">Human</span></h2>
        <p class="text-body-2 mt-2">Explore tissue expression and within-tissue cell-type enrichment in the current Human single-cell data.</p></div>
    </div>
    <div v-if="loading" class="pa-6 text-center" role="status"><v-progress-circular indeterminate color="primary" aria-label="Loading expression overview" /></div>
    <v-alert v-else-if="error" type="info" variant="tonal" class="mt-4">{{ error }} <v-btn variant="text" @click="load">Retry</v-btn></v-alert>
    <template v-else-if="data">
      <v-card class="mt-5 pa-5 rounded-lg" elevation="1">
        <div class="section-heading"><div><h3 class="text-h6">Top tissues by expression</h3>
          <p class="text-body-2 text-medium-emphasis">Ranked by Log2FC in Human All tissues. {{ data.counts.expressed_tissues }} of {{ data.counts.tissues }} tissues have detectable expression. Tissues without reported Log2FC appear last.</p></div>
          <v-btn v-if="positiveTissues.length > 5" data-test="expand-tissues" variant="text" color="primary" @click="allTissues = !allTissues">{{ allTissues ? 'Show top 5' : `Show all ${positiveTissues.length}` }}</v-btn>
        </div>
        <div v-if="tissueRows.length" class="overview-table-wrap mt-4">
          <table class="overview-table"><caption class="sr-only">Human tissue expression for {{ gene }}</caption>
            <thead><tr><th>Rank</th><th>Tissue</th><th>Average<br>expression</th><th>Percent<br>expressed</th><th>Log2FC</th><th>Adjusted P</th><th>Explore</th></tr></thead>
            <tbody><tr v-for="(row, index) in tissueRows" :key="row.tissue_id" data-test="tissue-row">
              <td>{{ index + 1 }}</td><td class="row-label">{{ row.tissue }}</td><td>{{ number(row.avg_expression) }}</td>
              <td>{{ row.pct_expressed.toFixed(1) }}%</td><td>{{ number(row.avg_log2FC) }}</td><td>{{ pvalue(row.p_val_adj) }}</td>
              <td class="plot-links"><v-btn size="small" variant="text" color="primary" :to="expressionLocation(gene, row.dotplot_dataset_id, 'dotplot')">View DotPlot</v-btn>
                <v-btn v-if="row.featureplot_available" size="small" variant="text" color="primary" :to="expressionLocation(gene, row.featureplot_dataset_id, 'featureplot')">View FeaturePlot</v-btn></td>
            </tr></tbody>
          </table>
        </div>
        <p v-else class="mt-4">No expression was detected in the current Human tissue summary.</p>
      </v-card>
      <v-card class="mt-5 pa-5 rounded-lg" elevation="1">
        <div class="section-heading"><div><h3 class="text-h6">Enriched cell types</h3>
          <p class="text-body-2 text-medium-emphasis">{{ eligibleCells.length }} tissue–cell type combinations meet the current thresholds and have at least 30 cells. Ordered by Log2FC from within-tissue comparisons.</p></div>
          <v-btn v-if="eligibleCells.length > 5" data-test="expand-cells" variant="text" color="primary" @click="allCells = !allCells">{{ allCells ? 'Show top 5' : `Show all ${eligibleCells.length}` }}</v-btn>
        </div>
        <div v-if="cellRows.length" class="overview-table-wrap mt-4">
          <table class="overview-table"><caption class="sr-only">Enriched Human cell types for {{ gene }}</caption>
            <thead><tr><th>Tissue</th><th>Cell type</th><th>Cells (n)</th><th>Average<br>expression</th><th>Percent<br>expressed</th><th>Log2FC</th><th>Adjusted P</th><th>Explore</th></tr></thead>
            <tbody><tr v-for="row in cellRows" :key="`${row.tissue_id}/${row.cell_type}`" data-test="cell-row">
              <td class="row-label">{{ row.tissue }}</td><td class="cell-label">{{ row.cell_type }}</td><td>{{ number(row.n_cells, 0) }}</td>
              <td>{{ number(row.avg_expression) }}</td><td>{{ row.pct_expressed.toFixed(1) }}%</td><td>{{ number(row.avg_log2FC) }}</td><td>{{ pvalue(row.p_val_adj) }}</td>
              <td class="plot-links"><v-btn size="small" variant="text" color="primary" :to="expressionLocation(gene, row.dotplot_dataset_id, 'dotplot')">View DotPlot</v-btn>
                <v-btn v-if="row.featureplot_available" size="small" variant="text" color="primary" :to="expressionLocation(gene, row.featureplot_dataset_id, 'featureplot')">View FeaturePlot</v-btn></td>
            </tr></tbody>
          </table>
        </div>
        <p v-else class="mt-4">No cell types meet the current thresholds. This does not mean that the gene is not expressed; evidence may be below the thresholds or not reported.</p>
      </v-card>
      <details class="overview-help mt-4">
        <summary>About these values and comparisons</summary>
        <dl>
          <dt>Current enrichment filters</dt><dd>Log2FC &gt; 1 · DEG percent expressed ≥ 5% · adjusted P &lt; 0.05. Enriched cell types also require at least 30 cells. These provisional website thresholds indicate enrichment, not an exclusive or definitive TS/CTS classification. Top ranks only control the display.</dd>
          <dt>Average expression</dt><dd>Mean expression on the linear normalized scale, calculated as mean(expm1(RNA/data)), including zero-expression cells. This is not a scaled (z-score) value.</dd>
          <dt>Percent expressed</dt><dd>Percentage of cells with expression greater than zero in the expression summary. Filters use the original DEG pct.1 value; it may differ slightly because of source data and rounding.</dd>
          <dt>Log2FC and adjusted P</dt><dd>Source-reported differential expression statistics. Tissue comparisons use the All tissues DEG table; cell-type comparisons are within the corresponding tissue, not between tissues. Source values of 0 are displayed as 0; they can reflect numerical underflow, not an exact probability of zero.</dd>
          <dt>Interpretation</dt><dd>These summaries describe the current sampled cells, not donor-weighted population estimates. Cell-type annotations and sampling differ between tissues. Same-named cell types remain separate by tissue; rank alone does not establish specificity.</dd>
          <dt>Plot links</dt><dd>Tissue DotPlots compare all Human tissues; cell-type DotPlots show the selected organ. FeaturePlots show the full corresponding organ UMAP, not an isolated cell-type subset.</dd>
        </dl>
      </details>
    </template>
  </section>
</template>

<style scoped>
.expression-overview { width: 100%; }
.species-tag { font-size: .8rem; font-weight: 500; margin-left: 12px; padding: 4px 10px; border-radius: 20px; background: rgba(var(--v-theme-primary), .1); color: rgb(var(--v-theme-primary)); vertical-align: middle; }
.section-heading { display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; }
.overview-table-wrap { overflow-x: auto; }
.overview-table { width: 100%; border-collapse: collapse; font-size: .875rem; }
.overview-table th { text-align: left; background: rgba(var(--v-theme-on-surface), .035); font-weight: 600; }
.overview-table th, .overview-table td { padding: 12px 10px; border-bottom: 1px solid rgba(var(--v-theme-on-surface), .09); vertical-align: middle; }
.overview-table td { font-variant-numeric: tabular-nums; }
.row-label { font-weight: 500; min-width: 100px; }
.cell-label { min-width: 160px; max-width: 300px; overflow-wrap: anywhere; }
.plot-links { min-width: 150px; }
.plot-links :deep(.v-btn) { display: flex; width: fit-content; text-transform: none; letter-spacing: 0; }
.overview-help { font-size: .85rem; color: rgba(var(--v-theme-on-surface), .75); }
.overview-help summary { cursor: pointer; font-weight: 600; padding: 8px 0; }
.overview-help dt { font-weight: 600; margin-top: 10px; }
.overview-help dd { margin-left: 0; line-height: 1.6; }
.sr-only { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
@media(max-width: 700px) { .section-heading { flex-direction: column; gap: 8px; } }
</style>
