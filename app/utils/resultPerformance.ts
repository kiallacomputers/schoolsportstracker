export function formatRaceTime(value: number | string | null | undefined): string {
  if (value == null || value === '') return ''
  const ms = Number(value)
  if (!Number.isFinite(ms) || ms < 0) return ''
  const hundredths = Math.round(ms / 10)
  const minutes = Math.floor(hundredths / 6000)
  const seconds = Math.floor(hundredths % 6000 / 100)
  return [minutes, String(seconds).padStart(2, '0'), String(hundredths % 100).padStart(2, '0')].join(':')
}

export function formatPerformance(measurement: string | undefined, value: number | string | null | undefined): string {
  if (value == null || value === '' || !Number.isFinite(Number(value))) return '—'
  if (measurement === 'time_ms' || measurement === 'duration_ms') return formatRaceTime(value) || '—'
  if (measurement === 'distance_mm' || measurement === 'height_mm') return (Number(value) / 1000).toFixed(3) + ' m'
  return String(value)
}
