<script setup lang="ts">
import axios from 'axios'
import { datasetLabel } from '@/utils/datasetLabel'
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { resolveExpressionLink } from '@/utils/expressionOverview'
import { DEFAULT_MULTI_GENES, SINGLECELL_API, selectionDefaults, visibleDatasets, downloadPdf, type SinglecellDataset } from '@/utils/singlecell'
import type { GeneInfo, GeneInfoResponse } from '@/utils/geneCatalogue'
import WebpFigure from './WebpFigure.vue'
import HumanGeneDetails from './HumanGeneDetails.vue'
const props = defineProps<{ view: 'query' | 'diy' }>()
const route = useRoute()
let applyingLink = false
let linkSequence = 0
let pendingFeatureFocus = false
const featurePanel = ref<HTMLElement | null>(null)
const form = reactive(selectionDefaults())
const rows = ref<SinglecellDataset[]>([])
const geneOptions = ref<string[]>([])
const mode = ref('single')
const geneList = ref(DEFAULT_MULTI_GENES)
const scaled = ref(false)
const figureParameter = ref<'default' | 'custom'>('default')
const customWidth = ref(12)
const customHeight = ref(6)
const initialLoading = ref(true)
const datasetsReady = ref(false)
const genesLoading = ref(false)
const busy = ref(false)
const error = ref('')
const infoError = ref('')
const info = ref<GeneInfo | null>(null)
interface Result { gene: string; species: string; dataset: string; umap_available?: boolean; dimplot: string | null; legend: string | null; featureplot: string | null }
const result = ref<Result | null>(null)
const queryFigureCount = computed(() => 1 + [result.value?.dimplot, result.value?.legend, result.value?.featureplot].filter(Boolean).length)
const dotUrl = ref('')
const dotPreviewUrl = ref('')
const dotName = ref('Dotplot.pdf')
interface DotRequest { dataset: string; genes: string; scaled: boolean; width?: number; height?: number }
const dotRequest = ref<DotRequest | null>(null)
const downloading = ref(false)
const pngDownloading = ref(false)
const completedFigures = ref(0)
let request: AbortController | null = null
let geneRequest: AbortController | null = null
const datasetOptions = computed(() => visibleDatasets(rows.value, form.species, form.method).map(row => ({ ...row, label: datasetLabel(row.label) })))
const currentDataset = computed(() => rows.value.find(row => row.id === form.dataset))
const speciesOptions = computed(() => [...new Map(rows.value.map(row => [row.species, { title: row.species_label, value: row.species }])).values()])
const multi = computed(() => props.view === 'diy' && mode.value === 'multi')
const customFigure = computed(() => props.view === 'diy' && figureParameter.value === 'custom')
const absolute = (url: string) => url.startsWith('/') ? `${SINGLECELL_API}${url}` : url
// Refresh replaced Muscle previews without invalidating other tissues or PDF downloads.
const preview = (url: string) => absolute(url.replace(/\.pdf$/, '.webp')) +
  (url.includes('/human_muscle/') ? '?v=muscle-20260914' : '')

function clearResult() {
  pendingFeatureFocus = false
  request?.abort(); result.value = null; info.value = null; infoError.value = ''; error.value = ''
  if (dotUrl.value) URL.revokeObjectURL(dotUrl.value)
  if (dotPreviewUrl.value) URL.revokeObjectURL(dotPreviewUrl.value)
  dotUrl.value = ''; dotPreviewUrl.value = ''; dotRequest.value = null; busy.value = false; completedFigures.value = 0
}
function dotParameters(dataset: string, genes: string, isScaled: boolean): DotRequest {
  return customFigure.value
    ? { dataset, genes, scaled: isScaled, width: customWidth.value, height: customHeight.value }
    : { dataset, genes, scaled: isScaled }
}
async function loadGenes(requiredGene?: string) {
  clearResult(); geneRequest?.abort()
  genesLoading.value = false
  geneOptions.value = []
  if (!form.dataset) return false
  const controller = new AbortController(); geneRequest = controller; genesLoading.value = true
  try {
    const response = await axios.get(`${SINGLECELL_API}/singlecell/genes`, { params: { dataset: form.dataset }, signal: controller.signal })
    if (controller.signal.aborted) return false
    geneOptions.value = response.data.genes
    if (requiredGene && !geneOptions.value.includes(requiredGene)) {
      error.value = `${requiredGene} is not available in the linked dataset. Please check the gene symbol.`
      return false
    }
    if (!geneOptions.value.includes(form.gene)) form.gene = geneOptions.value[0] || ''
    return true
  } catch (e) { if (!controller.signal.aborted) error.value = 'Unable to load gene options. Please check the R backend and reload this page.' }
  finally { if (!controller.signal.aborted) genesLoading.value = false }
  return false
}
watch(() => [form.species, form.method], () => {
  if (applyingLink) return
  const available = datasetOptions.value
  form.dataset = available.find(row => row.id === 'human_atlas')?.id || available[0]?.id || ''
  if (form.species === 'human') { form.gene = 'SLC2A1'; geneList.value = DEFAULT_MULTI_GENES }
  else geneList.value = ''
})
watch(() => form.dataset, () => { if (!applyingLink) void loadGenes() })
watch(figureParameter, value => {
  if (applyingLink) return
  if (value === 'custom') { customWidth.value = 12; customHeight.value = 6 }
  clearResult()
})
watch([mode, scaled, customWidth, customHeight], () => { if (!applyingLink) clearResult() })
async function applyExpressionLink() {
  const seq = ++linkSequence
  clearResult(); geneRequest?.abort()
  genesLoading.value = false
  try {
    const target = resolveExpressionLink(route?.query || {}, rows.value)
    if (!target) { await loadGenes(); return }
    applyingLink = true
    Object.assign(form, { species: target.species, method: target.method, dataset: target.dataset, gene: target.gene })
    mode.value = 'single'; scaled.value = false; figureParameter.value = 'default'
    await nextTick()
    if (seq !== linkSequence) return
    applyingLink = false
    const loaded = await loadGenes(target.gene)
    if (seq !== linkSequence || !loaded) return
    if (target.auto) await submit(target.focus === 'featureplot')
  } catch (e) { if (seq === linkSequence) error.value = await errorText(e) }
  finally { if (seq === linkSequence) applyingLink = false }
}
watch(() => route?.fullPath, () => { if (datasetsReady.value) void applyExpressionLink() })
onMounted(async () => {
  try {
    rows.value = (await axios.get(`${SINGLECELL_API}/singlecell/options`)).data
    datasetsReady.value = true
    await applyExpressionLink()
  } catch (e) { error.value = 'Unable to load datasets. Please ensure the R backend is running, then reload this page.' }
  finally { initialLoading.value = false }
})
onBeforeUnmount(() => { linkSequence++; clearResult(); geneRequest?.abort() })

async function errorText(e: unknown) {
  if (axios.isAxiosError(e)) {
    let body = e.response?.data
    if (body instanceof Blob) { try { body = JSON.parse(await body.text()) } catch { body = null } }
    return body?.message || body?.error || 'Request failed. Please check the backend and try again.'
  }
  return e instanceof Error ? e.message : 'Request failed.'
}
async function submit(focusFeature: unknown = false) {
  if (busy.value) return
  clearResult()
  pendingFeatureFocus = focusFeature === true && props.view === 'query'
  const controller = new AbortController(); request = controller
  busy.value = true
  const dataset = form.dataset
  const genes = multi.value ? geneList.value : form.gene
  try {
    if (!dataset || !genes?.trim()) throw new Error('Please select a dataset and enter at least one SLC gene.')
    if (props.view === 'query') {
      const response = await axios.get<Result>(`${SINGLECELL_API}/singlecell/query`, { params: { dataset, gene: genes }, signal: controller.signal })
      if (response.data.species === 'human') {
        try {
          const details = await axios.get<GeneInfoResponse>(`${SINGLECELL_API}/meta/gene-info`, { params: { gene: response.data.gene }, signal: controller.signal })
          if (details.data.found) info.value = details.data
          else infoError.value = 'General information is unavailable for this gene.'
        } catch (e) { if (!controller.signal.aborted) infoError.value = 'Gene details could not be loaded; expression figures are available below.' }
      }
      if (controller.signal.aborted) return
      const dot = await axios.get(`${SINGLECELL_API}/singlecell/dotplot`, { params: { dataset, genes: response.data.gene, scaled: false }, responseType: 'blob', signal: controller.signal })
      if (controller.signal.aborted) return
      dotUrl.value = URL.createObjectURL(dot.data)
      const dotPreview = await axios.get(`${SINGLECELL_API}/singlecell/dotplot_preview`, { params: { dataset, genes: response.data.gene, scaled: false }, responseType: 'blob', signal: controller.signal })
      if (controller.signal.aborted) return
      dotPreviewUrl.value = URL.createObjectURL(dotPreview.data)
      dotName.value = `${dataset}_${response.data.gene}_Dotplot.pdf`
      result.value = response.data
    } else {
      const params = dotParameters(dataset, genes, scaled.value)
      const response = await axios.get(`${SINGLECELL_API}/singlecell/dotplot`, { params, responseType: 'blob', signal: controller.signal })
      if (controller.signal.aborted) return
      dotUrl.value = URL.createObjectURL(response.data)
      const dotPreview = await axios.get(`${SINGLECELL_API}/singlecell/dotplot_preview`, { params, responseType: 'blob', signal: controller.signal })
      if (controller.signal.aborted) return
      dotPreviewUrl.value = URL.createObjectURL(dotPreview.data)
      dotRequest.value = params
      dotName.value = `${dataset}_${multi.value ? 'Multigenes' : genes}_${scaled.value ? 'Scaled_' : ''}Dotplot.pdf`
    }
    // Remain busy until all available image previews have loaded.
  } catch (e) { if (!controller.signal.aborted) { error.value = await errorText(e); busy.value = false } }
}
function figureDone() {
  completedFigures.value++
  if (completedFigures.value >= (props.view === 'query' ? queryFigureCount.value : 1)) {
    busy.value = false
    if (pendingFeatureFocus) {
      pendingFeatureFocus = false
      void nextTick(() => featurePanel.value?.scrollIntoView?.({ behavior: 'smooth', block: 'start' }))
    }
  }
}
function figureFailed(message: string) { error.value = message; figureDone() }
async function downloadAll() {
  if (!result.value || downloading.value) return
  downloading.value = true
  try {
    const r = result.value
    for (const [url, name] of [[r.dimplot, 'Dimplot'], [r.legend, 'Dimplot_legend'], [r.featureplot, `${r.gene}_Featureplot`]])
      if (url) await downloadPdf(absolute(url), `${r.species}_${r.dataset}_${name}.pdf`)
    if (dotUrl.value) await downloadPdf(dotUrl.value, dotName.value)
  } catch (e) { error.value = await errorText(e) }
  finally { downloading.value = false }
}
async function downloadOne(url: string, name: string) {
  try { await downloadPdf(absolute(url), name) } catch (e) { error.value = await errorText(e) }
}
function saveBlob(blob: Blob, name: string) {
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url; link.download = name
  document.body.appendChild(link); link.click(); link.remove()
  window.setTimeout(() => URL.revokeObjectURL(url), 60000)
}
async function downloadPng() {
  if (!dotRequest.value || pngDownloading.value) return
  pngDownloading.value = true
  try {
    const response = await axios.get(`${SINGLECELL_API}/singlecell/dotplot_png`, {
      params: dotRequest.value,
      responseType: 'blob',
    })
    saveBlob(response.data, dotName.value.replace(/\.pdf$/, '.png'))
  } catch (e) { error.value = await errorText(e) }
  finally { pngDownloading.value = false }
}
</script>

<template>
  <div class="singlecell-page">
    <v-card class="pa-5 mb-5" variant="flat" border>
      <h1 class="text-h5 font-weight-bold mb-2">{{ view === 'query' ? 'Query Gene Expression' : 'DIY Gene Expression' }}</h1>
      <p>{{ view === 'query' ? 'Select an SLC gene to view its expression across cells in a single-cell dataset.' : 'Compare SLC expression and the proportion of expressing cells across tissues or cell types.' }}</p>
    </v-card>
    <v-tabs v-if="view === 'diy'" v-model="mode" color="primary" class="mb-4" :disabled="busy">
      <v-tab value="single" :disabled="busy">Single Gene</v-tab><v-tab value="multi" :disabled="busy">Multi Genes</v-tab>
    </v-tabs>
    <v-card class="query-card pa-5 mb-5" variant="flat" border>
      <v-progress-linear v-if="initialLoading" indeterminate class="mb-4" />
      <v-form @submit.prevent="submit">
        <v-select v-model="form.species" label="Species" :items="speciesOptions" :disabled="busy || initialLoading" variant="outlined" density="comfortable" />
        <v-select v-if="form.species === 'mouse'" v-model="form.method" label="Method" :items="[{ title: 'FACS', value: 'facs' }, { title: 'Droplet', value: 'droplet' }]" :disabled="busy" variant="outlined" density="comfortable" />
        <v-select v-model="form.dataset" label="Dataset" :items="datasetOptions" item-title="label" item-value="id" :disabled="busy || initialLoading" variant="outlined" density="comfortable" />
        <v-textarea v-if="multi" v-model="geneList" label="Gene list" rows="2" auto-grow :disabled="busy" variant="outlined" hint="Separate SLC symbols with commas and preserve species-specific capitalization. Validation runs after Submit." persistent-hint class="mb-4" />
        <v-combobox v-else v-model="form.gene" :return-object="false" :label="view === 'query' ? 'Gene Name' : 'Gene list'" :items="geneOptions" :loading="genesLoading" :disabled="busy || genesLoading || initialLoading" variant="outlined" density="comfortable" no-data-text="No matching gene in this dataset" />
        <template v-if="view === 'diy'">
          <v-text-field :model-value="currentDataset?.group_label || 'Tissue'" label="Group by" readonly variant="outlined" density="comfortable" />
          <v-select v-model="scaled" label="Figure type" :items="[{ title: 'Dotplot', value: false }, { title: 'Dotplot (Scaled)', value: true }]" :disabled="busy" variant="outlined" density="comfortable" />
          <v-select v-model="figureParameter" label="Figure parameter" :items="[{ title: 'Default', value: 'default' }, { title: 'Custom', value: 'custom' }]" :disabled="busy" variant="outlined" density="comfortable" />
          <div v-if="customFigure" class="figure-parameter-grid mb-4">
            <v-slider v-model="customWidth" label="Width (in)" :min="6" :max="30" :step="0.5" thumb-label="always" :disabled="busy" color="primary" />
            <v-slider v-model="customHeight" label="Height (in)" :min="2" :max="20" :step="0.5" thumb-label="always" :disabled="busy" color="primary" />
          </div>
        </template>
        <div class="submit-row">
          <p class="text-body-2"><strong>Note:</strong> Large datasets may take a little longer to load. Please wait for the results and avoid submitting the same query repeatedly.</p>
          <v-btn type="submit" color="primary" :disabled="busy || initialLoading || genesLoading || !form.dataset" :loading="busy">Submit</v-btn>
        </div>
      </v-form>
    </v-card>
    <v-alert v-if="error" type="error" variant="tonal" class="mb-5 error-text">{{ error }}</v-alert>
    <div v-if="busy" class="loading-status pa-5 mb-5" role="status" aria-live="polite"><v-progress-circular indeterminate color="primary" /><span>Loading and preparing results. Please wait…</span></div>
    <HumanGeneDetails v-if="view === 'query' && info" :info="info" />
    <v-alert v-if="infoError" type="info" variant="tonal" class="mb-4">{{ infoError }}</v-alert>
    <template v-if="view === 'query' && result">
      <v-alert v-if="result.umap_available === false" type="info" variant="tonal" class="mb-5">UMAP coordinates are unavailable for this dataset. Gene expression is shown in the Dotplot below.</v-alert>
      <v-card v-if="result.dimplot && result.legend" class="pa-4 mb-5" variant="flat" border>
        <h2 class="text-h6 mb-3">{{ datasetLabel(result.dataset) }} — {{ currentDataset?.group_label }}</h2>
        <div class="dim-row">
          <WebpFigure :key="result.dimplot" :src="preview(result.dimplot)" label="DimPlot" @loaded="figureDone" @failed="figureFailed" />
          <WebpFigure :key="result.legend" :src="preview(result.legend)" label="DimPlot legend" @loaded="figureDone" @failed="figureFailed" />
        </div>
      </v-card>
      <v-card v-if="result.featureplot" class="pa-4 mb-5" variant="flat" border>
        <h2 class="text-h6 mb-3">{{ result.gene }} expression</h2>
        <div ref="featurePanel" class="feature-panel"><WebpFigure :key="result.featureplot" :src="preview(result.featureplot)" label="FeaturePlot" @loaded="figureDone" @failed="figureFailed" /></div>
      </v-card>
      <v-card v-if="dotUrl" class="pa-4 mb-5" variant="flat" border>
        <h2 class="text-h6 mb-3">{{ result.gene }} — Dotplot</h2>
        <WebpFigure v-if="dotPreviewUrl" :key="dotPreviewUrl" :src="dotPreviewUrl" label="SLC Dotplot" @loaded="figureDone" @failed="figureFailed" />
      </v-card>
      <div class="download-row mb-6">
        <v-btn color="primary" :loading="downloading" @click="downloadAll">Download PDF</v-btn>
        <v-btn v-if="result.dimplot" variant="text" @click="downloadOne(result.dimplot, 'Dimplot.pdf')">DimPlot</v-btn>
        <v-btn v-if="result.legend" variant="text" @click="downloadOne(result.legend, 'Dimplot_legend.pdf')">Legend</v-btn>
        <v-btn v-if="result.featureplot" variant="text" @click="downloadOne(result.featureplot, `${result.gene}_Featureplot.pdf`)">FeaturePlot</v-btn>
        <v-btn v-if="dotUrl" variant="text" @click="downloadOne(dotUrl, dotName)">Dotplot</v-btn>
        <p v-if="queryFigureCount > 1" class="text-caption">Downloads {{ queryFigureCount }} PDFs. If your browser blocks multiple downloads, use the individual links.</p>
      </div>
    </template>
    <v-card v-if="view === 'diy' && dotUrl" class="pa-4 mb-6" variant="flat" border>
      <WebpFigure v-if="dotPreviewUrl" :key="dotPreviewUrl" :src="dotPreviewUrl" label="SLC Dotplot" @loaded="figureDone" @failed="figureFailed" />
      <div class="download-row mt-4">
        <v-btn color="primary" @click="downloadOne(dotUrl, dotName)">Download PDF</v-btn>
        <v-btn color="primary" variant="outlined" :loading="pngDownloading" @click="downloadPng">Download PNG (300 dpi)</v-btn>
      </div>
    </v-card>
  </div>
</template>
<style scoped>
.singlecell-page { padding: 16px 20px; width: 100%; }
.query-card { overflow: visible; }
.submit-row { display: flex; align-items: center; gap: 24px; justify-content: space-between; }
.submit-row p { max-width: 850px; }
.dim-row { display: grid; grid-template-columns: minmax(0, 2fr) minmax(200px, 1fr); gap: 16px; align-items: start; }
.feature-panel { max-width: 1050px; margin: auto; }
.loading-status { display: flex; align-items: center; justify-content: center; gap: 16px; }
.download-row { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
.download-row p { width: 100%; }
.figure-parameter-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 28px; padding: 8px 10px 0; }
.error-text { white-space: pre-line; }
@media(max-width: 700px) { .singlecell-page { padding: 12px 8px; } .dim-row, .figure-parameter-grid { grid-template-columns: 1fr; } .submit-row { flex-direction: column; align-items: stretch; } }
</style>
