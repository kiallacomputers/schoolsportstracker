<script setup lang="ts">
useHead({ title: 'Student Login | School Sports Tracker' })

type PortalEvent = { id: string; competition: string; name: string; date: string; group: string; division: string; registered: boolean; open: boolean; full: boolean }
type Result = { id: string; competition: string; name: string; round: string; date: string | null; measurement: string; status: string; value: number | null; place: number | null }
type HeldRecord = { id: string; name: string; group: string; division: string; scope: string; measurement: string; value: number; date: string | null; current: boolean; replacement: { holder: string; value: number; date: string | null; beaten: boolean } | null }
type Portal = { profile: { name: string; school: string; yearLevel: string | null; house: string | null }; events: PortalEvent[]; results: Result[]; records: HeldRecord[] }
const sections = ['My Profile', 'My Results', 'My Records', 'Event Registration'] as const
const section = ref<typeof sections[number]>('My Profile')
const portal = ref<Portal>()
const email = ref('')
const code = ref('')
const codeSent = ref(false)
const busy = ref(true)
const error = ref('')
const notice = ref('')
const button = 'rounded-lg bg-blue-700 px-4 py-2 font-semibold text-white disabled:opacity-50'

function request<T>(body: Record<string, string>) {
  return $fetch<T>('/api/student/portal', { method: 'POST', body })
}

function dateLabel(value: string | null) {
  return value ? new Intl.DateTimeFormat('en-AU', { dateStyle: 'medium', timeZone: 'UTC' }).format(new Date(value + 'T00:00:00Z')) : 'Date unavailable'
}

function performance(result: Result) {
  if (result.status !== 'valid') return result.status.toUpperCase()
  return formatPerformance(result.measurement, result.value)
}

function formatPerformance(measurement: string, value: number | null) {
  if (value === null) return '—'
  if (measurement === 'distance_mm') return (value / 1000).toFixed(3) + ' m'
  if (['time_ms', 'duration_ms'].includes(measurement)) {
    const hundredths = Math.floor(value / 10)
    const seconds = Math.floor(hundredths / 100)
    return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0') + ':' + String(hundredths % 100).padStart(2, '0')
  }
  return String(value)
}

async function act(action: string, eventId?: string) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  notice.value = ''
  try {
    if (action === 'request') {
      await request({ action, email: email.value })
      codeSent.value = true
      notice.value = 'If your email is on the school roster, a passcode will arrive shortly.'
    } else if (action === 'verify') {
      await request({ action, email: email.value, code: code.value })
      portal.value = await request<Portal>({ action: 'view' })
      code.value = ''
    } else if (action === 'logout') {
      await request({ action })
      portal.value = undefined
      codeSent.value = false
      email.value = ''
      section.value = 'My Profile'
    } else if (eventId) {
      const records = portal.value?.records ?? []
      portal.value = { ...await request<Omit<Portal, 'records'>>({ action, eventId }), records }
      notice.value = action === 'register' ? 'Registration confirmed.' : 'Registration withdrawn.'
    }
  } catch (failure: any) {
    if (portal.value && failure.statusCode === 401) {
      portal.value = undefined
      codeSent.value = false
    }
    error.value = failure.data?.statusMessage || 'Unable to complete that request. Try again.'
  } finally {
    busy.value = false
  }
}

onMounted(async () => {
  try { portal.value = await request<Portal>({ action: 'view' }) }
  catch (failure: any) {
    if (failure.statusCode !== 401) error.value = failure.data?.statusMessage || 'Student Login is temporarily unavailable.'
  } finally { busy.value = false }
})
</script>

<template>
  <main class="min-h-screen bg-slate-50 px-4 py-8 text-slate-900">
    <section class="mx-auto space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-sm" :class="portal ? 'max-w-4xl' : 'max-w-md'">
      <header class="flex flex-wrap items-center justify-between gap-3">
        <h1 class="text-2xl font-bold">{{ portal ? portal.profile.school : 'Student Login' }}</h1>
        <button v-if="portal" type="button" class="text-sm font-semibold text-blue-700" :disabled="busy" @click="act('logout')">Sign out</button>
        <NuxtLink v-else to="/login" class="text-sm font-semibold text-blue-700">School Login</NuxtLink>
      </header>
      <p v-if="notice" role="status" class="text-sm text-emerald-800">{{ notice }}</p>
      <p v-if="error" role="alert" class="text-sm text-red-700">{{ error }}</p>

      <form v-if="!portal && !codeSent" class="space-y-3" @submit.prevent="act('request')">
        <label class="block text-sm font-semibold">School email
          <input v-model="email" required type="email" autocomplete="email" maxlength="254" class="mt-1 w-full rounded-lg border border-slate-300 p-3">
        </label>
        <button :class="button" :disabled="busy">Email me a passcode</button>
      </form>
      <form v-else-if="!portal" class="space-y-3" @submit.prevent="act('verify')">
        <label class="block text-sm font-semibold">One-time passcode
          <input v-model="code" required inputmode="numeric" autocomplete="one-time-code" maxlength="6" pattern="[0-9]{6}" class="mt-1 w-full rounded-lg border border-slate-300 p-3">
        </label>
        <div class="flex flex-wrap items-center gap-3">
          <button :class="button" :disabled="busy">Sign in</button>
          <button type="button" class="text-sm font-semibold text-blue-700" :disabled="busy" @click="codeSent = false; code = ''; error = ''; notice = ''">Change email or resend code</button>
        </div>
      </form>

      <template v-else>
        <nav aria-label="Student menu" class="flex flex-wrap gap-2 border-b border-slate-200 pb-3">
          <button v-for="item in sections" :key="item" type="button" :aria-current="section === item ? 'page' : undefined" class="rounded-lg px-3 py-2 text-sm font-semibold" :class="section === item ? 'bg-blue-700 text-white' : 'bg-slate-100 text-slate-800'" @click="section = item">{{ item }}</button>
        </nav>
        <h2 class="text-xl font-bold">{{ section }}</h2>
        <dl v-if="section === 'My Profile'" class="grid grid-cols-2 gap-3 text-sm">
          <dt class="font-semibold">Name</dt><dd>{{ portal.profile.name }}</dd>
          <dt class="font-semibold">Year level</dt><dd>{{ portal.profile.yearLevel || 'Unavailable' }}</dd>
          <dt class="font-semibold">House</dt><dd>{{ portal.profile.house || 'Unassigned' }}</dd>
        </dl>
        <template v-else-if="section === 'My Records'">
          <section aria-label="My records" class="rounded-xl border border-slate-200 p-4">
            <p v-if="!portal.records.length" class="mt-2 text-sm text-slate-600">You have no verified records linked to your results.</p>
            <ul v-else class="divide-y divide-slate-200">
              <li v-for="record in portal.records" :key="record.id" class="space-y-1 py-3">
                <p><strong>{{ record.name }}</strong><span v-if="record.group"> · {{ record.group }}</span><span v-if="record.division"> · {{ record.division }}</span></p>
                <p class="text-sm">{{ record.scope === 'ISR' ? 'Inter-school record' : 'School record' }} · {{ formatPerformance(record.measurement, record.value) }}<span v-if="record.date"> · {{ dateLabel(record.date) }}</span></p>
                <p v-if="record.current" class="text-sm font-semibold text-emerald-800">Current record</p>
                <p v-else-if="record.replacement" class="text-sm text-slate-700">{{ record.replacement.beaten ? 'Beaten by' : 'Replaced by' }} {{ record.replacement.holder }} · {{ formatPerformance(record.measurement, record.replacement.value) }}<span v-if="record.replacement.date"> · {{ dateLabel(record.replacement.date) }}</span></p>
                <p v-else class="text-sm text-slate-700">Former record</p>
              </li>
            </ul>
          </section>
        </template>
        <template v-else-if="section === 'My Results'">
          <p v-if="!portal.results.length" class="text-sm text-slate-600">You have no published results yet.</p>
          <ul v-else class="divide-y divide-slate-200">
            <li v-for="result in portal.results" :key="result.id" class="flex flex-wrap items-start justify-between gap-2 py-3">
              <div><strong>{{ result.name }} · {{ result.round }}</strong><p class="text-sm text-slate-600">{{ result.competition }} · {{ dateLabel(result.date) }}</p></div>
              <p>{{ performance(result) }}<span v-if="result.place"> · Place {{ result.place }}</span></p>
            </li>
          </ul>
        </template>
        <template v-else>
          <p v-if="!portal.events.length" class="text-sm text-slate-600">No upcoming events are available for you.</p>
          <ul v-else class="divide-y divide-slate-200">
            <li v-for="item in portal.events" :key="item.id" class="flex flex-wrap items-center justify-between gap-3 py-3">
              <div><strong>{{ item.name }}<span v-if="item.group"> · {{ item.group }}</span><span v-if="item.division"> · {{ item.division }}</span></strong><p class="text-sm text-slate-600">{{ item.competition }} · {{ dateLabel(item.date) }}</p><p v-if="item.registered" class="text-sm font-semibold text-emerald-800">Registered</p></div>
              <button v-if="item.open && (item.registered || !item.full)" type="button" :class="button" :disabled="busy" @click="act(item.registered ? 'withdraw' : 'register', item.id)">{{ item.registered ? 'Withdraw' : 'Register' }}</button>
              <span v-else class="text-sm text-slate-600">{{ item.open ? 'Event full' : 'Registration closed' }}</span>
            </li>
          </ul>
        </template>
      </template>
    </section>
  </main>
</template>
