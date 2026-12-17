<script setup lang="ts">
import axios from 'axios'
import { onBeforeUnmount, ref, watch } from 'vue'

const props = defineProps<{
  serverUrl: string
  params: Record<string, string | number> | null
  fitViewport?: boolean
}>()
const loading = ref(false)
const downloading = ref(false)
const error = ref('')
const imageUrl = ref('')
let revision = 0
let controller: AbortController | undefined

async function errorText(err: unknown) {
  if (axios.isAxiosError(err) && err.response?.data instanceof Blob) {
    try { return JSON.parse(await err.response.data.text()).message || 'Analysis unavailable.' } catch { /* fall through */ }
  }
  return 'Unable to generate the plot. Please check the analysis server and try again.'
}

watch(() => props.params, async (params) => {
  const id = ++revision
  controller?.abort()
  controller = new AbortController()
  if (imageUrl.value) URL.revokeObjectURL(imageUrl.value)
  imageUrl.value = ''
  error.value = ''
  loading.value = Boolean(params)
  if (!params) return
  try {
    const response = await axios.get(`${props.serverUrl}/tcga/plot`, {
      params, responseType: 'blob', signal: controller.signal,
    })
    if (id === revision) imageUrl.value = URL.createObjectURL(response.data)
  } catch (err) {
    if (!axios.isCancel(err)) {
      const message = await errorText(err)
      if (id === revision) error.value = message
    }
  } finally {
    if (id === revision) loading.value = false
  }
}, { immediate: true })

async function download() {
  if (!props.params) return
  const params = { ...props.params }
  const id = revision
  downloading.value = true
  try {
    const response = await axios.get(`${props.serverUrl}/tcga/download`, { params, responseType: 'blob' })
    const url = URL.createObjectURL(response.data)
    const a = document.createElement('a')
    a.href = url
    a.download = [params.view, params.gene_name, params.cancer, params.cutoff].filter(Boolean).join('_') + '.pdf'
    document.body.appendChild(a)
    a.click()
    a.remove()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  } catch (err) {
    const message = await errorText(err)
    if (id === revision) error.value = message
  } finally { downloading.value = false }
}
onBeforeUnmount(() => {
  revision++
  controller?.abort()
  if (imageUrl.value) URL.revokeObjectURL(imageUrl.value)
})
</script>

<template>
  <div aria-live="polite" class="tcga-renderer" :class="{ 'tcga-renderer-fit': fitViewport }">
    <div v-if="loading" class="d-flex justify-center py-16">
      <v-progress-circular indeterminate color="primary" size="56" />
    </div>
    <v-alert v-if="error" type="warning" variant="tonal" class="mb-4">{{ error }}</v-alert>
    <template v-if="imageUrl">
      <div class="tcga-image-frame">
      <img :src="imageUrl" :alt="`${params?.gene_name} TCGA ${params?.view} plot`"
        class="tcga-result" :class="{ 'tcga-result-narrow': params?.view === 'single' }" />
      </div>
      <div class="text-center mt-3 tcga-download">
        <v-btn variant="outlined" color="primary" :loading="downloading" @click="download">Download PDF</v-btn>
      </div>
    </template>
    <p v-if="!params" class="text-medium-emphasis pa-8 text-center">Select a gene and analysis options, then click Plot.</p>
  </div>
</template>

<style scoped>
.tcga-result { display: block; width: 100%; height: auto; margin: auto; }
.tcga-result-narrow { max-width: 560px; }
.tcga-renderer-fit { display: flex; flex-direction: column; flex: 1; min-height: 0; }
.tcga-renderer-fit .tcga-image-frame { flex: 1; min-height: 0; }
.tcga-renderer-fit .tcga-result { width: 100%; height: 100%; max-width: none; object-fit: contain; }
.tcga-download { flex: 0 0 auto; }
</style>
