<script setup lang="ts">
import { ref, watch } from 'vue'
const props = defineProps<{ src: string; label: string }>()
const emit = defineEmits<{ loaded: []; failed: [message: string] }>()
const loading = ref(true)
const error = ref(false)
watch(() => props.src, () => { loading.value = true; error.value = false })
function loaded() { loading.value = false; emit('loaded') }
function failed() { loading.value = false; error.value = true; emit('failed', 'Preview unavailable. Please download the original PDF below.') }
</script>
<template>
  <div :aria-busy="loading">
    <div v-if="loading" class="text-center pa-4"><v-progress-circular indeterminate color="primary" /></div>
    <v-alert v-if="error" type="warning" variant="tonal">Preview unavailable. The original PDF can still be downloaded below.</v-alert>
    <img :key="src" :src="src" :alt="label" v-show="!loading && !error" decoding="async" @load="loaded" @error="failed" />
  </div>
</template>
<style scoped>
img { display: block; width: 100%; height: auto; }
</style>
