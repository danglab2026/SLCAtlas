import type { LocationQuery } from 'vue-router'
import type { SinglecellDataset } from './singlecell'

export interface OverviewRow {
  tissue_id: string; tissue: string; cell_type?: string; expression_rank?: number | null
  n_cells: number; n_expressing: number; avg_expression: number; pct_expressed: number
  avg_log2FC: number | null; pct_1: number | null; pct_2: number | null; p_val_adj: number | null
  evidence_status: string; passes_rule: boolean | null
  dotplot_dataset_id: string; featureplot_dataset_id: string; featureplot_available: boolean
}
export interface ExpressionOverviewData {
  schema_version: number; gene: string; generated_at: string
  counts: { tissues: number; expressed_tissues: number; ts_matches: number; celltype_groups: number; cts_matches: number }
  tissues: OverviewRow[]; cell_types: OverviewRow[]
}
export function expressionLocation(gene: string, dataset: string, view: 'dotplot' | 'featureplot') {
  return {
    path: `/slcatlas/single-cell/${view === 'dotplot' ? 'diy-gene-expression' : 'query-gene-expression'}`,
    query: { species: 'human', dataset, gene, auto: '1', focus: view },
  }
}
export function resolveExpressionLink(query: LocationQuery, rows: SinglecellDataset[]) {
  if (query.dataset === undefined && query.gene === undefined) return null
  if (typeof query.dataset !== 'string' || typeof query.gene !== 'string' ||
      (query.species !== undefined && query.species !== 'human')) throw new Error('Invalid Human expression link.')
  const row = rows.find(row => row.id === query.dataset && row.species === 'human')
  const gene = query.gene.trim()
  if (!row || !/^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/.test(gene)) throw new Error('The linked dataset or gene is invalid.')
  return { species: row.species, method: row.method || 'facs', dataset: row.id, gene,
    auto: query.auto === '1', focus: query.focus === 'featureplot' ? 'featureplot' : 'dotplot' }
}
export function formatOverviewNumber(value: number | null | undefined, decimals = 2) {
  if (value == null || !Number.isFinite(value)) return '—'
  if (value !== 0 && Math.abs(value) < 10 ** -decimals) return value.toExponential(1)
  return value.toLocaleString('en-US', { maximumFractionDigits: decimals })
}
export function formatOverviewP(value: number | null) {
  if (value == null || !Number.isFinite(value)) return '—'
  return value === 0 ? '0' : value.toExponential(2)
}
