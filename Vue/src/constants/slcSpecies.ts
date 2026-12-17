export interface SlcSpeciesOption {
  title: string
  value: string
}

export const SLC_SPECIES_OPTIONS: SlcSpeciesOption[] = [
  { title: 'Human', value: 'Human' },
  { title: 'Mouse', value: 'Mouse' },
  { title: 'Crab-eating macaque', value: 'Macaca fascicularis' },
  { title: 'Zebrafish', value: 'Zebrafish' },
  { title: 'Microcebus', value: 'Microcebus' },
  ...['Deer', 'Dog', 'Duck', 'Goat', 'Hamster', 'Lizard', 'Pigeon', 'Rabbit'].map(value => ({ title: value, value })),
  { title: 'Cat', value: 'Cat' },
  { title: 'Pangolin', value: 'Pangolin' },
  { title: 'Tiger', value: 'Tiger' },
]
