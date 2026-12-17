export interface SinglecellDataset {
  id: string; species: string; species_label: string; method: string
  label: string; group_by: string; group_label: string
}
export const DEFAULT_MULTI_GENES = 'SLC25A39,SLC12A6,SLC2A1,SLC25A4,SLC25A11,SLC37A4'
export const selectionDefaults = () => ({ species: 'human', method: 'facs', dataset: 'human_atlas', gene: 'SLC2A1' })
export const visibleDatasets = (rows: SinglecellDataset[], species: string, method: string) =>
  rows.filter(row => row.species === species && (species !== 'mouse' || row.method === method))
import { API_BASE } from './apiBase'
export const SINGLECELL_API = API_BASE

export async function downloadPdf(url: string, filename: string) {
  const response = await fetch(url)
  if (!response.ok) throw new Error('PDF download failed. Please try the individual download links.')
  const objectUrl = URL.createObjectURL(await response.blob())
  const link = document.createElement('a')
  link.href = objectUrl; link.download = filename
  document.body.appendChild(link); link.click(); link.remove()
  window.setTimeout(() => URL.revokeObjectURL(objectUrl), 60000)
}
