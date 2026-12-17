/** Display only: keep dataset identifiers and request values unchanged. */
export const datasetLabel = (name: string): string =>
  /^all[\s_-]*tissues?$/i.test(name) ? 'All tissues' : name
