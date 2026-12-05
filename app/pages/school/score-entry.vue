<script setup lang="ts">
definePageMeta({ layout: false })

type Task = {
 event: string; label: string; competition: string; scheduled: string | null
 kind: string; round: string | null; roundLabel: string; lane: number | null
 entry: string; name: string; attempt: number
}
type Result = {
 p_school: string; p_event: string; p_kind: string; p_round: string | null; p_entry: string
 p_lane: number | null; p_round_label: string; p_value: number; p_attempt: number | null
}

const db = useSupabaseClient()
const route = useRoute()
const { load, schoolId, schoolOptions, schoolRole } = useSchool()
const queue = ref<Task[]>([])
const marks = ref<Record<string, string>>({})
const pending = ref<Result[]>([])
const loading = ref(true)
const saving = ref(false)
const error = ref('')
const notice = ref('')
const elapsed = ref(0)
const running = ref(false)
const stopped = ref(false)
let started = 0
let ticker: ReturnType<typeof setInterval> | undefined
let storageKey = ''

const admin = computed(() => ['platform_admin', 'school_admin'].includes(schoolRole.value))
const busy = computed(() => loading.value || saving.value || pending.value.length > 0)
const task = computed(() => queue.value[0])
const fieldTasks = computed(() => {
 const first = task.value
 if (!first || first.kind !== 'field') return []
 return queue.value.filter(item => item.event === first.event && item.round === first.round && item.attempt === first.attempt)
})
const clock = computed(() => {
 const hundredths = Math.floor(elapsed.value / 10)
 const minutes = Math.floor(hundredths / 6000)
 const seconds = String(Math.floor(hundredths / 100) % 60).padStart(2, '0')
 return minutes + ':' + seconds + ':' + String(hundredths % 100).padStart(2, '0')
})
const inputClass = 'min-h-12 rounded-lg border border-slate-300 px-3'
const primaryClass = 'min-h-14 rounded-lg bg-blue-700 px-4 font-bold text-white disabled:opacity-50'

async function refreshQueue() {
 loading.value = true
 error.value = ''
 try {
  const { data, error: failure } = await db.rpc('scorer_queue', { p_school: schoolId.value })
  if (failure) throw failure
  queue.value = (data ?? []) as Task[]
  resetInputs()
 } catch (failure: any) {
  error.value = failure.message || 'Could not load the running order.'
 } finally {
  loading.value = false
 }
}
function resetInputs() {
 marks.value = {}
 elapsed.value = 0
 stopped.value = false
}
function start() {
 if (busy.value || running.value || stopped.value || !task.value) return
 notice.value = ''
 started = performance.now()
 elapsed.value = 0
 running.value = true
 ticker = setInterval(() => { elapsed.value = performance.now() - started }, 30)
}
function stop() {
 if (!running.value) return
 elapsed.value = Math.max(10, Math.round((performance.now() - started) / 10) * 10)
 clearInterval(ticker)
 running.value = false
 stopped.value = true
}
function payload(item: Task, value: number): Result {
 return {
  p_school: schoolId.value, p_event: item.event, p_kind: item.kind, p_round: item.round,
  p_entry: item.entry, p_lane: item.lane, p_round_label: item.roundLabel,
  p_value: value, p_attempt: item.kind === 'field' ? item.attempt : null,
 }
}
function persistPending() {
 try {
  if (pending.value.length) localStorage.setItem(storageKey, JSON.stringify(pending.value))
  else localStorage.removeItem(storageKey)
 } catch {}
}
function submitTime() {
 if (busy.value || !task.value || !stopped.value) return
 pending.value = [payload(task.value, elapsed.value)]
 persistPending()
 void retry()
}
function submitAttempt() {
 if (busy.value || !fieldTasks.value.length) return
 const results = fieldTasks.value.map(item => payload(item, Math.round(Number(marks.value[item.entry]) * 1000)))
 if (results.some(result => !Number.isSafeInteger(result.p_value) || result.p_value < 1 || result.p_value > 86400000)) {
  error.value = 'Enter a valid distance for each competitor.'
  return
 }
 pending.value = results
 persistPending()
 void retry()
}
async function retry() {
 if (saving.value || !pending.value.length) return
 saving.value = true
 notice.value = ''
 error.value = ''
 try {
  for (const result of pending.value) {
   const { error: failure } = await db.rpc('scorer_save', result)
   if (failure) throw failure
   pending.value = pending.value.slice(1)
   persistPending()
  }
  await refreshQueue()
  notice.value = 'Results saved.'
 } catch (failure: any) {
  error.value = failure.message || 'Could not save. Retry when you have a connection.'
 } finally {
  saving.value = false
 }
}
function discardPending() {
 if (!window.confirm('Discard the remaining unsaved results on this device?')) return
 pending.value = []
 persistPending()
 void refreshQueue()
}
async function signOut() {
 await db.auth.signOut()
 await navigateTo('/login')
}

onMounted(async () => {
 window.addEventListener('online', retry)
 try {
  if (!await load()) { await navigateTo('/login'); return }
  const requested = route.query.school
  if (typeof requested === 'string' && schoolOptions.value.some(school => school.id === requested)) schoolId.value = requested
  if (!schoolId.value) { error.value = 'No school is assigned to this account.'; return }
  const { data: { user } } = await db.auth.getUser()
  if (!user) { await navigateTo('/login'); return }
  storageKey = 'sst-scorer-pending:' + user.id
  try {
   const saved = JSON.parse(localStorage.getItem(storageKey) || 'null')
   pending.value = Array.isArray(saved) ? saved : saved?.p_entry ? [saved] : []
  } catch {}
  await refreshQueue()
  if (pending.value.length && navigator.onLine) await retry()
 } catch (failure: any) {
  error.value = failure.message || 'Unable to open Score Entry.'
 } finally {
  loading.value = false
 }
})
onBeforeUnmount(() => { clearInterval(ticker); window.removeEventListener('online', retry) })
</script>

<template>
 <div class="min-h-screen bg-slate-100 text-slate-900">
  <header class="bg-slate-900 text-white">
   <div class="mx-auto flex max-w-2xl items-center justify-between gap-4 px-4 py-4">
    <img src="/logo-sidebar.png" alt="School Sports Tracker" class="h-12 w-36 shrink-0 object-contain object-left sm:h-14 sm:w-48">
    <div class="flex items-center gap-4">
     <NuxtLink v-if="admin" :to="{path:'/school/race-day',query:{school:schoolId}}" class="underline">Event Day</NuxtLink>
     <button type="button" class="min-h-11 underline" :disabled="running || saving" @click="signOut">Sign out</button>
    </div>
   </div>
  </header>
  <main class="mx-auto max-w-2xl space-y-4 px-4 py-6">
   <div class="flex items-center justify-between gap-3">
    <h1 class="text-3xl font-bold">Score Entry</h1>
    <StaffHelpWindow />
   </div>
   <label v-if="schoolOptions.length > 1" class="flex items-center gap-3 font-semibold">School
    <select v-model="schoolId" :disabled="busy || running" :class="inputClass" @change="refreshQueue">
     <option v-for="school in schoolOptions" :key="school.id" :value="school.id">{{ school.name }}</option>
    </select>
   </label>
   <p v-if="notice" role="status" class="rounded-xl bg-emerald-100 p-3 text-emerald-900">{{ notice }}</p>
   <p v-if="error" role="alert" class="rounded-xl bg-red-100 p-3 text-red-900">{{ error }}</p>
   <section v-if="pending.length" class="space-y-2 rounded-xl border border-amber-400 bg-amber-50 p-4">
    <p role="status">{{ saving ? 'Saving results…' : 'Results are waiting to sync from this device.' }}</p>
    <button v-if="!saving" type="button" :class="primaryClass" @click="retry">Retry save</button>
    <button v-if="!saving" type="button" class="ml-3 min-h-12 underline" @click="discardPending">Discard unsaved results</button>
   </section>
   <p v-if="loading" role="status">Loading the running order…</p>
   <p v-else-if="!task && !error" class="rounded-xl bg-white p-4">No results are waiting for entry today.</p>
   <section v-if="task && !loading" class="space-y-4 rounded-xl bg-white p-4 shadow-sm sm:p-6">
    <div>
     <p class="text-sm text-slate-600">{{ task.competition }}<template v-if="task.scheduled"> · {{ task.scheduled.slice(0, 5) }}</template></p>
     <h2 class="text-2xl font-bold">{{ task.label }}</h2>
     <p class="mt-1 font-medium">{{ task.roundLabel }}<template v-if="task.lane !== null"> · Lane {{ task.lane }}</template></p>
    </div>
    <form v-if="fieldTasks.length" class="space-y-4" @submit.prevent="submitAttempt">
     <h3 class="text-lg font-bold">Attempt {{ task.attempt }} of 3</h3>
     <label v-for="item in fieldTasks" :key="item.entry" class="flex items-center justify-between gap-3 border-t border-slate-100 pt-3">
      <span class="font-medium">{{ item.name }}</span>
      <span class="flex items-center gap-2">
       <input v-model="marks[item.entry]" :disabled="busy" type="number" inputmode="decimal" min="0.001" step="0.001" required :class="[inputClass,'w-28']" :aria-label="'Distance in metres for ' + item.name">
       <span aria-hidden="true">m</span>
      </span>
     </label>
     <button :disabled="busy" :class="[primaryClass,'w-full']">Submit attempt {{ task.attempt }}</button>
    </form>
    <div v-else class="space-y-4">
     <p class="text-center font-semibold">{{ task.name }}</p>
     <p class="text-center text-6xl font-bold tabular-nums" aria-label="Elapsed time">{{ clock }}</p>
     <button v-if="!running && !stopped" type="button" :disabled="busy" :class="[primaryClass,'w-full']" @click="start">Start</button>
     <button v-else-if="running" type="button" class="min-h-14 w-full rounded-lg bg-red-700 font-bold text-white" @click="stop">Stop</button>
     <div v-else class="grid grid-cols-2 gap-3">
      <button type="button" :disabled="busy" :class="primaryClass" @click="submitTime">Submit time</button>
      <button type="button" :disabled="busy" class="min-h-14 rounded-lg border border-slate-300 font-semibold" @click="resetInputs">Reset timer</button>
     </div>
    </div>
   </section>
   <button type="button" :disabled="busy || running" class="min-h-11 underline disabled:opacity-50" @click="refreshQueue">Refresh running order</button>
  </main>
 </div>
</template>
