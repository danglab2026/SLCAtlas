<script setup lang="ts">
import axios from 'axios'
import { ref, watch } from 'vue'

const props = defineProps<{ gene: string; serverUrl: string }>()
const params = ref<Record<string, string | number> | null>(null)
const error = ref('')
let revision = 0
watch(() => props.gene, async gene => {
  gene = gene.trim().toUpperCase()
  const id = ++revision
  params.value = null
  error.value = ''
  if (!gene) return
  try {
    const response = await axios.get(`${props.serverUrl}/check_gene`, { params: { gene_name: gene } })
    if (id !== revision) return
    const found = Array.isArray(response.data.found) ? response.data.found[0] : response.data.found
    if (found) params.value = { gene_name: gene, view: 'pancancer' }
  } catch {
    if (id === revision) error.value = 'Unable to check TCGA expression availability.'
  }
}, { immediate: true })
</script>

<template>
  <v-alert v-if="error" type="warning" variant="tonal" class="mt-6">{{ error }}</v-alert>
  <v-card v-if="params" class="mt-6 pa-6 rounded-lg" elevation="2">
    <h2 class="text-h5 font-weight-bold mb-2">Pan-Cancer Expression</h2>
    <p class="text-body-1 text-medium-emphasis mb-5">
      Gene expression across TCGA tumor and available normal tissue samples. (Box plot)
    </p>
    <TcgaPlot :server-url="serverUrl" :params="params" />
  </v-card>
</template>
