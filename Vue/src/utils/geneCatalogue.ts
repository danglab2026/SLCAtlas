export interface GeneOptionRecord {
  gene: string
  aliases: string[]
}

export interface GeneSearchItem {
  title: string
  value: string
}

export interface GeneInfo {
  found: true
  gene: string
  name: string
  ensembl_id: string
  hgnc_id: string
  alias: string
  summary: string
}

export interface GeneNotFound {
  found: false
  message: string
}

export type GeneInfoResponse = GeneInfo | GeneNotFound

export interface GeneLookupLink {
  label: string
  href: string
}

export function geneInformationLocation(gene: string) {
  return {
    path: '/slcatlas/general-information',
    query: { gene: gene.trim() },
  }
}

export function normalizeRouteGene(value: unknown): string {
  const candidate = Array.isArray(value) ? value[0] : value
  return typeof candidate === 'string' ? candidate.trim() : ''
}

export function buildGeneSearchItems(
  records: GeneOptionRecord[],
  query: string,
): GeneSearchItem[] {
  const normalizedQuery = query.trim().toLocaleLowerCase()
  if (!normalizedQuery) {
    return records.map(record => ({ title: record.gene, value: record.gene }))
  }

  const items: GeneSearchItem[] = []
  for (const record of records) {
    if (record.gene.toLocaleLowerCase().includes(normalizedQuery)) {
      items.push({ title: record.gene, value: record.gene })
    }
    for (const alias of record.aliases ?? []) {
      const title = `${alias} (${record.gene})`
      if (
        alias.toLocaleLowerCase().includes(normalizedQuery) ||
        title.toLocaleLowerCase() === normalizedQuery
      ) {
        items.push({ title, value: record.gene })
      }
    }
  }
  return items
}

export function buildGeneLookupLinks(info: GeneInfo): GeneLookupLink[] {
  const gene = encodeURIComponent(info.gene)
  const ensemblId = encodeURIComponent(info.ensembl_id)

  return [
    { label: 'GeneCards', href: `https://www.genecards.org/card/${gene}` },
    {
      label: 'HGNC',
      href: `https://www.genenames.org/tools/search/#!/?query=${gene}`,
    },
    {
      label: 'NCBI',
      href: `https://www.ncbi.nlm.nih.gov/gene/?term=${ensemblId}`,
    },
    {
      label: 'Ensembl',
      href: 'https://www.ensembl.org/genome-browser/GCA_000001405.29',
    },
    {
      label: 'EBI',
      href: `https://www.ebi.ac.uk/gxa/genes/${encodeURIComponent(info.gene.toLocaleLowerCase())}?`,
    },
    {
      label: 'DrugBank',
      href: `https://go.drugbank.com/unearth/q?searcher=drugs&query=${gene}&button=`,
    },
    { label: 'PubMed', href: `https://pubmed.ncbi.nlm.nih.gov/?term=${gene}` },
    { label: 'HPA', href: `https://www.proteinatlas.org/search/${gene}` },
  ]
}
