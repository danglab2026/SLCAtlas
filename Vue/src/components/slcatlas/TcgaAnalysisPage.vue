<script setup lang="ts">
import axios from 'axios'
import { computed, onMounted, ref, watch } from 'vue'

const props = defineProps<{ view: 'pancancer' | 'single' | 'stage' | 'survival'; title: string }>()
import { API_BASE } from '@/utils/apiBase'
const R_SERVER_URL = API_BASE
const gene = ref<string | null>('SLC22A12')
const cancer = ref<string | null>('KIRC')
const cutoff = ref('Median')
const low = ref(50)
const high = ref(50)
const error = ref('')
const loadingOptions = ref(true)
const genes = ref<string[]>([])
const cancers = ref<{ cancer: string; normal_n: number; diy_enabled: boolean }[]>([])
const stageCancers = ref<Record<string, string[]>>({})
const normalizedGene = computed(() => (gene.value || '').trim().toUpperCase())
const plotParams = ref<Record<string, string | number> | null>(null)
const cancerOptions = computed(() => cancers.value.map(row => {
  const noNormal = props.view === 'single' && !row.diy_enabled
  const noStage = props.view === 'stage' && !(stageCancers.value[normalizedGene.value] || []).includes(row.cancer)
  const disabled = noNormal || noStage
  return {
    title: row.cancer + (noNormal ? ' (no normal control)' : noStage ? ' (stage analysis unavailable)' : ''),
    value: row.cancer,
    props: { disabled, 'aria-disabled': disabled ? 'true' : 'false' },
  }
}))
// Clear a formerly selected cancer when a new gene makes it unavailable.
watch(cancerOptions, options => {
  if (!loadingOptions.value && props.view === 'stage' && genes.value.includes(normalizedGene.value) && cancer.value &&
      !options.some(option => option.value === cancer.value && !option.props.disabled)) cancer.value = null
})
// Editing only clears an old validation message; analysis runs on Plot click.
watch([gene, cancer, cutoff, low, high], () => { error.value = '' })
watch(cutoff, value => {
  low.value = value === 'Median' ? 50 : 25
  high.value = value === 'Median' ? 50 : 75
})
watch(() => props.view, () => { plotParams.value = null; error.value = '' })
async function loadOptions() {
  loadingOptions.value = true
  error.value = ''
  try {
    const response = await axios.get(`${R_SERVER_URL}/tcga/options`)
    genes.value = response.data.genes
    cancers.value = response.data.cancers
    stageCancers.value = response.data.stage_cancers || {}
  } catch { error.value = 'Unable to load TCGA options. Please check the R backend and retry.' }
  finally { loadingOptions.value = false }
}
onMounted(loadOptions)

function plot() {
  error.value = ''
  const symbol = (gene.value || '').trim().toUpperCase()
  if (!genes.value.includes(symbol)) {
    error.value = 'Please select an SLC gene from the list.'
    return
  }
  if (props.view !== 'pancancer' && !cancers.value.some(row => row.cancer === cancer.value)) {
    error.value = 'Please select a cancer type.'
    return
  }
  if (props.view === 'single' && !cancers.value.find(row => row.cancer === cancer.value)?.diy_enabled) {
    error.value = 'This cancer has no normal control samples. Please select another cancer.'
    return
  }
  if (props.view === 'stage' && !(stageCancers.value[symbol] || []).includes(cancer.value || '')) {
    error.value = 'Please select a cancer with available stage analysis for this gene.'
    return
  }
  if (props.view === 'survival' && cutoff.value === 'Custom' &&
      (!Number.isFinite(Number(low.value)) || !Number.isFinite(Number(high.value)) ||
       Number(low.value) < 1 || Number(high.value) > 99 || Number(low.value) >= Number(high.value))) {
    error.value = 'Custom percentiles must satisfy 1 ≤ Cutoff-Low < Cutoff-High ≤ 99.'
    return
  }
  plotParams.value = {
    gene_name: symbol, view: props.view,
    cancer: props.view === 'pancancer' ? '' : (cancer.value || ''),
    cutoff: cutoff.value,
    low: cutoff.value === 'Custom' ? Number(low.value) : 25,
    high: cutoff.value === 'Custom' ? Number(high.value) : 75,
  }
}
</script>

<template>
  <section class="tcga-page">
    <h1 class="text-h5 font-weight-bold">{{ title }}</h1>
    <div class="tcga-workspace">
      <v-card class="tcga-options pa-4 rounded-lg" elevation="2">
        <h2 class="text-subtitle-1 font-weight-bold mb-4">Options</h2>
        <v-combobox v-model="gene" :items="genes" :return-object="false"
          label="SLC gene" placeholder="Select or search SLC genes" variant="outlined"
          density="compact" hide-details clearable :loading="loadingOptions"
          :menu-props="{ maxHeight: 300 }" no-data-text="No matching SLC gene"
          class="mb-4" />
        <v-select v-if="view !== 'pancancer'" v-model="cancer" :items="cancerOptions"
          label="Cancer type" variant="outlined" density="compact" hide-details class="mb-4"
          :menu-props="{ maxHeight: 300 }" :loading="loadingOptions" />
        <template v-if="view === 'survival'">
          <v-select v-model="cutoff" :items="['Median', 'Quartile', 'Custom']"
            label="Group Cutoff" variant="outlined" density="compact" hide-details class="mb-4" />
          <div class="tcga-cutoffs mb-3">
            <v-text-field v-model.number="high" type="number" min="1" max="99"
              label="Cutoff-High (%)" :disabled="cutoff !== 'Custom'" variant="outlined" density="compact" hide-details />
            <v-text-field v-model.number="low" type="number" min="1" max="99"
              label="Cutoff-Low (%)" :disabled="cutoff !== 'Custom'" variant="outlined" density="compact" hide-details />
          </div>
          <p class="text-caption mb-4">Cutoffs are expression percentiles. Patients between the low and high cutoffs are excluded.</p>
        </template>
        <v-alert v-if="error" type="warning" variant="tonal" density="compact" class="mb-3">{{ error }}</v-alert>
        <v-btn block color="primary" :disabled="loadingOptions || !genes.length" @click="plot">Plot</v-btn>
        <v-btn v-if="!loadingOptions && !genes.length" block variant="text" class="mt-2" @click="loadOptions">Retry loading options</v-btn>
      </v-card>
      <v-card class="tcga-result-card pa-4 rounded-lg" elevation="2">
        <TcgaPlot :server-url="R_SERVER_URL" :params="plotParams" fit-viewport />
      </v-card>
    </div>
  </section>
</template>

<style scoped>
.tcga-page {
  height: calc(100dvh - var(--v-layout-top, 64px) - var(--v-layout-bottom, 24px));
  padding: 16px 24px;
  display: flex;
  flex-direction: column;
  gap: 16px;
  box-sizing: border-box;
}
.tcga-workspace { display: grid; grid-template-columns: 290px minmax(0, 1fr); gap: 16px; flex: 1; min-height: 0; }
.tcga-options { align-self: start; overflow: visible; }
.tcga-cutoffs { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
.tcga-result-card { display: flex; flex-direction: column; min-height: 0; }
@media (max-width: 959px) {
  .tcga-page { height: auto; padding: 12px; }
  .tcga-workspace { grid-template-columns: 1fr; }
  .tcga-result-card { height: min(70dvh, 650px); min-height: 320px; }
}
@media (min-width: 960px) and (max-height: 600px) {
  .tcga-page { min-height: 480px; }
}
</style>
