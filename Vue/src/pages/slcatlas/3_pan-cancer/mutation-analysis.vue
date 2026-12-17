<script setup lang="ts">
import axios from 'axios'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'

definePage({ meta: { title: 'Mutation Analysis', icon: 'mdi-dna', drawerIndex: 4 } })
type Params = { gene_name: string; view: string; cancer: string; scope: string }
type Row = Record<string, string | number | boolean | null>
type Result = { events: Row[]; variants: Row[]; event_n: number; variant_n: number;
  mutated_n: number; profiled_n: number; statistics: { wt_n: number; mutant_n: number; note: string }[] | null }
import { API_BASE } from '@/utils/apiBase'
const server = API_BASE
const tab = ref('overview')
const gene = ref<string | null>('SLC22A12')
const cancer = ref('')
const expressionCancer = ref('KIRC')
const scope = ref('protein_altering')
const overview = ref('frequency')
const genes = ref<string[]>([])
const cancers = ref<string[]>([])
const optionsLoading = ref(true)
const loading = ref(false)
const downloading = ref('')
const error = ref('')
const image = ref('')
const result = ref<Result | null>(null)
const committed = ref<Params | null>(null)
const search = ref('')
const tableView = ref('variants')
let revision = 0
let controller: AbortController | undefined
const view = computed(() => tab.value === 'overview' ? overview.value : tab.value === 'variants' ? 'position' : 'expression')
const cancerItems = computed(() => [{ title: 'All cancers', value: '' }, ...cancers.value.map(c => ({ title: c, value: c }))])
const draft = computed<Params>(() => ({ gene_name: (gene.value || '').trim().toUpperCase(), view: view.value,
  cancer: tab.value === 'expression' ? expressionCancer.value : cancer.value, scope: scope.value }))
const dirty = computed(() => committed.value && JSON.stringify(committed.value) !== JSON.stringify(draft.value))
const rows = computed(() => (tableView.value === 'variants' ? result.value?.variants : result.value?.events) || [])
const headers = computed(() => (tableView.value === 'variants'
  ? [['Variant','variant_id'],['Chromosome','chrom'],['Start','start'],['End','end'],['Ref','ref'],['Alt','alt'],
      ['Patients','patient_n'],['Cancer types','cancers'],['Protein change','protein_changes'],['Consequence','consequences']]
  : [['Sample','Sample_ID'],['Cancer','Cancer'],['Chromosome','chrom'],['Start','start'],['End','end'],['Ref','ref'],
      ['Alt','alt'],['Protein change','Amino_Acid_Change'],['Consequence','effect'],['VAF','dna_vaf']])
  .map(([title, key]) => ({ title: title!, key: key! })))

async function message(err: unknown) {
  if (axios.isAxiosError(err)) {
    if (err.response?.data instanceof Blob) {
      try { return JSON.parse(await err.response.data.text()).message || 'Analysis unavailable.' } catch { /* generic below */ }
    } else if (err.response?.data?.message) return err.response.data.message
  }
  return 'Unable to load mutation results. Please check the R backend and retry.'
}
function clearResult() {
  revision++
  controller?.abort()
  if (image.value) URL.revokeObjectURL(image.value)
  image.value = ''; result.value = null; committed.value = null; loading.value = false; error.value = ''
}
watch(tab, clearResult)
watch([gene, cancer, expressionCancer, scope, overview], () => { error.value = '' })
async function loadOptions() {
  optionsLoading.value = true
  try {
    const { data } = await axios.get(`${server}/tcga/mutation/options`)
    genes.value = data.genes; cancers.value = data.cancers; error.value = ''
  } catch (e) { error.value = await message(e) }
  finally { optionsLoading.value = false }
}
async function query() {
  error.value = ''
  const params = { ...draft.value }
  if (!genes.value.includes(params.gene_name)) { error.value = 'Please select an SLC gene from the list.'; return }
  if ((params.cancer && !cancers.value.includes(params.cancer)) || (params.view === 'expression' && !params.cancer)) {
    error.value = 'Please select a cancer type.'; return
  }
  clearResult()
  const id = revision
  controller = new AbortController()
  loading.value = true
  try {
    const [dataResponse, plotResponse] = await Promise.all([
      axios.get(`${server}/tcga/mutation/query`, { params, signal: controller.signal }),
      axios.get(`${server}/tcga/mutation/plot`, { params, responseType: 'blob', signal: controller.signal }),
    ])
    if (id !== revision) return
    result.value = dataResponse.data
    image.value = URL.createObjectURL(plotResponse.data)
    committed.value = params
    search.value = ''
  } catch (e) {
    if (!axios.isCancel(e)) { const text = await message(e); if (id === revision) error.value = text }
  } finally { if (id === revision) loading.value = false }
}
async function download(format: string) {
  if (!committed.value) return
  const params = { ...committed.value, format }
  const id = revision
  downloading.value = format
  try {
    const { data } = await axios.get(`${server}/tcga/mutation/download`, { params, responseType: 'blob' })
    const url = URL.createObjectURL(data)
    const a = document.createElement('a')
    a.href = url; a.download = `mutation_${params.gene_name}_${params.cancer || 'PANCAN'}_${params.scope}_${params.view}.${format}`
    document.body.appendChild(a); a.click(); a.remove()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  } catch (e) { const text = await message(e); if (id === revision) error.value = text }
  finally { downloading.value = '' }
}
onMounted(loadOptions)
onBeforeUnmount(clearResult)
</script>

<template>
  <section class="mutation-page">
    <h1 class="text-h5 font-weight-bold">Mutation Analysis</h1>
    <v-tabs v-model="tab" color="primary" class="mutation-tabs" show-arrows>
      <v-tab value="overview">Mutation Overview</v-tab>
      <v-tab value="variants">Variant Explorer</v-tab>
      <v-tab value="expression">Mutant vs WT</v-tab>
    </v-tabs>
    <div class="mutation-workspace">
      <v-card class="mutation-options pa-4" elevation="2">
        <h2 class="text-subtitle-1 font-weight-bold mb-4">Options</h2>
        <v-combobox v-model="gene" :items="genes" :return-object="false" label="SLC gene"
          placeholder="Select or search SLC genes" clearable variant="outlined" density="compact"
          hide-details :loading="optionsLoading" :menu-props="{ maxHeight: 300 }" class="mb-4" />
        <v-select v-if="tab === 'expression'" v-model="expressionCancer" :items="cancers" label="Cancer type"
          variant="outlined" density="compact" hide-details class="mb-4" :menu-props="{ maxHeight: 300 }" />
        <v-select v-else v-model="cancer" :items="cancerItems" label="Cancer type"
          variant="outlined" density="compact" hide-details class="mb-4" :menu-props="{ maxHeight: 300 }" />
        <v-select v-model="scope" label="Variant scope" :items="[
          { title: 'Protein-altering / essential splice', value: 'protein_altering' },
          { title: 'All PASS variants', value: 'all_pass' }]"
          variant="outlined" density="compact" hide-details class="mb-4" />
        <v-select v-if="tab === 'overview'" v-model="overview" label="Display" :items="[
          { title: 'Mutation frequency', value: 'frequency' }, { title: 'Consequence composition', value: 'type' }]"
          variant="outlined" density="compact" hide-details class="mb-4" />
        <v-btn block color="primary" :loading="loading" :disabled="optionsLoading || !genes.length" @click="query">Query</v-btn>
        <v-btn v-if="!optionsLoading && !genes.length" block variant="text" @click="loadOptions">Retry loading options</v-btn>
      </v-card>
      <v-card class="mutation-result pa-4" elevation="2" aria-live="polite">
        <v-alert v-if="error" type="warning" variant="tonal" density="compact" class="mb-3">{{ error }}</v-alert>
        <v-alert v-if="dirty" type="info" variant="tonal" density="compact" class="mb-2">Options changed. Click Query to update; downloads still use the displayed result.</v-alert>
        <div v-if="loading" class="text-center pa-10"><v-progress-circular indeterminate color="primary" /></div>
        <template v-if="result && committed">
          <div class="text-body-2 mb-2">
            <strong>{{ committed.gene_name }}</strong> · {{ committed.cancer || 'All cancers' }} ·
            <template v-if="committed.view === 'expression' && result.statistics?.[0]">
              Matched expression: WT n={{ result.statistics[0].wt_n }}, Mutant n={{ result.statistics[0].mutant_n }}
            </template>
            <template v-else>{{ result.mutated_n }} affected patients / {{ result.profiled_n }} eligible ·
              {{ result.event_n }} events · {{ result.variant_n }} distinct variants</template>
          </div>
          <div class="mutation-image"><img :src="image" :alt="`${committed.gene_name} ${committed.view} mutation plot`" /></div>
          <div class="d-flex justify-center flex-wrap ga-2 mt-3">
            <v-btn v-for="format in ['png', 'pdf', 'csv']" :key="format" size="small" color="primary" variant="outlined"
              :loading="downloading === format" :disabled="!!downloading" @click="download(format)">Download {{ format.toUpperCase() }}</v-btn>
          </div>
          <p class="text-caption mt-3 mb-0">{{ tab === 'expression'
            ? 'WT means no qualifying variant detected. Only exact sample matches enter expression comparisons; groups below 5 are descriptive only.'
            : 'Frequency counts patients; composition counts events. Denominators cover eligible patients represented in the source mutation dataset, not all TCGA patients.' }}</p>
        </template>
        <p v-else-if="!loading" class="text-medium-emphasis text-center pa-8">Select a gene and analysis options, then click Query.</p>
      </v-card>
    </div>
    <v-card v-if="tab === 'variants' && result" class="pa-4 mt-4" elevation="2">
      <h2 class="text-h6 mb-2">Variant details</h2>
      <p class="text-caption mb-3">Coordinates describe variants, not whole-gene boundaries. Variant IDs correspond to this query only. VAF is an allele fraction, not a patient percentage.</p>
      <div class="table-controls">
        <v-select v-model="tableView" :items="[{ title: 'Distinct variants', value: 'variants' }, { title: 'Sample events', value: 'events' }]"
          label="Table view" density="compact" variant="outlined" hide-details />
        <v-text-field v-model="search" label="Search displayed table" density="compact" variant="outlined" hide-details clearable />
      </div>
      <v-data-table :headers="headers" :items="rows" :search="search || ''" :items-per-page="10"
        :items-per-page-options="[10, 25, 50]" density="compact" class="variant-table" no-data-text="No qualifying variants for this selection." />
      <p class="text-caption mt-2">CSV download above includes all sample events for the submitted query, not only the current table page.</p>
    </v-card>
  </section>
</template>

<style scoped>
.mutation-page { padding: 12px 24px 24px; }
.mutation-tabs { margin: 8px 0 12px; }
.mutation-workspace { display: grid; grid-template-columns: 290px minmax(0,1fr); gap: 16px; }
.mutation-options { align-self: start; overflow: visible; }
.mutation-result { display: flex; flex-direction: column; min-width: 0; }
.mutation-image { height: clamp(270px,calc(100dvh - 370px),650px); min-height: 0; }
.mutation-image img { width: 100%; height: 100%; object-fit: contain; }
.table-controls { display: grid; grid-template-columns: 220px minmax(0,1fr); gap: 16px; margin-bottom: 12px; }
.variant-table :deep(td) { max-width: 300px; overflow-wrap: anywhere; min-width: 85px; }
@media(max-width:959px) {
  .mutation-page { padding: 12px; }
  .mutation-workspace, .table-controls { grid-template-columns: 1fr; }
  .mutation-image { height: 50dvh; }
}
</style>
