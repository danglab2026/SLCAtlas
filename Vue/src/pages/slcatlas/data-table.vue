<script setup lang="ts">
import catalogue from '@/data/resourceCatalogue.json'
import '@/styles/resources.css'
definePage({ meta: { icon: 'mdi-table', title: 'Data Table', drawerIndex: 6 } })
const species = [...new Map(catalogue.datasets.map(r => [r.species, r.species_label])).entries()]
const groups = species.map(([id, label]) => {
  const all = catalogue.datasets.filter(r => r.species === id)
  return { id, label, rows: all, total: all.length, cells: all.reduce((n,r) => n+r.cells,0), tissues: new Set(all.map(r => r.tissue)).size }
})
const number = (n: number) => n.toLocaleString('en-US')
</script>
<template>
  <article class="resource-page">
    <h1>Data Table</h1>
    <p class="muted">Explore the tissue datasets behind SLC Atlas and access the original single-cell resources.</p>
    <section class="resource-card">
      <h2>Single-cell data resources</h2>
      <p>{{ species.length }} species · {{ catalogue.datasets.length }} tissue / method datasets. Expand a species to view its tissue datasets.</p>
      <details v-for="g in groups" :key="g.id" class="species-group">
        <summary><strong>{{ g.label }}</strong><span>{{ g.tissues }} {{ g.tissues === 1 ? 'tissue' : 'tissues' }} · {{ g.total }} {{ g.total === 1 ? 'dataset' : 'datasets' }} · {{ number(g.cells) }} cells</span></summary>
        <div class="table-scroll" tabindex="0" :aria-label="g.label + ' tissue datasets'">
          <table>
            <thead><tr><th>Dataset / Tissue</th><th>Method</th><th>Platform / library preparation</th><th class="number">Cells in SLC Atlas</th><th class="number">Cell-type labels</th><th>Data source</th><th>Original data</th></tr></thead>
            <tbody><tr v-for="r in g.rows" :key="r.id" :data-dataset="r.id">
              <td>{{ r.tissue }}</td><td>{{ r.assay }}</td><td><span>{{ r.platform }}</span><details class="method-note"><summary>Details</summary>{{ r.protocol_note }}</details></td>
              <td class="number">{{ number(r.cells) }}</td><td class="number">{{ r.cell_types }}</td>
              <td><a :href="r.source_url" target="_blank" rel="noopener noreferrer">{{ r.source }}</a></td>
              <td><a :href="r.download_url" target="_blank" rel="noopener noreferrer">{{ r.download_label }} ↗</a></td>
            </tr></tbody>
          </table>
        </div>
      </details>
      <p class="muted small bottom-note">Downloads are hosted by the original providers and are subject to their availability, release versions and terms of use. Original files may contain the full transcriptome and differ from the SLC-filtered, processed data used here. Platform details describe the technologies reported by each source atlas; see Details for tissue and protocol notes.</p>
    </section>
    <section class="resource-card">
      <h2>TCGA data sources</h2>
      <p>The TCGA data used in SLC Atlas were accessed through the <a data-tcga-source href="https://xenabrowser.net/datapages/?hub=https://gdc.xenahubs.net:443" target="_blank" rel="noopener noreferrer">GDC Xena Hub</a>.</p>
    </section>
  </article>
</template>
<style scoped>
th { white-space: normal; }
th, td { padding: 12px 10px; }
td:nth-child(2) { min-width: 100px; }
th:nth-child(3) { min-width: 160px; }
.species-group { border-top: 1px solid rgba(var(--v-theme-on-surface),.12); }
.species-group > summary { cursor: pointer; padding: 15px 8px; }
.species-group > summary span { margin-left: 24px; opacity: .75; font-size: .9rem; }
.method-note { font-size: .8rem; max-width: 270px; margin-top: 4px; }
.method-note summary { cursor: pointer; color: rgb(var(--v-theme-primary)); }
.small { font-size: .88rem; }.bottom-note { margin-top: 18px; }
@media(max-width:700px) { .species-group > summary span { display: block; margin-left: 20px; } }
</style>
