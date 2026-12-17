<script setup lang="ts">
import axios from 'axios'
import { computed, onMounted, ref, watch } from 'vue'
import { onClickOutside } from '@vueuse/core'
import {
  buildGeneSearchItems,
  type GeneOptionRecord,
  type GeneSearchItem,
} from '@/utils/geneCatalogue'

const props = withDefaults(
  defineProps<{
    initialGene?: string
    compact?: boolean
  }>(),
  {
    initialGene: '',
    compact: false,
  },
)

const emit = defineEmits<{
  explore: [gene: string]
}>()

import { API_BASE } from '@/utils/apiBase'
const R_SERVER_URL = API_BASE
const records = ref<GeneOptionRecord[]>([])
const selectedGene = ref<string | null>(props.initialGene || null)
const query = ref(props.initialGene)
const menuOpen = ref(false)
const searchContainer = ref<HTMLElement | null>(null)
const loading = ref(false)
const errorMessage = ref('')

const items = computed(() => buildGeneSearchItems(records.value, query.value))
const canonicalGenes = computed(() => new Set(records.value.map(record => record.gene)))
const canExplore = computed(
  () => selectedGene.value !== null && canonicalGenes.value.has(selectedGene.value),
)

watch(
  () => props.initialGene,
  gene => {
    const normalized = gene.trim()
    selectedGene.value = normalized || null
    query.value = normalized
  },
)

async function loadOptions() {
  loading.value = true
  errorMessage.value = ''
  try {
    const response = await axios.get<GeneOptionRecord[]>(
      `${R_SERVER_URL}/meta/gene-options`,
    )
    records.value = response.data
    const initialGene = props.initialGene.trim()
    if (initialGene && canonicalGenes.value.has(initialGene)) {
      selectedGene.value = initialGene
    } else if (initialGene) {
      selectedGene.value = null
    }
  } catch (error) {
    console.error('Unable to load the SLC gene catalogue', error)
    errorMessage.value = 'Unable to load the SLC gene catalogue. Please ensure the R backend is running.'
  } finally {
    loading.value = false
  }
}

function handleInput(value: string | null) {
  query.value = value ?? ''
  selectedGene.value = null
  menuOpen.value = true
}

function selectGene(item: GeneSearchItem) {
  selectedGene.value = item.value
  query.value = item.title
  menuOpen.value = false
}

function clearSearch() {
  query.value = ''
  selectedGene.value = null
  menuOpen.value = false
}

onClickOutside(searchContainer, () => {
  menuOpen.value = false
})

function explore() {
  if (canExplore.value && selectedGene.value) emit('explore', selectedGene.value)
}

onMounted(loadOptions)
</script>

<template>
  <div class="gene-search">
    <div class="gene-search__row" :class="{ 'gene-search__row--compact': compact }">
      <div ref="searchContainer" class="gene-search__field">
        <v-text-field
          :model-value="query"
          :loading="loading"
          label="Search SLC gene or alias"
          placeholder="For example: SLC10A1 or NTCP"
          variant="outlined"
          density="comfortable"
          clearable
          hide-details="auto"
          autocomplete="off"
          @update:model-value="handleInput"
          @click:clear="clearSearch"
          @focus="menuOpen = true"
          @keydown.esc="menuOpen = false"
          @keydown.enter.prevent="explore"
        />

        <v-card
          v-if="menuOpen"
          class="gene-search__results"
          elevation="6"
        >
          <button
            v-for="item in items"
            :key="`${item.title}:${item.value}`"
            type="button"
            class="gene-search__option"
            @click.stop="selectGene(item)"
          >
            {{ item.title }}
          </button>
          <div v-if="!loading && items.length === 0" class="gene-search__empty">
            No matching SLC gene or alias
          </div>
        </v-card>
      </div>
      <v-btn
        color="primary"
        size="large"
        :disabled="!canExplore"
        :loading="loading"
        prepend-icon="mdi-magnify"
        @click="explore"
      >
        Explore
      </v-btn>
    </div>

    <v-alert
      v-if="errorMessage"
      type="error"
      variant="tonal"
      density="compact"
      class="mt-3"
    >
      {{ errorMessage }}
    </v-alert>
  </div>
</template>

<style scoped>
.gene-search__row {
  display: grid;
  grid-template-columns: minmax(0, 1fr) auto;
  gap: 14px;
  align-items: start;
}

.gene-search__row--compact {
  gap: 10px;
}

.gene-search__field {
  position: relative;
  min-width: 0;
}

.gene-search__results {
  position: absolute;
  z-index: 20;
  top: calc(100% + 4px);
  right: 0;
  left: 0;
  max-height: 360px;
  overflow-y: auto;
}

.gene-search__option {
  display: block;
  width: 100%;
  min-height: 40px;
  padding: 8px 16px;
  border: 0;
  background: transparent;
  color: inherit;
  font: inherit;
  text-align: left;
  cursor: pointer;
}

.gene-search__option:hover,
.gene-search__option:focus-visible {
  background: rgba(var(--v-theme-primary), 0.08);
  outline: none;
}

.gene-search__empty {
  padding: 12px 16px;
  color: rgba(var(--v-theme-on-surface), 0.6);
}

@media (max-width: 600px) {
  .gene-search__row {
    grid-template-columns: 1fr;
  }
}
</style>
