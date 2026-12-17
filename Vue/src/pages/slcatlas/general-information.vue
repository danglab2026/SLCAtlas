<script setup lang="ts">
import axios from 'axios'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import ExpressionOverview from '@/components/slc/ExpressionOverview.vue'
import { useRoute, useRouter } from 'vue-router'
import {
  buildGeneLookupLinks,
  geneInformationLocation,
  normalizeRouteGene,
  type GeneInfo,
  type GeneInfoResponse,
} from '@/utils/geneCatalogue'

definePage({
  meta: {
    icon: 'mdi-card-account-details-outline',
    title: 'General Information',
    drawerIndex: 1,
  },
})

import { API_BASE } from '@/utils/apiBase'
const R_SERVER_URL = API_BASE
const route = useRoute()
const router = useRouter()
const geneInfo = ref<GeneInfo | null>(null)
const loading = ref(false)
let request: AbortController | null = null
let requestSequence = 0
const errorMessage = ref('')
const activeGene = computed(() => normalizeRouteGene(route.query.gene))
const lookupLinks = computed(() =>
  geneInfo.value ? buildGeneLookupLinks(geneInfo.value) : [],
)
const buttonColors = [
  'indigo',
  'deep-purple',
  'blue',
  'cyan-darken-1',
  'teal',
  'green-darken-1',
  'orange-darken-1',
  'blue-grey',
]

async function loadGene(gene: string) {
  const sequence = ++requestSequence
  request?.abort()
  request = new AbortController()
  geneInfo.value = null
  errorMessage.value = ''
  if (!gene) { loading.value = false; return }

  loading.value = true
  try {
    const response = await axios.get<GeneInfoResponse>(
      `${R_SERVER_URL}/meta/gene-info`,
      { params: { gene }, signal: request.signal },
    )
    if (sequence !== requestSequence) return
    if (!response.data.found) {
      errorMessage.value = response.data.message || 'SLC gene or alias not found.'
      return
    }
    geneInfo.value = response.data
  } catch (error) {
    if (sequence !== requestSequence) return
    console.error('Unable to load SLC gene information', error)
    errorMessage.value = 'Unable to load gene information. Please ensure the R backend is running.'
  } finally {
    if (sequence === requestSequence) loading.value = false
  }
}

function exploreGene(gene: string) {
  router.push(geneInformationLocation(gene))
}

watch(activeGene, loadGene, { immediate: true })
onBeforeUnmount(() => { requestSequence++; request?.abort() })
</script>

<template>
  <v-container class="general-page py-8" fluid>
    <h1 class="text-h4 font-weight-bold mb-2">General Information</h1>
    <p class="text-body-1 text-medium-emphasis mb-6">
      Search the general information on SLC genes by gene symbol or alias.
    </p>

    <v-card class="gene-search-host-card pa-5 mb-6 rounded-lg" elevation="2">
      <GeneSearch :initial-gene="activeGene" @explore="exploreGene" />
    </v-card>

    <div v-if="loading" class="d-flex justify-center py-16">
      <v-progress-circular indeterminate color="primary" size="56" />
    </div>

    <v-alert v-else-if="errorMessage" type="warning" variant="tonal">
      {{ errorMessage }}
    </v-alert>

    <template v-else-if="geneInfo">
      <v-row align="stretch">
        <v-col cols="12" md="10">
          <v-card class="pa-6 h-100 rounded-lg" elevation="2">
            <h2 class="gene-title mb-6">{{ geneInfo.gene }}</h2>

            <dl class="gene-details">
              <div>
                <dt>Name:</dt>
                <dd>{{ geneInfo.name || '—' }}</dd>
              </div>
              <div>
                <dt>Ensembl ID:</dt>
                <dd>{{ geneInfo.ensembl_id || '—' }}</dd>
              </div>
              <div>
                <dt>HGNC ID:</dt>
                <dd>{{ geneInfo.hgnc_id || '—' }}</dd>
              </div>
              <div>
                <dt>Alias:</dt>
                <dd>{{ geneInfo.alias || '—' }}</dd>
              </div>
              <div class="summary-row">
                <dt>Summary:</dt>
                <dd>{{ geneInfo.summary || '—' }}</dd>
              </div>
            </dl>
          </v-card>
        </v-col>

        <v-col cols="12" md="2">
          <v-card class="pa-4 h-100 rounded-lg" elevation="2">
            <h3 class="text-subtitle-1 font-weight-bold mb-4">Lookup this gene in:</h3>
            <v-row dense>
              <v-col
                v-for="(link, index) in lookupLinks"
                :key="link.label"
                cols="6"
              >
                <v-btn
                  :href="link.href"
                  :color="buttonColors[index]"
                  target="_blank"
                  rel="noopener noreferrer"
                  variant="tonal"
                  block
                  class="lookup-button"
                >
                  {{ link.label }}
                </v-btn>
              </v-col>
            </v-row>
          </v-card>
        </v-col>
      </v-row>
      <ExpressionOverview :key="geneInfo.gene" :gene="geneInfo.gene" />
    </template>
  </v-container>
</template>

<style scoped>
.general-page {
  max-width: 1500px;
}

.gene-title {
  color: #264585;
  font-size: 2rem;
  font-weight: 700;
  line-height: 1.2;
}

.gene-details {
  display: grid;
  gap: 16px;
  margin: 0;
}

.gene-details > div {
  display: grid;
  grid-template-columns: 120px minmax(0, 1fr);
  gap: 12px;
}

.gene-details dt {
  font-weight: 700;
}

.gene-details dd {
  margin: 0;
  line-height: 1.7;
  overflow-wrap: anywhere;
}

.summary-row dd {
  text-align: justify;
}

.lookup-button {
  min-height: 46px;
  padding-inline: 4px;
  font-size: 0.72rem;
  text-transform: none;
}

@media (max-width: 600px) {
  .gene-details > div {
    grid-template-columns: 1fr;
    gap: 4px;
  }
}
</style>
