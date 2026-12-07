export type PlanningEvent = {
  id: string; name: string; group: string; division: string
  date: string; time: string; venue: string; duration: number; entries: number
  scorers: string[]; staff: string[]; students: string[]; rounds: number
}

function startTime(event: PlanningEvent) {
  return event.date && event.time ? Date.parse(event.date + 'T' + event.time + ':00Z') : NaN
}

export function delayVenue(events: PlanningEvent[], eventId: string, minutes: number) {
  const first = events.find(row => row.id === eventId)
  if (!first?.venue || !Number.isInteger(minutes) || minutes < 1 || minutes > 180) return events
  const venue = first.venue.trim().toLowerCase()
  return events.map(row => {
    if (row.date !== first.date || row.venue.trim().toLowerCase() !== venue || !(startTime(row) >= startTime(first))) return row
    const delayed = new Date(startTime(row) + minutes * 60_000).toISOString()
    return { ...row, date: delayed.slice(0,10), time: delayed.slice(11,16) }
  })
}

export function scheduleClashes(events: PlanningEvent[]) {
  const scheduled = events.map(event => ({event,start:startTime(event)}))
    .filter(row => Number.isFinite(row.start) && row.event.duration > 0)
    .sort((a,b) => a.start-b.start)
  const clashes: { first: PlanningEvent; second: PlanningEvent; reasons: string[] }[] = []
  for (const [i,first] of scheduled.entries()) {
    const left = first.event
    for (let j = i + 1; j < scheduled.length; j++) {
      const next = scheduled[j]!
      if (next.start >= first.start + left.duration * 60_000) break
      const right = next.event
      const reasons: string[] = []
      if (left.venue && left.venue.trim().toLowerCase() === right.venue.trim().toLowerCase()) reasons.push('same venue')
      if (left.students.some(id => right.students.includes(id))) reasons.push('shared student')
      if (left.staff.some(id => right.staff.includes(id))) reasons.push('shared official')
      if (reasons.length) clashes.push({ first:left,second:right,reasons })
    }
  }
  return clashes
}
