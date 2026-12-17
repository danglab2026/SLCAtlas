<script setup lang="ts">
import { computed } from 'vue'
import { buildGeneLookupLinks, type GeneInfo } from '@/utils/geneCatalogue'
const props = defineProps<{ info: GeneInfo }>()
const links = computed(() => buildGeneLookupLinks(props.info))
const fields = computed(() => [
  ['Name', props.info.name], ['Ensembl ID', props.info.ensembl_id], ['HGNC ID', props.info.hgnc_id],
  ['Alias', props.info.alias], ['Summary', props.info.summary],
])
</script>
<template>
  <v-card class="pa-5 mb-5" variant="flat" border>
    <v-row>
      <v-col cols="12" md="10">
        <h2 class="text-h5 font-weight-bold mb-4">{{ info.gene }}</h2>
        <dl><div v-for="[name, value] in fields" :key="name" class="mb-3"><dt>{{ name }}:</dt><dd>{{ value || '—' }}</dd></div></dl>
      </v-col>
      <v-col cols="12" md="2">
        <h3 class="text-subtitle-1 font-weight-bold mb-3">Lookup this gene in:</h3>
        <div class="lookup-links"><v-btn v-for="link in links" :key="link.label" :href="link.href" target="_blank" rel="noopener noreferrer" variant="tonal" color="primary" size="small">{{ link.label }}</v-btn></div>
      </v-col>
    </v-row>
  </v-card>
</template>
<style scoped>
dt { font-weight: 600; display: inline; margin-right: .5em; } dd { display: inline; line-height: 1.65; overflow-wrap: anywhere; }
.lookup-links { display: grid; grid-template-columns: repeat(2,minmax(0,1fr)); gap: 8px; }
</style>
