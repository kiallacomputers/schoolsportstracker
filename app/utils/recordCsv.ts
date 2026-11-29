import { parseCsvRecords } from './csv'

export const recordCsvHeaders = ['record_type', 'event', 'age_group', 'division', 'performance', 'holder_name', 'achieved_on', 'notes']

type RecordEvent = {
  event_definition_id: string
  age_group: string
  division: string
  name: string
  measurement: string
}

export function parseRecordTime(raw: string) {
  const match = /^(\d+):([0-5]\d):([0-9]{2})$/.exec(raw.trim())
  if (!match) return null
  const ms = (Number(match[1]) * 60 + Number(match[2])) * 1000 + Number(match[3]) * 10
  return Number.isSafeInteger(ms) && ms > 0 ? ms : null
}

export function parseRecordCsv(source: string, events: RecordEvent[]) {
  const records = parseCsvRecords(source)
  const header = records.shift()?.cells.map(value => value.toLowerCase()) ?? []
  for (const required of recordCsvHeaders.slice(0, 6)) {
    if (!header.includes(required)) throw new Error(`Missing column ${required}`)
  }
  if (new Set(header).size !== header.length || header.some(key => !recordCsvHeaders.includes(key))) {
    throw new Error('Use the column names in the template, with each column listed once.')
  }
  if (!records.length || records.length > 2000) throw new Error('Choose a CSV containing 1 to 2,000 records.')

  const eventKey = (...parts: string[]) => JSON.stringify(parts.map(value => value.toLowerCase()))
  const configurations = new Map<string, Map<string, RecordEvent>>()
  for (const event of events) {
    const key = eventKey(event.name, event.age_group, event.division)
    const matches = configurations.get(key) ?? new Map<string, RecordEvent>()
    matches.set(event.event_definition_id, event)
    configurations.set(key, matches)
  }

  const seen = new Set<string>()
  return records.map(({ cells, line }) => {
    const fail = (message: string): never => { throw new Error(`Line ${line}: ${message}`) }
    if (cells.length !== header.length) fail('column count does not match the header')
    const read = (key: string) => cells[header.indexOf(key)] ?? ''
    const scope = read('record_type').toUpperCase()
    if (scope !== 'SR' && scope !== 'ISR') fail('record type must be SR or ISR')
    const age = read('age_group')
    const division = read('division')
    const matches = configurations.get(eventKey(read('event'), age, division))
    if (!age || !division || matches?.size !== 1) fail('enter an event, age group and division that match a single configured school event')
    const event = matches!.values().next().value!
    const holder = read('holder_name')
    if (!holder) fail('record holder is required')
    const raw = read('performance')
    const timed = event.measurement.startsWith('time')
    const performance = timed ? parseRecordTime(raw) : /^\d+$/.test(raw) ? Number(raw) : null
    if (performance === null || !Number.isSafeInteger(performance) || performance <= 0) {
      fail(timed ? 'enter a positive time in M:SS:HH format' : 'enter a positive whole-number performance')
    }
    const achieved = read('achieved_on')
    if (achieved) {
      const date = new Date(achieved + 'T00:00:00Z')
      if (!/^\d{4}-\d{2}-\d{2}$/.test(achieved) || !Number.isFinite(date.getTime()) || date.toISOString().slice(0, 10) !== achieved || achieved.startsWith('0000')) {
        fail('achievement date must be a valid YYYY-MM-DD date')
      }
    }
    const key = eventKey(event.event_definition_id, event.age_group, event.division, scope)
    if (seen.has(key)) fail('duplicate record for this event, age group, division and type')
    seen.add(key)
    return {
      event_definition_id: event.event_definition_id,
      age_group: event.age_group,
      division: event.division,
      record_scope: scope,
      holder_name: holder,
      performance_value: performance!,
      achieved_on: achieved || null,
      ...(header.includes('notes') ? { notes: read('notes') } : {})
    }
  })
}
