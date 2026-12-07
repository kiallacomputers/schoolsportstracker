<script setup lang="ts">
type Staff = { id: string; name: string }
type Assignment = { round: string; lane: number; user: string }
type Roster = { measurement: string; lanes: number; heats: number[]; staff: Staff[]; assignments: Assignment[] }
const props = defineProps<{ school: string; events: { id: string; label: string }[] }>()
const db = useSupabaseClient()
const dialog = ref<HTMLDialogElement>()
const eventId = ref('')
const round = ref('')
const roster = ref<Roster>()
const loading = ref(false)
const saving = ref(false)
const error = ref('')
const notice = ref('')
let request = 0
const supported = computed(() => ['time_ms', 'duration_ms', 'distance_mm'].includes(roster.value?.measurement ?? ''))
const lanes = computed(() => Array.from({ length: roster.value?.lanes ?? 0 }, (_, i) => i + 1))
const inputClass = 'mt-1 block min-h-11 w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2'

function assigned(lane: number, target = round.value) {
 return roster.value?.assignments.filter(a => a.round === target && a.lane === lane).map(a => a.user) ?? []
}

function defaultOption(lane: number) {
 const [user] = assigned(lane, '')
 if (!round.value || !user) return 'Unassigned'
 const person = roster.value?.staff.find(s => s.id === user)
 return 'Use default · ' + (person?.name ?? 'Staff member no longer eligible')
}

async function load() {
 const current = ++request
 roster.value = undefined
 if (!eventId.value) return
 loading.value = true
 error.value = ''
 try {
  const { data, error: failure } = await db.rpc('scorer_roster', { p_school: props.school, p_event: eventId.value })
  if (current !== request) return
  if (failure) throw failure
  roster.value = data as Roster
 } catch (failure: any) {
  if (current === request) error.value = failure.message || 'Could not load the roster.'
 } finally {
  if (current === request) loading.value = false
 }
}

function changeEvent() {
 round.value = ''
 notice.value = ''
 void load()
}

function open(target?: string) {
 eventId.value = props.events[0]?.id ?? ''
 if (target && props.events.some(event => event.id === target)) {
  eventId.value = target
 }
 dialog.value?.showModal()
 changeEvent()
}

async function save(lane: number, users: string[], target = round.value) {
 if (saving.value || loading.value) return
 saving.value = true
 error.value = ''
 notice.value = ''
 try {
  const { error: failure } = await db.rpc('scorer_assign_slot', {
   p_school: props.school, p_event: eventId.value, p_round: target, p_lane: lane,
   p_users: users, p_previous: assigned(lane, target),
  })
  if (failure) throw failure
  if (roster.value) roster.value.assignments = roster.value.assignments
   .filter(a => a.round !== target || a.lane !== lane)
   .concat(users.map(user => ({ round: target, lane, user })))
  notice.value = 'Assignment updated.'
 } catch (failure: any) {
  await load()
  error.value = failure.message || 'Could not update the assignment.'
 } finally {
  saving.value = false
 }
}

function toggleStaff(user: string, selected: boolean) {
 const users = assigned(0, '')
 void save(0, selected ? [...users, user] : users.filter(id => id !== user), '')
}

function changeLane(lane: number, event: Event) {
 const user = (event.target as HTMLSelectElement).value
 void save(lane, user ? [user] : [])
}
defineExpose({ open })
</script>

<template>
 <button type="button" :disabled="!events.length" class="rounded-lg border border-[var(--border)] px-4 py-3 font-semibold disabled:opacity-50" @click="open()">Assign scorers</button>
 <dialog ref="dialog" aria-labelledby="scorer-roster-title" class="fixed inset-0 m-auto max-h-[90dvh] w-[min(92vw,38rem)] overflow-y-auto rounded-2xl bg-[var(--surface)] p-5 text-[var(--ink)] shadow-xl backdrop:bg-black/60" @cancel="saving && $event.preventDefault()">
  <div class="mb-4 flex items-center justify-between gap-3">
   <h2 id="scorer-roster-title" class="text-xl font-bold">Assign scorers</h2>
   <form method="dialog"><button class="min-h-11 rounded-lg border border-[var(--border)] px-3" :disabled="saving">Close</button></form>
  </div>
  <label class="block font-semibold">Event
   <select v-model="eventId" :disabled="saving" :class="inputClass" @change="changeEvent">
    <option v-for="event in events" :key="event.id" :value="event.id">{{ event.label }}</option>
   </select>
  </label>
  <p v-if="loading" role="status" class="mt-4">Loading roster…</p>
  <p v-if="error" role="alert" class="mt-4 text-red-600">{{ error }}</p>
  <p v-if="notice" role="status" class="mt-4 text-emerald-700">{{ notice }}</p>
  <template v-if="roster">
   <p v-if="!supported" class="mt-4">Staff Score Entry supports timed events and distance events.</p>
   <p v-else-if="!roster.staff.length" class="mt-4">Give staff the Scorer scope in Access Scopes before assigning them.</p>
   <template v-if="supported && lanes.length">
    <label class="mt-4 block font-semibold">Heat or final
     <select v-model="round" :disabled="saving" :class="inputClass" @change="notice=''">
      <option value="">All heats and final</option>
      <option v-for="heat in roster.heats" :key="heat">Heat {{ heat }}</option>
      <option>Final</option>
     </select>
    </label>
    <p class="mt-2 text-sm text-[var(--muted)]">Assignments apply to every heat and the final unless you set a different scorer for that lane.</p>
    <div class="mt-3 grid gap-2 sm:grid-cols-2">
     <label v-for="lane in lanes" :key="lane" class="rounded-lg border border-[var(--border)] p-2 text-sm font-semibold">Lane {{ lane }}
      <select :value="assigned(lane)[0] ?? ''" :disabled="saving" :class="inputClass" @change="changeLane(lane, $event)">
       <option value="">{{ defaultOption(lane) }}</option>
       <option v-if="assigned(lane)[0] && !roster.staff.some(s => s.id === assigned(lane)[0])" :value="assigned(lane)[0]" disabled>Staff member no longer eligible</option>
       <option v-for="person in roster.staff" :key="person.id" :value="person.id">{{ person.name }}</option>
      </select>
     </label>
    </div>
   </template>
   <fieldset v-if="supported" class="mt-4 space-y-1" :disabled="saving">
    <legend class="font-semibold">{{ lanes.length ? 'Scorers for races without lane allocations' : 'Event scorers' }}</legend>
    <label v-for="person in roster.staff" :key="person.id" class="flex min-h-10 items-center gap-2">
     <input type="checkbox" :checked="assigned(0, '').includes(person.id)" @change="toggleStaff(person.id, ($event.target as HTMLInputElement).checked)">{{ person.name }}
    </label>
    <button v-for="user in assigned(0, '').filter(id => !roster.staff.some(s => s.id === id))" :key="user" type="button" class="block min-h-10 underline" @click="toggleStaff(user, false)">Remove ineligible staff assignment</button>
   </fieldset>
  </template>
 </dialog>
</template>
