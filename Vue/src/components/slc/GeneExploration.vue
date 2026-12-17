<script setup lang="ts">

import { ref, onMounted, onBeforeUnmount, nextTick, watch } from 'vue'
import axios from 'axios'
import { datasetLabel } from '@/utils/datasetLabel'
import Plotly from 'plotly.js-dist-min'
import { SLC_SPECIES_OPTIONS } from '@/constants/slcSpecies'
import DegResultsTable from './DegResultsTable.vue'

import { API_BASE } from '@/utils/apiBase'
const R_SERVER_URL = API_BASE

// --- 状态数据 ---
const methodOptions = [
  { title: 'Droplet', value: 'droplet' },
  { title: 'FACS', value: 'facs' },
]

const species = ref('Human')
const method = ref('droplet')
const datasets = ref<string[]>([])
const dataset = ref<string | null>(null)
const isFetchingDatasets = ref(false)

const log2fc = ref(4)
const topn = ref(3)
const minPct = ref(5)
const padjCutoff = ref<number | string>(0.05)
const figureType = ref('Standard')
const percentHelp = ref(false)
const pOptions = [0.05, 0.01, 0.001, 0.0001].map(value => ({ title: String(value), value: value as number | string }))
pOptions.push({ title: 'No filter', value: 'none' })
const resultRows = ref<Record<string, any>[]>([])
const resultWarning = ref('')
const submittedParams = ref<Record<string, string | number> | null>(null)
const plotWidth = ref(800)
const plotHeight = ref(800)

const loading = ref(false)
const downloading = ref(false)
const errorMsg = ref('')
const plotDiv = ref<HTMLElement | null>(null) // Plotly 图表挂载点

const hasPlot = ref(false)
onBeforeUnmount(() => { if (plotDiv.value) Plotly.purge(plotDiv.value) })

// --- 获取数据集列表 ---
async function updateDatasets() {
  isFetchingDatasets.value = true
  datasets.value = []
  dataset.value = null
  
  try {
    const res = await axios.get(`${R_SERVER_URL}/meta/datasets`, {
      params: { species: species.value, method: method.value }
    })
    datasets.value = res.data
    if (datasets.value.length > 0) {
      dataset.value = datasets.value.find(name => /^all[\s_-]*tissues?$/i.test(name)) ?? datasets.value[0]
    }
  } catch (err) {
    console.error("Fetch datasets failed", err)
  } finally {
    isFetchingDatasets.value = false
  }
}

// 监听物种和方法的改变，自动刷新数据集
watch([species, method], () => {
  updateDatasets()
})

onMounted(() => {
  updateDatasets()
})

// --- 绘图逻辑 (Plotly JSON) ---
function validParameters() {
  const cutoff = Number(log2fc.value), count = Number(topn.value)
  if (!Number.isFinite(Number(minPct.value)) || Number(minPct.value) < 1 || Number(minPct.value) > 100) {
    errorMsg.value = 'Minimum Percent Expressed must be between 1 and 100%.'
    return false
  }
  if (String(log2fc.value).trim() === '' || !Number.isFinite(cutoff) || cutoff < 0 || cutoff > 5 ||
      !Number.isInteger(count) || count < 1 || count > 30) {
    errorMsg.value = 'Log2FC Cutoff must be between 0 and 5. Top N must be an integer between 1 and 30.'
    return false
  }
  return true
}
async function handlePlot() {
  if (!validParameters()) return
  if (!dataset.value) return
  
  loading.value = true
  hasPlot.value = false
  errorMsg.value = ''
  resultRows.value = []
  resultWarning.value = ''
  submittedParams.value = null
  const requestParams = {
    species: species.value, dataset: dataset.value, method: method.value,
    log2fc: log2fc.value, topn: topn.value, min_pct: minPct.value,
    padj_mode: padjCutoff.value === 'none' ? 'Default' : 'Custom',
    padj_cutoff: padjCutoff.value === 'none' ? 0.05 : padjCutoff.value, figure_type: figureType.value,
  }
  
  try {
    const res = await axios.get(`${R_SERVER_URL}/plot/bubble_degs_json`, {
      params: {
        ...requestParams,
        t: Date.now()
      }
    })

    const fig = res.data

    if (fig.error) {
      errorMsg.value = fig.error
      if (plotDiv.value) Plotly.purge(plotDiv.value)
      return
    }

    // 调整图表尺寸和边距以适应网页
    fig.layout = fig.layout || {}
    fig.layout.width = plotWidth.value
    fig.layout.height = plotHeight.value
    fig.layout.margin = { l: 150, r: 50, b: 100, t: 50 }
    fig.layout.yaxis = fig.layout.yaxis || {}
    fig.layout.yaxis.automargin = true

    if (plotDiv.value) {
      hasPlot.value = true
      await nextTick()
      await Plotly.newPlot(plotDiv.value, fig.data, fig.layout, { responsive: true })
      hasPlot.value = true
      resultRows.value = fig.table || []
      resultWarning.value = fig.warning || ''
      submittedParams.value = requestParams
    }

  } catch (err) {
    console.error(err)
    errorMsg.value = 'Failed to load plot. Ensure the backend is running.'
  } finally {
    loading.value = false
  }
}

// --- 下载 PDF ---
async function downloadPdf() {
  if (!submittedParams.value) return
  downloading.value = true
  errorMsg.value = ''

  try {
    const params = new URLSearchParams(Object.entries({ ...submittedParams.value, width: plotWidth.value / 1.5, height: plotHeight.value / 1.5 }).map(([k,v]) => [k,String(v)]))
    const url = `${R_SERVER_URL}/download/bubble_degs?${params}`
    const response = await fetch(url)
    
    if (!response.ok) throw new Error("Download failed")
    
    const blob = await response.blob()
    const blobUrl = window.URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.style.display = 'none'
    a.href = blobUrl
    a.download = `DEGs_${submittedParams.value.species}_${submittedParams.value.dataset}.pdf`
    
    document.body.appendChild(a)
    a.click()
    
    window.URL.revokeObjectURL(blobUrl)
    document.body.removeChild(a)
  } catch (err) {
    console.error(err)
    errorMsg.value = "Failed to download PDF."
  } finally {
    downloading.value = false
  }
}
</script>

<template>
  <v-alert v-if="errorMsg" position="fixed" location="top end" class="ma-6 elevation-10"
    style="z-index: 2000; max-width: 450px;" color="error" closable @click:close="errorMsg = ''">
    <v-alert-title class="text-h6 font-weight-bold mb-1">Notice</v-alert-title>
    <div class="text-body-2 mb-3">{{ errorMsg }}</div>
  </v-alert>

  <section class="bubble-page">

    <div class="bubble-workspace">
      <div class="bubble-options">
        <v-card elevation="2" class="pa-4 rounded-lg">
          <div class="text-subtitle-1 font-weight-bold mb-3" style="color: #264585;">Options</div>
          
          <v-select label="Species" v-model="species" :items="SLC_SPECIES_OPTIONS" variant="outlined" density="compact" hide-details class="mb-3"></v-select>
          
          <v-select v-if="species === 'Mouse'" label="Method" v-model="method" :items="methodOptions" variant="outlined" density="compact" hide-details class="mb-3"></v-select>
          
          <v-select label="Dataset" v-model="dataset" :items="datasets.map(value => ({ title: datasetLabel(value), value }))" :loading="isFetchingDatasets" :disabled="isFetchingDatasets" placeholder="Loading..." variant="outlined" density="compact" hide-details class="mb-3"></v-select>

          <v-divider class="my-3"></v-divider>

          <v-text-field label="Log2FC Cutoff" v-model="log2fc" type="number" min="0" max="5" step="0.5" variant="outlined" density="compact" hide-details class="mb-3"></v-text-field>
          <v-text-field label="Top N" v-model="topn" type="number" min="1" max="30" step="1" variant="outlined" density="compact" hide-details class="mb-4"></v-text-field>
          <div class="d-flex align-center ga-1 mb-3">
            <v-text-field label="Minimum Percent Expressed (%)" v-model="minPct" type="number" min="1" max="100" step="1" variant="outlined" density="compact" hide-details />
            <v-btn size="small" variant="text" aria-label="About minimum percent expressed" @click="percentHelp = true">?</v-btn>
          </div>
          <v-dialog v-model="percentHelp" max-width="430">
            <v-card title="Minimum Percent Expressed" text="Minimum percentage of cells expressing the gene in the target group (DEG pct.1). All filters are applied before selecting Top N by Log2FC.">
              <v-card-actions><v-btn @click="percentHelp = false">Close</v-btn></v-card-actions>
            </v-card>
          </v-dialog>
          <v-select label="Adjusted P-value Cutoff (<)" v-model="padjCutoff" :items="pOptions" variant="outlined" density="compact" hide-details class="mb-3" />
          <v-select label="Figure type" v-model="figureType" :items="['Standard', 'Scaled']" variant="outlined" density="compact" hide-details class="mb-3" />

          <v-btn color="primary" block class="mb-3" :loading="loading" :disabled="!dataset" @click="handlePlot">
            Plot
          </v-btn>
          <v-btn color="secondary" variant="outlined" block :loading="downloading" :disabled="!submittedParams || loading" prepend-icon="mdi-download" @click="downloadPdf">
            Download PDF
          </v-btn>

          <v-divider class="my-4"></v-divider>
          <p class="text-caption mb-3">If the Dotplot is too narrow or too short, adjust Width and Height below, then click Plot again.</p>
          <div class="text-caption font-weight-bold mb-2">Image Size (px)</div>
          <v-slider v-model="plotWidth" min="200" max="3000" step="100" label="Width" thumb-label density="compact"></v-slider>
          <v-slider v-model="plotHeight" min="200" max="3000" step="100" label="Height" thumb-label density="compact"></v-slider>
        </v-card>
      </div>

      <div class="bubble-results">
        <v-card elevation="2" class="pa-4 rounded-lg bubble-result-card">
          <div class="bubble-viewport">
            <div v-show="hasPlot" ref="plotDiv" class="bubble-plot"></div>
            <div v-if="loading" class="bubble-status">
              <v-progress-circular indeterminate color="primary" size="56" />
            </div>
            <div v-else-if="!hasPlot" class="bubble-status text-center text-medium-emphasis">
              <div>Select options and click Plot<br>
                <span class="text-caption">The "All tissues" dataset is TS SLC, while other datasets are CTS SLC.</span>
              </div>
            </div>
          </div>
        </v-card>
      </div>
    </div>
    <DegResultsTable v-if="hasPlot" :rows="resultRows" :warning="resultWarning" />
  </section>
</template>

<style scoped src="@/assets/styles/bubble-analysis.css"></style>
