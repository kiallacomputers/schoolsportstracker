import { createError, getHeader, readBody, send, setResponseHeader } from 'h3'
import PDFDocument from 'pdfkit'

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i
const dateLabel = (date: string) => date
 ? new Intl.DateTimeFormat('en-AU', { dateStyle: 'full', timeZone: 'UTC' }).format(new Date(date + 'T00:00:00Z'))
 : 'Date to be set'

type RaceSlot = { competition_event_id: string; entry_id: string; lane_number: number; heat_number?: number }

export default defineEventHandler(async event => {
 const authorization = getHeader(event, 'authorization') || ''
 if (!/^Bearer\s+\S+$/i.test(authorization)) throw createError({ statusCode: 401, statusMessage: 'Sign in required' })
 const body = await readBody<{ competition?: string; kind?: 'results' }>(event)
 if (!uuid.test(body?.competition || '')) throw createError({ statusCode: 400, statusMessage: 'Select a competition' })
 const resultsPack = body.kind === 'results'
 const packName = resultsPack ? 'Results pack' : 'Event Day pack'
 const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/, '')
 const key = process.env.NUXT_PUBLIC_SUPABASE_KEY || process.env.SUPABASE_KEY
 if (!url || !key) throw createError({ statusCode: 503, statusMessage: 'Event Day pack service unavailable' })
 const headers = { apikey: key, Authorization: authorization, 'Content-Type': 'application/json' }

 async function request(path: string, options?: RequestInit) {
  const response = await fetch(url + '/rest/v1/' + path, { ...options, headers })
  if (!response.ok) {
   const statusCode = response.status === 401 ? 401 : response.status === 403 ? 403 : 502
   throw createError({ statusCode, statusMessage: statusCode === 403 ? 'School administrator access is required' : 'Could not load Event Day pack data' })
  }
  return response.json()
 }

 async function rows(table: string, select: string, filter: Record<string, string>, order = 'id') {
  const data: any[] = []
  for (let offset = 0;; offset += 500) {
   const query = new URLSearchParams({ select, ...filter, order, offset: String(offset), limit: '500' })
   const page = await request(table + '?' + query)
   data.push(...page)
   if (page.length < 500) return data
  }
 }

 async function byIds(table: string, select: string, column: string, ids: string[], order = 'id') {
  const data: any[] = []
  for (let offset = 0; offset < ids.length; offset += 80) {
   const batch = ids.slice(offset, offset + 80)
   data.push(...await rows(table, select, { [column]: 'in.(' + batch.join(',') + ')' }, order))
  }
  return data
 }

 const [meet] = await rows('competitions', 'id,name,status,scoring_format,organiser_school_id,schools!competitions_organiser_school_id_fkey(name)', { id: 'eq.' + body.competition })
 if (!meet?.organiser_school_id) throw createError({ statusCode: 404, statusMessage: 'Competition unavailable' })
 const events = await rows('competition_events',
  'id,age_group,division,scheduled_on,starts_at,venue,schedule_order,event_definitions(name,measurement)',
  { competition_id: 'eq.' + meet.id }, 'scheduled_on.asc.nullslast,starts_at.asc.nullslast,schedule_order.asc.nullslast,id')
 if (!events.length) throw createError({ statusCode: 409, statusMessage: 'Add events before downloading the pack' })

 async function rpcRows(name: string, args: Record<string, string>, order: string, select?: string) {
  const data: any[] = []
  for (let offset = 0;; offset += 500) {
   const query = new URLSearchParams({ order, offset: String(offset), limit: '500', ...(select ? { select } : {}) })
   const page = await request('rpc/' + name + '?' + query, { method: 'POST', body: JSON.stringify(args) })
   data.push(...page)
   if (page.length < 500) return data
  }
 }

 // The roster RPC enforces the existing school and platform administrator permissions.
 const rosters = new Map<string, any>()
 const rosterEvents=resultsPack ? events.slice(0,1) : events
 for (let offset = 0; offset < rosterEvents.length; offset += 8) {
  await Promise.all(rosterEvents.slice(offset, offset + 8).map(async item => {
   const roster = await request('rpc/scorer_roster', {
    method: 'POST', body: JSON.stringify({ p_school: meet.organiser_school_id, p_event: item.id }),
   })
   rosters.set(item.id, roster)
  }))
 }
 const ids = events.map(item => item.id)
 const [entries, heats, finals, rounds] = await Promise.all([
  byIds('event_entries', 'id,competition_event_id,team_name', 'competition_event_id', ids),
  byIds('race_heat_allocations', 'competition_event_id,entry_id,heat_number,lane_number', 'competition_event_id', ids, 'competition_event_id,heat_number,lane_number'),
  byIds('race_finalists', 'competition_event_id,entry_id,lane_number', 'competition_event_id', ids, 'competition_event_id,lane_number'),
  byIds('event_rounds', 'id,competition_event_id,name', 'competition_event_id', ids),
 ])
 const participants = await byIds('entry_participants', 'entry_id,student_id,leg_order', 'entry_id', entries.map(entry => entry.id), 'entry_id,leg_order,student_id')
 const students = await byIds('students', 'id,given_name,family_name', 'id', [...new Set<string>(participants.map(p => p.student_id))])
 const studentNames = new Map(students.map(student => [student.id, [student.given_name, student.family_name].filter(Boolean).join(' ')]))
 const entryNames = new Map(entries.map(entry => [entry.id, entry.team_name ||
  participants.filter(p => p.entry_id === entry.id).map(p => studentNames.get(p.student_id)).filter(Boolean).join(', ') || 'Name unavailable']))
 const eventName = (item: any) => [item.event_definitions?.name || 'Event', item.age_group, item.division].filter(Boolean).join(' · ')
 const when = (item: any) => [dateLabel(item.scheduled_on), item.starts_at?.slice(0, 5) || 'Time to be set'].join(' · ')

 const finalsByEvent = new Map(rounds.filter(round => /^final$/i.test(round.name.trim()))
  .map(round => [round.competition_event_id, round.id]))
 const finalResults = resultsPack ? await byIds('event_results',
  'id,round_id,entry_id,status,performance_value,placing_position,published_at', 'round_id', [...finalsByEvent.values()]) : []
 const unfinished: string[][] = []
 const placings: string[][] = []
 const performance = (value: number | null, measurement: string) => {
  if (value == null) return ''
  if (measurement === 'distance_mm') return (value / 1000).toFixed(3) + ' m'
  if (['time_ms', 'duration_ms'].includes(measurement)) {
   const hundredths = Math.round(value / 10)
   return Math.floor(hundredths / 6000) + ':' + String(Math.floor(hundredths / 100) % 60).padStart(2, '0')
    + '.' + String(hundredths % 100).padStart(2, '0')
  }
  return String(value)
 }
 if (resultsPack) for (const item of events) {
  const entered = entries.filter(entry => entry.competition_event_id === item.id)
  if (!entered.length) continue
  const expectedFinalists = finals.filter(slot => slot.competition_event_id === item.id)
  const finalRound = finalsByEvent.get(item.id)
  const published = finalResults.filter(result => result.round_id === finalRound && result.published_at &&
   result.status && (result.status !== 'valid' || result.performance_value != null))
  const expectsQualifiers = heats.some(slot => slot.competition_event_id === item.id) ||
   rounds.some(round => round.competition_event_id === item.id && /^heats?$/i.test(round.name.trim()))
  const expected = expectedFinalists.length ? expectedFinalists.map(slot => slot.entry_id) : entered.map(entry => entry.id)
  const missing = expected.filter(entry => !published.some(result => result.entry_id === entry)).length
  if (!finalRound) unfinished.push([eventName(item), 'Final round is missing'])
  else if (expectsQualifiers && !expectedFinalists.length && !published.length) unfinished.push([eventName(item), 'Final qualifiers are pending'])
  else if (missing) unfinished.push([eventName(item), missing + ' missing or unpublished'])
  published.sort((a, b) => (a.placing_position ?? Infinity) - (b.placing_position ?? Infinity) ||
   (entryNames.get(a.entry_id) || '').localeCompare(entryNames.get(b.entry_id) || ''))
  for (const result of published) placings.push([eventName(item), String(result.placing_position ?? ''),
   entryNames.get(result.entry_id) || 'Name unavailable', result.status === 'valid'
    ? performance(result.performance_value, item.event_definitions?.measurement) : String(result.status).toUpperCase()])
 }
 const provisional = resultsPack && (unfinished.length > 0 || !placings.length || !['active', 'completed'].includes(meet.status))
 const format = meet.scoring_format || 'house'
 const [houses, totals, champions, records] = resultsPack ? await Promise.all([
  format === 'individual' ? [] : rows('school_houses', 'id,name', { school_id: 'eq.' + meet.organiser_school_id }),
  format === 'individual' ? [] : rows('competition_house_totals', 'house_id,total_points',
   { competition_id: 'eq.' + meet.id, school_id: 'eq.' + meet.organiser_school_id }, 'house_id'),
  format === 'house' ? [] : rpcRows('competition_individual_standings',
   { p_competition_id: meet.id, p_school_id: meet.organiser_school_id }, 'age_group,division,rank,student_id'),
  rpcRows('competition_record_certificates', { p_competition: meet.id }, 'event_name,age_group,division,student_name,result_id,student_id,record_scope',
   'event_name,age_group,division,student_name,result_id,student_id,record_scope,performance_value,measurement,achieved_on'),
 ]) : [[], [], [], []]

 const pdf = new PDFDocument({ size: 'A4', layout: 'landscape', margin: 38, autoFirstPage: false, bufferPages: true,
  info: { Title: meet.name + ' - ' + packName } })
 const chunks: Buffer[] = []
 const completed = new Promise<Buffer>((resolve, reject) => {
  pdf.on('data', (chunk: Buffer) => chunks.push(chunk))
  pdf.on('error', reject)
  pdf.on('end', () => resolve(Buffer.concat(chunks)))
 })
 const navy = '#16324f'
 const text = '#202e3d'
 const muted = '#51667a'
 const left = 38
 let y = 0

 function page(title: string, subtitle: string) {
  pdf.addPage()
  const width = pdf.page.width - left * 2
  pdf.rect(0, 0, pdf.page.width, 7).fill(navy)
  pdf.font('Helvetica-Bold').fontSize(11).fillColor(navy).text('SPORTSTRACKER  /  ' + packName.toUpperCase() + (provisional ? '  /  PROVISIONAL' : ''), left, 29, { lineBreak: false })
  pdf.font('Helvetica-Bold').fontSize(22).text(title, left, 49, { width, height: 30, ellipsis: true })
  pdf.font('Helvetica').fontSize(10).fillColor(muted).text(subtitle, left, 82, { width, height: 29, ellipsis: true })
  pdf.moveTo(left, 112).lineTo(pdf.page.width-left, 112).lineWidth(1).strokeColor('#cad5df').stroke()
  y = 125
 }

 function table(title: string, subtitle: string, headings: string[], widths: number[], records: string[][], height = 25) {
  const rowWidth = widths.reduce((sum, width) => sum + width, 0)
  function row(cells: string[], header = false, index = 0) {
   pdf.rect(left, y, rowWidth, height).fill(header ? navy : index % 2 ? '#ffffff' : '#eef3f7')
   let x = left
   cells.forEach((cell, i) => {
    pdf.font(header ? 'Helvetica-Bold' : 'Helvetica').fontSize(10).fillColor(header ? '#ffffff' : text)
     .text(cell, x + 7, y + 7, { width: widths[i] - 14, height: height - 9, ellipsis: true })
    x += widths[i]
   })
   y += height
  }
  page(title, subtitle)
  row(headings, true)
  records.forEach((record, index) => {
   if (y + height > pdf.page.height - 58) {
    page(title + ' (continued)', subtitle)
    row(headings, true)
   }
   row(record, false, index)
  })
 }

 const identity = [meet.schools?.name, meet.name].filter(Boolean).join(' · ')
 if (resultsPack) {
  table('Published final placings', identity, ['Event', 'Place', 'Competitor / team', 'Result'], [290, 65, 290, 120],
   placings.length ? placings : [['No published finals', '', '', '']])
  if (unfinished.length) table('Outstanding finals', identity, ['Event', 'Status'], [410, 355], unfinished)
  if (format !== 'individual') {
   const scores = new Map(totals.map(row => [row.house_id, Number(row.total_points)]))
   const ranked = houses.map(house => ({ name: house.name, points: scores.get(house.id) ?? 0 }))
    .sort((a, b) => b.points - a.points || a.name.localeCompare(b.name))
   table('House standings', identity, ['Position', 'House', 'Points'], [110, 490, 165],
    ranked.length ? ranked.map(row => [String(ranked.findIndex(other => other.points === row.points) + 1), row.name, String(row.points)])
     : [['', 'No houses configured', '']])
  }
  if (format !== 'house') {
   const podium = champions.filter(row => Number(row.rank) <= 3).map(row => [
    [row.age_group, row.division].filter(Boolean).join(' · '), String(row.rank), row.student_name, String(row.total_points),
   ])
   table('Individual championship standings', identity, ['Group', 'Position', 'Student', 'Points'], [225, 90, 310, 140],
    podium.length ? podium : [['No published standings', '', '', '']])
  }
  const recordRows = records.map(row => [[row.event_name, row.age_group, row.division].filter(Boolean).join(' · '),
   row.student_name, row.record_scope, performance(row.performance_value, row.measurement), row.achieved_on ? dateLabel(row.achieved_on) : ''])
  table('New records', identity, ['Event', 'Record holder', 'Type', 'Result', 'Date'], [242, 205, 55, 94, 169],
   recordRows.length ? recordRows : [['No new records', '', '', '', '']])
 } else {
 table('Running order', identity, ['Date', 'Start', 'Event', 'Venue'], [190, 100, 320, 155],
  events.map(item => [dateLabel(item.scheduled_on), item.starts_at?.slice(0, 5) || 'TBC', eventName(item), item.venue || 'Venue to be set']))
 const assignments = events.flatMap(item => {
  const roster = rosters.get(item.id)
  const slots = roster.assignments.slice().sort((a: any, b: any) => a.round.localeCompare(b.round, 'en-AU', { numeric: true }) || a.lane - b.lane)
  return slots.length ? slots.map((slot: any) => [
   eventName(item), item.venue || 'Venue to be set', slot.round || (slot.lane ? 'Default' : 'All attempts'),
   slot.lane ? String(slot.lane) : 'Field', roster.staff.find((person: any) => person.id === slot.user)?.name || 'Staff member no longer eligible',
  ]) : [[eventName(item), item.venue || 'Venue to be set', '', '', 'Unassigned']]
 })
 table('Scorer assignments', identity, ['Event', 'Venue', 'Heat / round', 'Lane', 'Scorer'], [255, 135, 100, 60, 215], assignments)

 const byVenue = new Map<string, typeof events>()
 for (const item of events) {
  const venue = item.venue || 'Venue to be set'
  const group = byVenue.get(venue) || []
  group.push(item)
  byVenue.set(venue, group)
 }
 for (const [venue, group] of byVenue) {
  for (const item of group) {
   const roster = rosters.get(item.id)
   const subtitle = [venue, when(item), identity].join(' · ')
   const entryRows = entries.filter(entry => entry.competition_event_id === item.id)
    .sort((a, b) => (entryNames.get(a.id) || '').localeCompare(entryNames.get(b.id) || '', 'en-AU'))
   const eventHeats: RaceSlot[] = heats.filter(slot => slot.competition_event_id === item.id)
   const eventFinals: RaceSlot[] = finals.filter(slot => slot.competition_event_id === item.id)
   if (roster.lanes) {
    function laneSheet(round: string, slots: RaceSlot[], names: string[] = []) {
     const records = Array.from({ length: roster.lanes }, (_, index) => {
      const slot = slots.find(value => value.lane_number === index + 1)
      if (slot) return [String(index + 1), entryNames.get(slot.entry_id) || 'Name unavailable', '', '', '']
      return [slots.length ? String(index + 1) : '', '', '', '', '']
     })
     if (names.length) {
      // Registered competitors are listed separately until lanes are confirmed.
      records.splice(0, records.length, ...names.map(name => ['', name, '', '', '']))
     }
     table(eventName(item) + ' · ' + round, subtitle, ['Lane', 'Competitor / team', 'Time', 'Place', 'Notes'], [65, 350, 125, 70, 155], records, 30)
    }
    for (const heat of [...new Set(eventHeats.map(slot => slot.heat_number))]) {
     laneSheet('Heat ' + heat, eventHeats.filter(slot => slot.heat_number === heat))
    }
    const expectsHeats = eventHeats.length > 0 || rounds.some(round=>round.competition_event_id===item.id && /^heats?$/i.test(round.name.trim()))
    if (expectsHeats && !eventHeats.length) laneSheet('Heat allocations pending', [], entryRows.map(entry => entryNames.get(entry.id) || ''))
    laneSheet(eventFinals.length || !expectsHeats ? 'Final' : 'Final qualifiers pending', eventFinals,
     expectsHeats || eventFinals.length ? [] : entryRows.map(entry => entryNames.get(entry.id) || ''))
   } else {
    const distance = item.event_definitions?.measurement === 'distance_mm'
    const headings = distance ? ['Competitor / team', 'Attempt 1', 'Attempt 2', 'Attempt 3', 'Best', 'Place'] :
     ['Competitor / team', 'Result', 'Place', 'Notes']
    const widths = distance ? [290, 105, 105, 105, 95, 65] : [350, 130, 75, 210]
    const records = Array.from({ length: Math.max(entryRows.length, 8) }, (_, index) => headings.map((_, column) =>
     column === 0 ? entryNames.get(entryRows[index]?.id) || '' : ''))
    table(eventName(item) + ' · Results sheet', subtitle, headings, widths, records, 30)
   }
  }
 }
 }
 const range = pdf.bufferedPageRange()
 for (let index = 0; index < range.count; index++) {
  pdf.switchToPage(index)
  pdf.font('Helvetica').fontSize(9).fillColor(muted).text(String(index + 1) + ' / ' + range.count,
   pdf.page.width - 100, pdf.page.height - 51, { width: 62, align: 'right', lineBreak: false })
 }
 pdf.end()
 const file = await completed
 const safeName = meet.name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 100)
 setResponseHeader(event, 'Cache-Control', 'private, no-store')
 setResponseHeader(event, 'Content-Disposition', 'attachment; filename="' + (safeName || 'competition') + (resultsPack ? '-results-pack.pdf"' : '-event-day-pack.pdf"'))
 return send(event, file, 'application/pdf')
})
