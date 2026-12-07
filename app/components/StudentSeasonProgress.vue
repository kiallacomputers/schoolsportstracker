<script setup lang="ts">
import { formatPerformance } from '~/utils/resultPerformance'

type Mark = { id: string; name: string; discipline: string; competition: string; competition_id: string; season: number; date: string | null; measurement: string; value: number | null; place: number | null; round: string; entry: string; status: string; team: boolean }
const props = defineProps<{ records: Mark[] }>()
const season = ref('')
const discipline = ref('')
const seasons = computed(() => [...new Set(props.records.map(row => row.season))].sort((a,b) => b-a))
const events = computed(() => [...new Map(props.records.map(row => [row.discipline,row.name])).entries()].sort((a,b) => a[1].localeCompare(b[1])))
const rows = computed(() => props.records.filter(row => (!season.value || String(row.season) === season.value) && (!discipline.value || row.discipline === discipline.value)))
const participation = computed(() => new Set(rows.value.map(row => row.entry)).size)
const personalBests = computed(() => {
  const bests = new Map<string, Mark>()
  for (const mark of rows.value) {
    if (mark.status !== 'valid' || mark.value === null || mark.value <= 0 || mark.team) continue
    const existing = bests.get(mark.discipline)
    const timed = ['time_ms','duration_ms'].includes(mark.measurement)
    if (!existing || (timed ? mark.value < existing.value! : mark.value > existing.value!)) bests.set(mark.discipline,mark)
  }
  return [...bests.values()].sort((a,b) => a.name.localeCompare(b.name))
})
function previousBest(mark: Mark) {
  if (!season.value || mark.value === null) return ''
  const previous = props.records.filter(row => row.discipline === mark.discipline && row.season === mark.season-1 &&
    row.status === 'valid' && !row.team && row.value !== null && row.value > 0)
  if (!previous.length) return ''
  const timed = ['time_ms','duration_ms'].includes(mark.measurement)
  const values = previous.map(row => row.value!)
  const best = timed ? Math.min(...values) : Math.max(...values)
  const change = timed ? best-mark.value : mark.value-best
  return change === 0 ? 'Matched previous season' :
    formatPerformance(mark.measurement,Math.abs(change)) + (change > 0 ? ' improvement' : ' below previous season best')
}
</script>

<template>
  <section class="space-y-3" aria-label="Season progress">
    <p v-if="!records.length" class="text-sm">No published results are available for season progress.</p>
    <template v-else>
      <div class="flex flex-wrap gap-3 text-sm">
        <label>Season <select v-model="season" class="rounded border bg-transparent p-1"><option value="">All seasons</option><option v-for="year in seasons" :key="year" :value="String(year)">{{ year }}</option></select></label>
        <label>Event <select v-model="discipline" class="rounded border bg-transparent p-1"><option value="">All events</option><option v-for="[id,name] in events" :key="id" :value="id">{{ name }}</option></select></label>
      </div>
      <p class="text-sm">{{ participation }} published event entries across {{ new Set(rows.map(row => row.competition_id)).size }} competitions</p>
      <div v-if="personalBests.length" class="space-y-2">
        <h4 class="font-semibold">{{ season ? 'Season bests' : 'Personal bests' }}</h4>
        <ul class="grid gap-2 sm:grid-cols-2">
          <li v-for="mark in personalBests" :key="mark.id" class="rounded-lg border p-2 text-sm">
            <strong>{{ mark.name }} · {{ formatPerformance(mark.measurement,mark.value) }}</strong>
            <p>{{ mark.competition }} · {{ mark.season }}</p>
            <p v-if="previousBest(mark)">{{ previousBest(mark) }}</p>
          </li>
        </ul>
      </div>
      <details>
        <summary class="cursor-pointer font-medium">Published result history ({{ rows.length }})</summary>
        <ul class="max-h-64 divide-y overflow-auto text-sm">
          <li v-for="row in rows" :key="row.id" class="flex flex-wrap justify-between gap-2 py-2">
            <span><strong>{{ row.name }}</strong> · {{ row.season }} · {{ row.competition }} · {{ row.round }}</span>
            <span>{{ row.status === 'valid' ? formatPerformance(row.measurement,row.value) : row.status.toUpperCase() }}<template v-if="row.place"> · Place {{ row.place }}</template></span>
          </li>
        </ul>
      </details>
    </template>
  </section>
</template>
