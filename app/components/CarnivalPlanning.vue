<script setup lang="ts">
import { delayVenue, scheduleClashes, type PlanningEvent } from '~/utils/carnivalPlanning'
const props = defineProps<{ events: PlanningEvent[]; competition: string; stage: string; canEdit: boolean; coverageChecked: boolean }>()
const emit = defineEmits<{ schedule: [event: string]; timetable: []; registrations: []; officials: [event: string] }>()
const venueEvent = ref('')
const delay = ref(10)
const timings = computed(() => props.events.filter(row => row.venue && row.date && row.time))
const issues = computed(() => props.events.flatMap(event => {
  const result: { event: PlanningEvent; text: string; action: 'schedule' | 'registrations' | 'officials' | 'rounds' }[] = []
  if (!event.date || !event.time || !event.venue || !event.duration) result.push({ event, text: 'Missing date, start, duration or venue', action: 'schedule' })
  if (!event.entries) result.push({ event, text: 'No entries', action: 'registrations' })
  if (event.scorers.length) result.push({ event, text: event.scorers.join(', '), action: 'officials' })
  if (props.stage === 'active' && event.entries && !event.rounds) result.push({ event, text: 'Rounds need setup', action: 'rounds' })
  return result
}))
const schedule = computed(() => delayVenue(props.events, venueEvent.value, delay.value))
const changed = computed(() => schedule.value.flatMap((event,index) => event === props.events[index] ? [] : [{ event, before: props.events[index]! }]))
const moves = computed(() => new Set(changed.value.map(row => row.event.id)))
const clashes = computed(() => scheduleClashes(schedule.value))
const selected = computed(() => changed.value.length ? clashes.value.filter(row=>moves.value.has(row.first.id)||moves.value.has(row.second.id)) : clashes.value)
const label = (row: PlanningEvent) => [row.name,row.group,row.division].join(' · ')
const input = 'rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2 text-sm'
</script>

<template>
  <section class="space-y-4 rounded-xl border border-[var(--border)] p-4">
    <div class="flex flex-wrap items-center justify-between gap-2">
      <h3 class="font-bold">Carnival readiness and schedule</h3>
      <button v-if="canEdit" type="button" class="text-sm font-semibold text-blue-600 underline" @click="emit('timetable')">Open timetable builder</button>
    </div>
    <p v-if="!events.length" class="text-sm">Add competition events to check readiness.</p>
    <template v-else>
      <p v-if="!coverageChecked" class="text-sm text-[var(--muted)]">Official coverage and clashes require access to scorer assignments.</p>
      <details>
        <summary class="cursor-pointer text-sm font-semibold">{{ issues.length }} setup items to review</summary>
        <ul class="mt-2 max-h-72 divide-y divide-[var(--border)] overflow-auto text-sm">
          <li v-for="issue in issues" :key="issue.event.id+issue.action" class="flex flex-wrap justify-between gap-2 py-2">
            <span><strong>{{ label(issue.event) }}</strong> · {{ issue.text }}</span>
            <button v-if="issue.action==='schedule' && canEdit" type="button" class="text-blue-600 underline" @click="emit('schedule',issue.event.id)">Edit schedule</button>
            <button v-if="issue.action==='registrations'" type="button" class="text-blue-600 underline" @click="emit('registrations')">Open registrations</button>
            <button v-if="issue.action==='officials' && coverageChecked" type="button" class="text-blue-600 underline" @click="emit('officials',issue.event.id)">Review scorers</button>
            <NuxtLink v-if="issue.action==='rounds'" :to="{path:'/school/race-day',query:{competition}}" class="text-blue-600 underline">Open Event Day</NuxtLink>
          </li>
        </ul>
      </details>
      <details v-if="timings.length" class="space-y-2">
        <summary class="cursor-pointer text-sm font-semibold">Preview a venue delay</summary>
        <p class="text-sm text-[var(--muted)]">Move the selected event and later events at its venue for this preview. Review the clash list before editing the running order.</p>
        <div class="flex flex-wrap gap-2">
          <label class="grid gap-1 text-sm">First delayed event
            <select v-model="venueEvent" :class="input">
              <option value="">Current timetable</option>
              <option v-for="row in timings" :key="row.id" :value="row.id">{{ row.date }} {{ row.time }} · {{ label(row) }} · {{ row.venue }}</option>
            </select>
          </label>
          <label class="grid gap-1 text-sm">Minutes <input v-model.number="delay" type="number" min="1" max="180" step="1" :class="input"></label>
        </div>
        <ul v-if="changed.length" class="max-h-64 divide-y divide-[var(--border)] overflow-auto text-sm">
          <li v-for="{event,before} in changed" :key="event.id" class="flex flex-wrap justify-between gap-2 py-2">
            <span>{{ label(event) }}</span><span>{{ before.date }} {{ before.time }} → {{ event.date }} {{ event.time }}</span>
          </li>
        </ul>
      </details>
      <details>
        <summary class="cursor-pointer text-sm font-semibold">{{ selected.length }} {{ changed.length ? 'conflicts involving delayed events' : 'current timetable conflicts' }}</summary>
        <ul class="mt-2 max-h-64 divide-y divide-[var(--border)] overflow-auto text-sm">
          <li v-for="clash in selected" :key="clash.first.id+clash.second.id" class="py-2">
            {{ label(clash.first) }} ({{ clash.first.time }}) and {{ label(clash.second) }} ({{ clash.second.time }}) · {{ clash.reasons.join(', ') }}
          </li>
        </ul>
      </details>
    </template>
  </section>
</template>
