<script setup lang="ts">
type Row = {
  id: string; name: string; group: string; division: string; date: string; time: string
  venue: string; entries: number; scorers: string[]; results: string; duration: number
  unpublished: number; finalPublished: boolean; assignedCoverage: boolean; staffClash: boolean
}
const props = defineProps<{ rows: Row[]; competition: string; school: string; stage: string; coverageChecked: boolean }>()
const filter = ref('all')
const now = ref(new Date())
const clock = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Australia/Melbourne', year: 'numeric', month: '2-digit', day: '2-digit',
  hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
})
const deskClock = computed(() => {
  const date = Object.fromEntries(clock.formatToParts(now.value).map(part => [part.type, part.value]))
  return Date.parse(date.year + '-' + date.month + '-' + date.day + 'T' + date.hour + ':' + date.minute + ':00Z')
})
let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => { timer = setInterval(() => { now.value = new Date() }, 30000) })
onBeforeUnmount(() => clearInterval(timer))
watch(() => props.competition, () => { filter.value = 'all' })

const rows = computed(() => props.rows.map(row => {
  const start = row.date && row.time ? Date.parse(row.date + 'T' + row.time + ':00Z') : NaN
  const pastEnd = props.stage === 'active' && row.entries > 0 && !row.finalPublished &&
    Number.isFinite(start) && row.duration > 0 && start + row.duration * 60000 < deskClock.value
  const staffing = props.coverageChecked && row.entries > 0 && (row.scorers.length > 0 || row.staffClash) && !row.finalPublished
  const ready = props.stage === 'active' && row.entries > 0 && !row.finalPublished &&
    Boolean(row.date && row.time && row.venue) && row.assignedCoverage && !staffing && !pastEnd &&
    row.unpublished === 0 && !row.results.startsWith('Final round is missing')
  return { ...row, pastEnd, staffing, ready }
}))
const filters = computed(() => [
  { id: 'all', title: 'Running order', count: rows.value.length },
  { id: 'pastEnd', title: 'Past scheduled end', count: rows.value.filter(row => row.pastEnd).length },
  { id: 'staffing', title: 'Check scorer coverage', count: rows.value.filter(row => row.staffing).length },
  { id: 'unpublished', title: 'Results to publish', count: rows.value.filter(row => row.unpublished > 0).length },
  { id: 'ready', title: 'Ready to score', count: rows.value.filter(row => row.ready).length },
])
const visible = computed(() => rows.value.filter(row => {
  if (filter.value === 'all') return true
  if (filter.value === 'pastEnd') return row.pastEnd
  if (filter.value === 'staffing') return row.staffing
  if (filter.value === 'unpublished') return row.unpublished > 0
  return row.ready
}))
const query = computed(() => ({ competition: props.competition, school: props.school || undefined }))
</script>

<template>
  <section aria-labelledby="carnival-desk-title" class="space-y-4 rounded-xl border border-[var(--border)] p-4">
    <div class="flex flex-wrap items-center justify-between gap-3">
      <h3 id="carnival-desk-title" class="text-lg font-bold">Carnival Control Desk</h3>
      <div class="flex flex-wrap gap-3 text-sm font-semibold">
        <NuxtLink :to="{ path: '/school/carnival-day', query }" class="underline">Marshalling</NuxtLink>
        <NuxtLink v-if="stage === 'active'" :to="{ path: '/school/race-day', query }" class="underline">Score and publish</NuxtLink>
      </div>
    </div>
    <div class="grid grid-cols-2 gap-2 md:grid-cols-5">
      <button
        v-for="item in filters" :key="item.id" type="button"
        :aria-pressed="filter === item.id"
        :class="filter === item.id ? 'border-sky-500 bg-[var(--panel)]' : 'border-[var(--border)]'"
        class="min-h-16 rounded-lg border p-2 text-left text-sm hover:bg-[var(--panel)]"
        @click="filter = item.id"
      >
        <span class="block text-lg font-bold tabular-nums">{{ item.count }}</span>
        {{ item.title }}
      </button>
    </div>
    <p v-if="!coverageChecked && stage !== 'completed'" class="text-sm text-[var(--muted)]">Scorer coverage requires School Administrator access.</p>
    <p v-if="filter === 'pastEnd'" class="text-sm text-[var(--muted)]">Flags events with entries whose scheduled end has passed and final results are still incomplete.</p>
    <p v-if="!visible.length" class="py-2 text-sm text-[var(--muted)]">No events match this view.</p>
    <ul v-else class="max-h-96 divide-y divide-[var(--border)] overflow-y-auto">
      <li v-for="row in visible" :key="row.id" class="space-y-1 py-3 text-sm">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <strong>{{ [row.name, row.group, row.division].join(' · ') }}</strong>
          <span class="text-[var(--muted)]">{{ [row.date, row.time, row.venue].filter(Boolean).join(' · ') || 'Unscheduled' }}</span>
        </div>
        <p v-if="row.finalPublished" class="font-semibold">Final results published</p>
        <p v-else-if="row.pastEnd" class="font-semibold text-amber-700">Past scheduled end</p>
        <p v-else-if="row.ready" class="font-semibold">Scheduled and staffed</p>
        <p v-if="row.staffClash && !row.finalPublished">Overlapping scorer assignment</p>
        <p v-if="row.staffing && row.scorers.length">{{ row.scorers.join(' · ') }}</p>
        <p v-if="row.results" class="text-[var(--muted)]">{{ row.results }}</p>
        <p v-else-if="!row.entries" class="text-[var(--muted)]">No entries</p>
      </li>
    </ul>
  </section>
</template>
