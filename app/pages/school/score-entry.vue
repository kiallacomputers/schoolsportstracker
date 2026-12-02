<script setup lang="ts">
definePageMeta({ layout: false })
const db = useSupabaseClient()
const route = useRoute()
const { load, schoolId, schoolOptions, schoolRole } = useSchool()
type EventOption = { competition_id: string; competition_name: string; event_id: string; event_label: string; measurement: string }
type Entry = { kind: string; round_id: string | null; round_label: string; lane: number | null; entry_id: string; entrant: string }
type Pending = { p_school: string; p_event: string; p_kind: string; p_round: string | null; p_entry: string; p_lane: number | null; p_round_label: string; p_value: number; p_attempt: number | null }
const events = ref<EventOption[]>([])
const entries = ref<Entry[]>([])
const competition = ref('')
const eventId = ref('')
const round = ref('')
const entryId = ref('')
const preferredLane = ref<number | null>(null)
const attempt = ref(1)
const metres = ref('')
const pending = ref<Pending | null>(null)
const busy = ref(false)
const loading = ref(true)
const error = ref('')
const notice = ref('')
const elapsed = ref(0)
const running = ref(false)
let started = 0
let ticker: ReturnType<typeof setInterval> | undefined
let storageKey = ''
let loadVersion = 0
const admin = computed(() => ['platform_admin', 'school_admin'].includes(schoolRole.value))
const schools = computed(() => schoolOptions.value)
const competitions = computed(() => [...new Map(events.value.map(e => [e.competition_id, e.competition_name])).entries()])
const competitionEvents = computed(() => events.value.filter(e => e.competition_id === competition.value))
const event = computed(() => events.value.find(e => e.event_id === eventId.value))
const rounds = computed(() => [...new Set(entries.value.map(e => e.round_label))])
const roundEntries = computed(() => entries.value.filter(e => e.round_label === round.value))
const entry = computed(() => roundEntries.value.find(e => e.entry_id === entryId.value))
const field = computed(() => event.value?.measurement === 'distance_mm')
const locked = computed(() => loading.value || busy.value || running.value || Boolean(pending.value))
const time = computed(() => {
 const n = Math.floor(elapsed.value / 10)
 return Math.floor(n / 6000) + ':' + String(Math.floor(n / 100) % 60).padStart(2, '0') + ':' + String(n % 100).padStart(2, '0')
})
async function refreshEvents() {
 const version = ++loadVersion
 loading.value = true
 error.value = ''
 try {
  const { data, error: failure } = await db.rpc('scorer_events', { p_school: schoolId.value })
  if (version !== loadVersion) return
  if (failure) throw failure
  events.value = data ?? []
  if (!competitions.value.some(([id]) => id === competition.value)) competition.value = competitions.value[0]?.[0] ?? ''
  if (!competitionEvents.value.some(e => e.event_id === eventId.value)) eventId.value = competitionEvents.value.length === 1 ? competitionEvents.value[0]!.event_id : ''
  await refreshEntries(version)
 } catch (failure: any) {
  if (version === loadVersion) error.value = failure.message || 'Unable to load today’s events.'
 } finally {
  if (version === loadVersion) loading.value = false
 }
}
async function refreshEntries(version = ++loadVersion) {
 loading.value = true
 error.value = ''
 const priorRound = round.value
 entries.value = []
 round.value = ''
 entryId.value = ''
 elapsed.value = 0
 try {
  if (!eventId.value) return
  const { data, error: failure } = await db.rpc('scorer_entries', { p_school: schoolId.value, p_event: eventId.value })
  if (version !== loadVersion) return
  if (failure) throw failure
  entries.value = data ?? []
  round.value = rounds.value.includes(priorRound) ? priorRound : (rounds.value[0] ?? '')
  selectRound()
 } catch (failure: any) {
  if (version === loadVersion) error.value = failure.message || 'Unable to load competitors.'
 } finally {
  if (version === loadVersion) loading.value = false
 }
}
function selectRound() {
 entryId.value = roundEntries.value.find(e => e.lane !== null && e.lane === preferredLane.value)?.entry_id ??
  (roundEntries.value.length === 1 && roundEntries.value[0]!.lane !== null ? roundEntries.value[0]!.entry_id : '')
 elapsed.value = 0
 metres.value = ''
}
function selectEntry() {
 if (entry.value?.lane != null) preferredLane.value = entry.value.lane
 elapsed.value = 0
 metres.value = ''
}
function start() {
 if (!entry.value || locked.value) return
 notice.value = ''
 elapsed.value = 0
 started = performance.now()
 running.value = true
 ticker = setInterval(() => { elapsed.value = performance.now() - started }, 30)
}
function stop() {
 if (!running.value) return
 elapsed.value = Math.max(10, Math.round((performance.now() - started) / 10) * 10)
 clearInterval(ticker)
 running.value = false
 void record(elapsed.value)
}
async function record(value: number) {
 const target = entry.value
 if (locked.value || !target || !Number.isSafeInteger(value) || value < 1) return
 pending.value = { p_school: schoolId.value, p_event: eventId.value, p_kind: target.kind,
  p_round: target.round_id, p_entry: target.entry_id, p_lane: target.lane, p_round_label: target.round_label,
  p_value: value, p_attempt: field.value ? attempt.value : null }
 try { localStorage.setItem(storageKey, JSON.stringify(pending.value)) } catch {}
 await retry()
}
async function retry() {
 if (busy.value || !pending.value) return
 busy.value = true
 error.value = ''
 notice.value = ''
 try {
  const { error: failure } = await db.rpc('scorer_save', pending.value)
  if (failure) throw failure
  if (pending.value?.p_kind === 'field' && pending.value.p_entry === entryId.value) {
   metres.value = ''
   attempt.value = Math.min(3, (pending.value.p_attempt ?? 1) + 1)
  }
  pending.value = null
  try { localStorage.removeItem(storageKey) } catch {}
  notice.value = 'Saved. Ready for the next entry.'
 } catch (failure: any) {
  error.value = failure.message || 'Could not save. Retry when you have a connection.'
 } finally { busy.value = false }
}
function discardPending() {
 if (!window.confirm('Discard the unsaved result on this device?')) return
 pending.value = null
 error.value = ''
 try { localStorage.removeItem(storageKey) } catch {}
 void refreshEvents()
}
async function signOut() {
 await db.auth.signOut()
 await navigateTo('/login')
}
onMounted(async () => {
 try {
  if (!await load()) { await navigateTo('/login'); return }
  const requested = route.query.school
  if (typeof requested === 'string' && schools.value.some(s => s.id === requested)) schoolId.value = requested
  if (!schoolId.value) { error.value = 'No school is assigned to this account.'; return }
  const { data: { user } } = await db.auth.getUser()
  if (!user) { await navigateTo('/login'); return }
  storageKey = 'sst-scorer-pending:' + user.id
  try { pending.value = JSON.parse(localStorage.getItem(storageKey) || 'null') } catch {}
  await refreshEvents()
  if (pending.value && navigator.onLine) await retry()
 } catch (failure: any) { error.value = failure.message || 'Unable to open Score Entry.' }
 finally { loading.value = false }
 window.addEventListener('online', retry)
})
onBeforeUnmount(() => { clearInterval(ticker); window.removeEventListener('online', retry) })
</script>

<template>
 <div class="min-h-screen bg-slate-100 text-slate-900">
  <header class="bg-slate-900 text-white">
   <div class="mx-auto flex max-w-2xl items-center justify-between gap-4 px-4 py-4">
    <img src="/logo.png" alt="School Sports Tracker" class="h-12 w-28 shrink-0 rounded-md bg-white object-contain px-2 py-1 sm:h-14 sm:w-36">
    <div class="flex items-center gap-4">
     <NuxtLink v-if="admin" to="/school/race-day" class="underline">Event Day</NuxtLink>
     <button type="button" class="min-h-11 underline" :disabled="running || busy" @click="signOut">Sign out</button>
    </div>
   </div>
  </header>
  <main class="mx-auto max-w-2xl space-y-4 px-4 py-6">
   <h1 class="text-3xl font-bold">Score Entry</h1>
   <h2 v-if="!admin && events.length" class="font-semibold">My assignments</h2>
   <p role="status" v-if="notice" class="rounded-xl bg-emerald-100 p-3 text-emerald-900">{{ notice }}</p>
   <p role="alert" v-if="error" class="rounded-xl bg-red-100 p-3 text-red-900">{{ error }}</p>
   <section v-if="pending" class="space-y-3 rounded-xl border border-amber-400 bg-amber-50 p-4">
    <p class="font-semibold">{{ busy ? 'Saving result…' : 'Result pending on this device' }}</p>
    <button type="button" :disabled="busy" class="min-h-12 rounded-lg bg-blue-700 px-4 text-white" @click="retry">Retry save</button>
    <button type="button" :disabled="busy" class="ml-3 min-h-12 underline" @click="discardPending">Discard pending result</button>
   </section>
   <section class="space-y-4 rounded-xl bg-white p-4 shadow-sm sm:p-6">
    <label v-if="schools.length > 1" class="block font-semibold">School
     <select v-model="schoolId" :disabled="locked" class="mt-1 block min-h-12 w-full rounded border p-2" @change="competition=''; eventId=''; refreshEvents()"><option v-for="s in schools" :key="s.id" :value="s.id">{{s.name}}</option></select>
    </label>
    <p v-if="loading" role="status">Loading score entry…</p>
    <p v-else-if="!events.length && !error">{{ admin ? 'No active competition is available today for this account.' : 'You have no scoring assignments today.' }}</p>
    <template v-if="events.length">
     <label class="block font-semibold">Competition
      <select v-model="competition" :disabled="locked" class="mt-1 block min-h-12 w-full rounded border p-2" @change="eventId=''; refreshEntries()"><option v-for="[id,name] in competitions" :key="id" :value="id">{{name}}</option></select>
     </label>
     <label class="block font-semibold">Event
      <select v-model="eventId" :disabled="locked" class="mt-1 block min-h-12 w-full rounded border p-2" @change="refreshEntries()"><option value="">Choose an event</option><option v-for="e in competitionEvents" :key="e.event_id" :value="e.event_id">{{e.event_label}}</option></select>
     </label>
     <p v-if="eventId && !loading && !entries.length">There are no open results for this event.</p>
     <div v-if="entries.length" class="grid gap-3 sm:grid-cols-2">
      <label class="font-semibold">Round
       <select v-model="round" :disabled="locked" class="mt-1 block min-h-12 w-full rounded border p-2" @change="selectRound"><option v-for="label in rounds" :key="label">{{label}}</option></select>
      </label>
      <label class="font-semibold">{{ roundEntries.some(e => e.lane !== null) ? 'Lane' : 'Competitor' }}
       <select v-model="entryId" :disabled="locked" class="mt-1 block min-h-12 w-full rounded border p-2" @change="selectEntry"><option value="">Choose a lane or competitor</option><option v-for="e in roundEntries" :key="e.entry_id" :value="e.entry_id">{{e.lane !== null ? 'Lane '+e.lane+' · ' : ''}}{{e.entrant}}</option></select>
      </label>
     </div>
    </template>
    <button type="button" :disabled="locked" class="min-h-11 underline" @click="refreshEvents">Refresh events</button>
   </section>
   <section v-if="entry && field" class="rounded-xl bg-white p-4 shadow-sm sm:p-6">
    <form class="space-y-4" @submit.prevent="record(Math.round(Number(metres)*1000))">
     <label class="block font-semibold">Attempt<select v-model.number="attempt" :disabled="locked" class="mt-1 block min-h-12 w-full rounded border p-2"><option v-for="n in 3" :key="n" :value="n">{{n}}</option></select></label>
     <label class="block font-semibold">Distance (metres)<input v-model="metres" :disabled="locked" type="number" inputmode="decimal" step="0.001" min="0.001" required class="mt-1 block min-h-12 w-full rounded border p-2"></label>
     <button :disabled="locked" class="min-h-14 w-full rounded-lg bg-blue-700 font-bold text-white disabled:opacity-50">Record attempt</button>
    </form>
   </section>
   <section v-else-if="entry" class="space-y-4 rounded-xl bg-white p-4 shadow-sm sm:p-6">
    <p class="text-center text-6xl font-bold tabular-nums" aria-label="Elapsed time">{{ time }}</p>
    <div class="grid grid-cols-2 gap-3">
     <button type="button" :disabled="locked" class="min-h-14 rounded-lg bg-blue-700 font-bold text-white disabled:opacity-50" @click="start">Start</button>
     <button type="button" :disabled="!running" class="min-h-14 rounded-lg bg-red-700 font-bold text-white disabled:opacity-50" @click="stop">Stop &amp; record</button>
    </div>
   </section>
  </main>
 </div>
</template>
