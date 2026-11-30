import { parseCsvRecords } from './csv'

const fields = [
  'competition_id', 'source_sheet', 'source_row', 'event_number', 'event_label',
  'event', 'age_group', 'division', 'place', 'name', 'team', 'result', 'points'
] as const

export type HistoricalResult = Record<typeof fields[number], string>

export function parseHistoricalResultsCsv(source: string) {
  const records = parseCsvRecords(source)
  const header = records.shift()?.cells ?? []
  const indexes = fields.map(field => header.indexOf(field))
  if (header.length !== fields.length || indexes.includes(-1)) {
    throw new Error('Choose the historical competition results CSV with the original column headers.')
  }
  if (!records.length || records.length > 20000) throw new Error('Choose a CSV with 1 to 20,000 results.')
  const groups = new Map<string, HistoricalResult[]>()
  const seen = new Set<string>()
  for (const { cells, line } of records) {
    if (cells.length !== fields.length) throw new Error(`Line ${line}: column count does not match the header.`)
    const row = Object.fromEntries(fields.map((field, i) => [field, cells[indexes[i]]!])) as HistoricalResult
    if (!/^\d{1,20}$/.test(row.competition_id) || !/^\d+$/.test(row.source_row) ||
        !/^\d+$/.test(row.event_number) || !row.source_sheet || !row.event || !row.event_label) {
      throw new Error(`Line ${line}: competition ID, source row and event details are required.`)
    }
    const key = JSON.stringify([row.competition_id, row.source_sheet, row.source_row])
    if (seen.has(key)) throw new Error(`Line ${line}: duplicate source worksheet row.`)
    seen.add(key)
    const group = groups.get(row.competition_id) ?? []
    group.push(row)
    groups.set(row.competition_id, group)
  }
  return [...groups].map(([source_competition_id, results]) => ({ source_competition_id, results }))
}
