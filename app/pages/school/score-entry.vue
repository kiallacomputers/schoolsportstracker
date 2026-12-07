<script setup lang="ts">
definePageMeta({ layout: false })

type Task = {
 event: string; label: string; competition: string; scheduled: string | null
 kind: string; round: string | null; roundLabel: string; lane: number | null
 entry: string; name: string; attempt: number
}
type Result = {
 p_submission?: string; p_school: string; p_event: string; p_kind: string; p_round: string | null; p_entry: string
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
const offlineReady = ref(false)
const preparing = ref(false)
const online = ref(true)
const sessionKey = 'sst-offline-score-session'
const cacheLifetime = 12 * 60 * 60 * 1000
const conflicts = ref<Record<string,string>>({})
const synced = ref(0)
const pendingKey = (result: Result) => result.p_submission ?? [result.p_event,result.p_kind,result.p_round,result.p_entry,result.p_attempt].join(':')
const pendingName = (result: Result) => queue.value.find(item => sameTask(item,result))?.name ?? 'Saved entry'
function pendingMark(result: Result) {
 return result.p_kind === 'field' ? (result.p_value/1000).toFixed(3)+' m' : (result.p_value/1000).toFixed(2)+' seconds'
}
const fieldInputStarted = computed(() => Object.values(marks.value).some(value => Boolean(value)))

function sameTask(item: Task, result: Result) {
 return item.event === result.p_event && item.entry === result.p_entry &&
  item.round === result.p_round && item.kind === result.p_kind &&
  (item.kind !== 'field' || item.attempt === result.p_attempt)
}
const visibleQueue = computed(() => queue.value.filter(item => !pending.value.some(result => sameTask(item, result))))
function saveRoster() {
 if (!offlineReady.value || !storageKey) return
 sessionStorage.setItem(sessionKey, JSON.stringify({
  key: storageKey, school: schoolId.value, tasks: queue.value, expires: Date.now() + cacheLifetime,
 }))
}
async function prepareOffline() {
 if (!online.value || saving.value || preparing.value || !storageKey || !schoolId.value) return
 if (!('serviceWorker' in navigator)) {
  error.value = 'Offline reload is unavailable on this browser. Keep this page open while scoring.'
  return
 }
 preparing.value = true
 error.value = ''
 try {
  if (!await refreshQueue()) return
  const registration = await navigator.serviceWorker.register('/score-entry-offline.js', { scope: '/school/score-entry' })
  const worker = registration.active ?? await new Promise<ServiceWorker | null>(resolve => {
   const installing = registration.installing ?? registration.waiting
   if (!installing) { resolve(null); return }
   const timer = setTimeout(() => { installing.removeEventListener('statechange', changed); resolve(null) }, 15000)
   function changed() {
    if (installing?.state !== 'activated' && installing?.state !== 'redundant') return
    clearTimeout(timer)
    installing.removeEventListener('statechange', changed)
    resolve(installing.state === 'activated' ? installing : null)
   }
   installing.addEventListener('statechange', changed)
   changed()
  })
  if (!worker) throw new Error('Offline preparation is unavailable.')
  const assets = performance.getEntriesByType('resource').map(entry => entry.name)
  const ready = await new Promise<boolean>(resolve => {
   const channel = new MessageChannel()
   const timeout = setTimeout(() => { channel.port1.close(); resolve(false) }, 20000)
   channel.port1.onmessage = event => {
    clearTimeout(timeout)
    channel.port1.close()
    resolve(event.data?.ready === true)
   }
   worker.postMessage({ type: 'prepare-score-entry', assets }, [channel.port2])
  })
  if (!ready) throw new Error('Offline preparation failed. Keep this page open or try again online.')
  offlineReady.value = true
  saveRoster()
  notice.value = 'Offline scoring is ready in this tab for 12 hours.'
 } catch (failure) {
  offlineReady.value = false
  error.value = failure instanceof Error ? failure.message : 'Offline preparation failed.'
 } finally {
  preparing.value = false
 }
}
function updateConnection() {
 online.value = navigator.onLine
 if (online.value) void retry()
}
function restorePending() {
 const saved = JSON.parse(localStorage.getItem(storageKey) || 'null')
 pending.value = Array.isArray(saved) ? saved : saved?.p_entry ? [saved] : []
}


const admin = computed(() => ['platform_admin', 'school_admin'].includes(schoolRole.value))
const busy = computed(() => loading.value || preparing.value)
const task = computed(() => visibleQueue.value[0])
const fieldTasks = computed(() => {
 const first = task.value
 if (!first || first.kind !== 'field') return []
 return visibleQueue.value.filter(item => item.event === first.event && item.round === first.round && item.attempt === first.attempt)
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
 if (!online.value) return false
 loading.value = true
 error.value = ''
 try {
  const { data, error: failure } = await db.rpc('scorer_queue', { p_school: schoolId.value })
  if (failure) throw failure
  queue.value = (data ?? []) as Task[]
  resetInputs()
  saveRoster()
  return true
 } catch (failure: any) {
  error.value = failure.message || 'Could not load the running order.'
  return false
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
  p_submission: crypto.randomUUID(), p_school: schoolId.value, p_event: item.event, p_kind: item.kind, p_round: item.round,
  p_entry: item.entry, p_lane: item.lane, p_round_label: item.roundLabel,
  p_value: value, p_attempt: item.kind === 'field' ? item.attempt : null,
 }
}
function persistPending(next: Result[]) {
 try {
  if (next.length) localStorage.setItem(storageKey, JSON.stringify(next))
  else localStorage.removeItem(storageKey)
  pending.value = next
  return true
 } catch {
  error.value = 'This device could not store the pending results. Keep the score on screen and retry.'
  return false
 }
}
function enqueue(results: Result[]) {
 if (!storageKey || !persistPending([...pending.value, ...results])) return
 resetInputs()
 notice.value = online.value ? '' : 'Saved on this device. It will sync when you reconnect.'
 void retry()
}
function submitTime() {
 if (busy.value || saving.value || !task.value || !stopped.value) return
 enqueue([payload(task.value, elapsed.value)])
}
function submitAttempt() {
 if (busy.value || saving.value || !fieldTasks.value.length) return
 const results = fieldTasks.value.map(item => payload(item, Math.round(Number(marks.value[item.entry]) * 1000)))
 if (results.some(result => !Number.isSafeInteger(result.p_value) || result.p_value < 1 || result.p_value > 86400000)) {
  error.value = 'Enter a valid distance for each competitor.'
  return
 }
 enqueue(results)
}
async function retry() {
 if (!online.value || saving.value || !pending.value.length) return
 saving.value = true
 error.value = ''
 const snapshot = [...pending.value]
 conflicts.value = {}
 try {
  const { data: { user } } = await db.auth.getUser()
  if (!user || storageKey !== 'sst-scorer-pending:' + user.id) {
   throw new Error('Reconnect with the same staff account to sync the marks saved on this device.')
  }
  for (const result of snapshot) {
   const { error: failure } = await db.rpc(result.p_submission ? 'scorer_submit_once' : 'scorer_save', result)
   if (failure) {
    if (!['42501', '22023', 'P0001', '23505'].includes(failure.code)) throw failure
    conflicts.value[pendingKey(result)] = failure.message || 'Check with the results official.'
    continue
   }
   queue.value = queue.value.filter(item => !sameTask(item, result))
   saveRoster()
   if (!persistPending(pending.value.filter(item => pendingKey(item) !== pendingKey(result)))) return
   synced.value++
  }
  if (!running.value && !stopped.value && !Object.keys(marks.value).length) await refreshQueue()
  notice.value = pending.value.length ? '' : 'All queued results synced.'
 } catch (failure: any) {
  error.value = failure.message || 'Could not save. Retry when you have a connection.'
 } finally {
  saving.value = false
 }
}
function discardPending(result: Result) {
 if (saving.value || !window.confirm('Remove this device copy after the results official has reviewed it?')) return
 if (!persistPending(pending.value.filter(item => pendingKey(item) !== pendingKey(result)))) return
 delete conflicts.value[pendingKey(result)]
 if (pending.value.length) void retry()
 else void refreshQueue()
}
async function signOut() {
 if (pending.value.length) return
 sessionStorage.removeItem(sessionKey)
 offlineReady.value = false
 await db.auth.signOut()
 await navigateTo('/login')
}

onMounted(async () => {
 online.value = navigator.onLine
 window.addEventListener('online', updateConnection)
 window.addEventListener('offline', updateConnection)
 try {
  if (!online.value) {
   const cached = JSON.parse(sessionStorage.getItem(sessionKey) || 'null')
   if (!cached || cached.expires <= Date.now() ||
       (typeof route.query.school === 'string' && route.query.school !== cached.school)) {
    error.value = 'Open Score Entry online and prepare this school for offline use first.'
    return
   }
   storageKey = cached.key
   schoolId.value = cached.school
   queue.value = cached.tasks
   offlineReady.value = true
   restorePending()
   return
  }
  if (!await load()) { await navigateTo('/login'); return }
  const requested = route.query.school
  if (typeof requested === 'string' && schoolOptions.value.some(school => school.id === requested)) schoolId.value = requested
  if (!schoolId.value) { error.value = 'No school is assigned to this account.'; return }
  const { data: { user } } = await db.auth.getUser()
  if (!user) { await navigateTo('/login'); return }
  storageKey = 'sst-scorer-pending:' + user.id
  try {
   restorePending()
   const cached = JSON.parse(sessionStorage.getItem(sessionKey) || 'null')
   offlineReady.value = cached?.key === storageKey && cached.school === schoolId.value && cached.expires > Date.now()
  } catch {}
  await refreshQueue()
  if (pending.value.length && navigator.onLine) await retry()
 } catch (failure: any) {
  error.value = failure.message || 'Unable to open Score Entry.'
 } finally {
  loading.value = false
 }
})
onBeforeUnmount(() => { clearInterval(ticker); window.removeEventListener('online', updateConnection); window.removeEventListener('offline', updateConnection) })
</script>

<template>
 <div class="min-h-screen bg-slate-100 text-slate-900">
  <header class="bg-slate-900 text-white">
   <div class="mx-auto flex max-w-2xl items-center justify-between gap-4 px-4 py-4">
    <img src="/logo-sidebar.png" alt="School Sports Tracker" class="h-12 w-36 shrink-0 object-contain object-left sm:h-14 sm:w-48">
    <div class="flex items-center gap-4">
     <NuxtLink v-if="admin" :to="{path:'/school/race-day',query:{school:schoolId}}" class="underline">Event Day</NuxtLink>
     <button type="button" class="min-h-11 underline" :disabled="running || saving || !online || pending.length > 0" @click="signOut">Sign out</button>
    </div>
   </div>
  </header>
  <main class="mx-auto max-w-2xl space-y-4 px-4 py-6">
   <div class="flex items-center justify-between gap-3">
    <h1 class="text-3xl font-bold">Score Entry</h1>
    <StaffHelpWindow />
   </div>
   <label v-if="schoolOptions.length > 1" class="flex items-center gap-3 font-semibold">School
    <select v-model="schoolId" :disabled="busy || running || stopped || fieldInputStarted || !online || pending.length > 0" :class="inputClass" @change="offlineReady=false; refreshQueue()">
     <option v-for="school in schoolOptions" :key="school.id" :value="school.id">{{ school.name }}</option>
    </select>
   </label>
   <div class="flex flex-wrap items-center gap-3">
    <span class="text-sm font-semibold">{{ online ? (offlineReady ? 'Offline scoring ready' : 'Online') : 'Offline' }}</span>
    <button v-if="online" type="button" class="min-h-11 underline disabled:opacity-50" :disabled="busy || saving || running || stopped || fieldInputStarted" @click="prepareOffline">
     {{ preparing ? 'Preparing?' : 'Prepare offline scoring' }}
    </button>
   </div>
   <p v-if="notice" role="status" class="rounded-xl bg-emerald-100 p-3 text-emerald-900">{{ notice }}</p>
   <p v-if="error" role="alert" class="rounded-xl bg-red-100 p-3 text-red-900">{{ error }}</p>
   <p v-if="synced" class="text-sm text-green-700">{{ synced }} results synced in this session</p>
   <section v-if="pending.length" class="space-y-2 rounded-xl border border-amber-400 bg-amber-50 p-4">
    <p role="status">{{ saving ? 'Saving results…' : pending.length + ' pending on this device' }}</p>
    <button v-if="!saving && online" type="button" :class="primaryClass" @click="retry">Retry save</button>
    <ul class="divide-y divide-amber-300 text-sm">
     <li v-for="result in pending" :key="pendingKey(result)" class="py-2">
      <strong>{{ pendingName(result) }}</strong> {{ result.p_round_label }} {{ pendingMark(result) }}
      <p v-if="conflicts[pendingKey(result)]" class="text-red-800">Needs review. {{ conflicts[pendingKey(result)] }}</p>
      <button v-if="!saving && conflicts[pendingKey(result)]" type="button" class="min-h-11 underline" @click="discardPending(result)">Remove reviewed device copy</button>
     </li>
    </ul>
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
   <button type="button" :disabled="busy || running || stopped || !online" class="min-h-11 underline disabled:opacity-50" @click="refreshQueue">Refresh running order</button>
  </main>
 </div>
</template>
