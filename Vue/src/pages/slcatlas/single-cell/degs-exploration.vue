<script setup lang="ts">
import { ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import GeneExploration from '@/components/slc/GeneExploration.vue'
import SpecificGeneQuery from '@/components/slc/SpecificGeneQuery.vue'
definePage({ meta: { icon: 'mdi-compass-outline', title: 'DEGs Exploration', drawerIndex: 2 } })
const route = useRoute()
const tab = ref(route.query.tab === 'specific' ? 'specific' : 'exploration')
watch(() => route.query.tab, value => { tab.value = value === 'specific' ? 'specific' : 'exploration' })
</script>
<template>
  <div class="pa-3">
    <h1 class="text-h5 font-weight-bold mb-3">DEGs Exploration</h1>
    <p class="text-body-2 mb-4"><strong>Note:</strong> DEGs stands for differentially expressed genes. Explore tissue-specific SLCs (TS SLCs) and cell type-specific SLCs (CTS SLCs) across species using the analyses below.</p>
    <v-tabs v-model="tab" color="primary" class="mb-3"><v-tab value="exploration">Gene Exploration</v-tab><v-tab value="specific">Specific Gene Query</v-tab></v-tabs>
    <GeneExploration v-if="tab === 'exploration'" />
    <SpecificGeneQuery v-else />
  </div>
</template>
