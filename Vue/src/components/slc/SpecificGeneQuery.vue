<script setup lang="ts">

import { ref, onMounted, onBeforeUnmount, nextTick, watch } from 'vue'
import axios from 'axios'
import { datasetLabel } from '@/utils/datasetLabel'
import Plotly from 'plotly.js-dist-min'
import { SLC_SPECIES_OPTIONS } from '@/constants/slcSpecies'
import DegResultsTable from './DegResultsTable.vue'

import { API_BASE } from '@/utils/apiBase'
const R_SERVER_URL = API_BASE

const methodOptions = [
  { title: 'Droplet', value: 'droplet' },
  { title: 'FACS', value: 'facs' },
]

const species = ref('Human')
const method = ref('droplet')
const datasets = ref<string[]>([])
const dataset = ref<string | null>(null)
const isFetchingDatasets = ref(false)

const genesInput = ref('') // 用户输入的目标基因
const figureType = ref('Standard')
const resultRows = ref<Record<string, any>[]>([])
const resultWarning = ref('')
const submittedParams = ref<Record<string, string> | null>(null)
const plotWidth = ref(800)
const plotHeight = ref(700)

const loading = ref(false)
const downloading = ref(false)
const errorMsg = ref('')
const plotDiv = ref<HTMLElement | null>(null)

const hasPlot = ref(false)
onBeforeUnmount(() => { if (plotDiv.value) Plotly.purge(plotDiv.value) })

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
    console.error(err)
  } finally {
    isFetchingDatasets.value = false
  }
}

watch([species, method], () => updateDatasets())

onMounted(() => updateDatasets())

// --- 绘图逻辑 (Plotly JSON) ---
async function handlePlot() {
  if (!dataset.value) return
  if (!genesInput.value.trim()) {
    errorMsg.value = "Please enter at least one gene."
    return
  }
  
  loading.value = true
  hasPlot.value = false
  errorMsg.value = ''
  resultRows.value = []
  resultWarning.value = ''
  submittedParams.value = null
  const requestParams = { species: species.value, dataset: dataset.value, method: method.value, genes: genesInput.value, figure_type: figureType.value }
  
  try {
    const res = await axios.get(`${R_SERVER_URL}/plot/bubble_specific_json`, {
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
    const rawGenes = submittedParams.value.genes || ''
    const geneStr = rawGenes.split(/[\n,;\s]+/).filter(g => g).join('_')
    const safeGeneStr = geneStr.length > 30 ? geneStr.substring(0, 30) + "..." : geneStr

    const params = new URLSearchParams({ ...submittedParams.value, width: String(plotWidth.value / 1.5), height: String(plotHeight.value / 1.5) })
    const url = `${R_SERVER_URL}/download/bubble_specific?${params}`
    const response = await fetch(url)
    
    if (!response.ok) throw new Error("Download failed")
    
    const blob = await response.blob()
    const blobUrl = window.URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.style.display = 'none'
    a.href = blobUrl
    a.download = `${submittedParams.value.species}_${submittedParams.value.dataset}_${safeGeneStr}.pdf`
    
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

          <v-textarea
            label="Enter Genes"
            v-model="genesInput"
            placeholder="Such as: SLC2A1,SLC8A1"
            variant="outlined"
            rows="3"
            density="compact" hide-details
            class="mb-4"
          ></v-textarea>
          <p class="text-caption mb-3">Separate multiple genes with English commas, for example SLC2A1,SLC8A1.</p>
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
          <v-slider v-model="plotWidth" min="200" max="2000" step="100" label="Width" thumb-label density="compact"></v-slider>
          <v-slider v-model="plotHeight" min="200" max="2000" step="100" label="Height" thumb-label density="compact"></v-slider>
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
              <div>Enter specific genes and click Plot<br>
                <span class="text-caption">The "All tissues" dataset is TS SLC, while other datasets are CTS SLC.</span>
              </div>
            </div>
          </div>
        </v-card>
      </div>
    </div>
    <DegResultsTable v-if="hasPlot" :rows="resultRows" :warning="resultWarning" specific />
  </section>
</template>

<style scoped src="@/assets/styles/bubble-analysis.css"></style>
