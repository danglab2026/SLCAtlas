<script setup lang="ts">
import { ref, watch, onBeforeUnmount, nextTick } from 'vue'
import { getDocument, GlobalWorkerOptions, type PDFDocumentLoadingTask } from 'pdfjs-dist'
import workerUrl from 'pdfjs-dist/build/pdf.worker.min.mjs?url'
GlobalWorkerOptions.workerSrc = workerUrl
const props = defineProps<{ src: string; label: string }>()
const emit = defineEmits<{ loaded: []; failed: [message: string] }>()
const canvas = ref<HTMLCanvasElement | null>(null)
const loading = ref(true)
const error = ref('')
let task: PDFDocumentLoadingTask | null = null
let version = 0
watch(() => props.src, async src => {
  const run = ++version
  if (task) void task.destroy()
  loading.value = true; error.value = ''
  try {
    await nextTick()
    if (!src || !canvas.value) return
    task = getDocument({ url: src })
    const pdf = await task.promise
    if (run !== version) return
    const page = await pdf.getPage(1)
    const base = page.getViewport({ scale: 1 })
    const width = Math.max(320, canvas.value.parentElement?.clientWidth || 900)
    const scale = Math.min(2, window.devicePixelRatio || 1) * width / base.width
    const viewport = page.getViewport({ scale: Math.min(scale, Math.sqrt(8000000 / (base.width * base.height))) })
    canvas.value.width = Math.ceil(viewport.width); canvas.value.height = Math.ceil(viewport.height)
    const context = canvas.value.getContext('2d')
    if (!context) throw new Error('Canvas is unavailable.')
    await page.render({ canvasContext: context, canvas: canvas.value, viewport }).promise
    if (run === version) { loading.value = false; emit('loaded') }
  } catch (e) {
    if (run !== version) return
    loading.value = false; error.value = 'Unable to display this PDF. Please retry or download it below.'
    emit('failed', error.value)
  }
}, { immediate: true, flush: 'post' })
onBeforeUnmount(() => { version++; if (task) void task.destroy() })
</script>
<template>
  <div class="pdf-figure" :aria-label="label" :aria-busy="loading">
    <div v-if="loading" class="text-center pa-6"><v-progress-circular indeterminate color="primary" /><p class="mt-2">Loading figure…</p></div>
    <v-alert v-if="error" type="warning" variant="tonal">{{ error }}</v-alert>
    <canvas ref="canvas" v-show="!loading && !error" role="img" :aria-label="label" />
  </div>
</template>
<style scoped>
.pdf-figure { width: 100%; min-width: 0; }
canvas { width: 100%; height: auto; display: block; }
</style>
