import { parseCsvRecords } from './csv'

export function readTimingCsv(text: string) {
  const [header, ...records] = parseCsvRecords(text)
  if (!header || header.cells.join(',').toLowerCase() !== 'entry_id,time_ms') {
    throw new Error('Use the timing template with entry_id and time_ms columns.')
  }
  if (!records.length || records.length > 500) throw new Error('Provide 1 to 500 timing rows.')
  const seen = new Set<string>()
  return records.map(({ cells, line }) => {
    const entry_id = cells[0]?.toLowerCase() ?? ''
    const time_ms = Number(cells[1])
    if (cells.length !== 2 || !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(entry_id) ||
      !/^\d+$/.test(cells[1] ?? '') || !Number.isSafeInteger(time_ms) || time_ms < 1 || time_ms > 86400000) {
      throw new Error('Line ' + line + ': enter a valid entry ID and time in whole milliseconds.')
    }
    if (seen.has(entry_id)) throw new Error('Line ' + line + ': duplicate entry ID.')
    seen.add(entry_id)
    return { entry_id, time_ms }
  })
}

export function exportMeetCsv(name: string, rows: (string | number | null)[][]) {
  const csv = rows.map(row => row.map(cell => {
    let value = String(cell ?? '')
    if (typeof cell === 'string' && /^[\t\r\n ]*[=+\-@]/.test(value)) value = "'" + value
    return '"' + value.replaceAll('"', '""') + '"'
  }).join(',')).join('\r\n')
  const resource = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }))
  const download = Object.assign(document.createElement('a'), { href: resource, download: name })
  download.click()
  setTimeout(() => URL.revokeObjectURL(resource), 5000)
}

export function highJumpCountback(text: string) {
  const records = parseCsvRecords(text)
  if (!records.length || records.length > 20) throw new Error('Enter one to 20 bar heights.')
  let best = 0
  let missesAtBest = 0
  let misses = 0
  let missesThroughBest = 0
  let previous = 0
  let consecutive = 0
  for (const { cells: [height, attempts], line } of records) {
    const mark = Number(height)
    const sequence = attempts?.toUpperCase() ?? ''
    if (!Number.isFinite(mark) || mark <= previous || mark > 5 || !/^(?:X{0,2}O|X{1,3}|X{0,2}-)$/.test(sequence)) {
      throw new Error('Line ' + line + ': enter increasing heights in metres and a valid attempt sequence.')
    }
    if (consecutive >= 3) throw new Error('Line ' + line + ': the attempt series continues after three consecutive failures.')
    const failures = [...sequence].filter(value => value === 'X').length
    consecutive += failures
    if (consecutive > 3 || (consecutive === 3 && sequence.endsWith('O'))) {
      throw new Error('Line ' + line + ': the attempt series exceeds three consecutive failures.')
    }
    misses += failures
    if (sequence.endsWith('O')) {
      best = mark
      missesAtBest = failures
      missesThroughBest = misses
      consecutive = 0
    }
    previous = mark
  }
  return { best, missesAtBest, missesThroughBest }
}

export function crossCountryTeams(rows: { team: string; place: number }[], scoringRunners: number) {
  const teams = new Map<string, number[]>()
  for (const row of rows) teams.set(row.team, [...(teams.get(row.team) ?? []), row.place])
  return [...teams].map(([name, places]) => {
    places.sort((a,b)=>a-b)
    return { name, places: places.slice(0, scoringRunners), total: places.length < scoringRunners ? null : places.slice(0,scoringRunners).reduce((a,b)=>a+b,0) }
  }).sort((a,b)=>(a.total ?? Infinity)-(b.total ?? Infinity) || a.name.localeCompare(b.name))
}
