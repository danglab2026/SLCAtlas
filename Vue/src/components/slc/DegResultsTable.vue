<script setup lang="ts">
import { computed } from 'vue'
const props = defineProps<{ rows: Record<string, any>[]; warning?: string; specific?: boolean }>()
const headers = computed(() => [
  { title: 'Tissue / Cell type', key: 'cluster' },
  ...(!props.specific ? [{ title: 'Rank', key: 'rank' }] : []),
  { title: 'Gene', key: 'gene' }, { title: 'Log2FC', key: 'avg_log2FC' },
  { title: 'Percent expressed (%)', key: 'marker_percent' },
  { title: 'Reference expressed (%)', key: 'reference_percent' },
  { title: 'Adjusted P value', key: 'p_val_adj' },
  { title: 'Average expression', key: 'avg_expression' },
  { title: 'Log10(mean + 1)', key: 'color_value' },
  { title: 'Scaled expression (Z-score)', key: 'scaled_value' },
])
const fixed = (v: unknown, digits = 1) => v == null ? 'Not reported' : Number(v).toFixed(digits)
</script>
<template>
  <v-card v-if="rows.length" class="pa-4 mt-4" elevation="2">
    <div class="text-subtitle-1 font-weight-bold mb-2">{{ specific ? 'Gene expression and DEG statistics' : 'Selected DEGs' }}</div>
    <div class="text-caption mb-3">
      <p>{{ specific ? 'The table shows the queried genes across all groups, without additional DEG cutoffs.' : 'The table lists the Top N genes per group after filtering; the plot shows the selected genes across all groups.' }}</p>
      <p>Log2FC: source-reported log2 fold change between the target group and its reference (other tissues for All tissues, or other cell types within a tissue). Positive values indicate higher expression in the target group; a value of 1 corresponds to a twofold change on the source calculation scale.</p>
      <p>Percent expressed and Reference expressed: percentages of cells with expression in the target and reference groups, respectively, from DEG pct.1 and pct.2. Adjusted P value: source-reported P value corrected for multiple testing. Zero values are retained as reported; missing DEG statistics are shown as Not reported, not as zero or absence of expression.</p>
      <p>Average expression: mean normalized expression across all cells in the group, including zeros. Standard color: log10(mean + 1). Scaled color: the per-gene Z-score of this value across all groups, clipped to −2.5 to 2.5; negative values mean below that gene's cross-group average, not negative expression. Dot size and hover percentages use the expression table and may differ from rounded DEG percentages.</p>
    </div>
    <v-alert v-if="warning" type="warning" variant="tonal" class="mb-3">{{ warning }}</v-alert>
    <v-data-table :headers="headers" :items="rows" :items-per-page="10" density="compact">
      <template #item.avg_log2FC="{ item }">{{ fixed(item.avg_log2FC, 2) }}</template>
      <template #item.marker_percent="{ item }">{{ fixed(item.marker_percent) }}</template>
      <template #item.reference_percent="{ item }">{{ fixed(item.reference_percent) }}</template>
      <template #item.p_val_adj="{ item }">{{ item.p_val_adj == null ? 'Not reported' : Number(item.p_val_adj).toExponential(3) }}</template>
      <template #item.avg_expression="{ item }">{{ fixed(item.avg_expression) }}</template>
      <template #item.color_value="{ item }">{{ fixed(item.color_value) }}</template>
      <template #item.scaled_value="{ item }">{{ fixed(item.scaled_value) }}</template>
    </v-data-table>
  </v-card>
</template>
