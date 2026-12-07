<script setup lang="ts">
import { formatPerformance } from '~/utils/resultPerformance'

definePageMeta({ layout: false })
useHead({
  title: 'Live Carnival | SportsTracker',
  meta: [
    { name: 'robots', content: 'noindex, nofollow' },
    { name: 'referrer', content: 'no-referrer' },
  ],
})

type Result = { round: string; status: string; place: number | null; value: number | null; measurement: string }
type CarnivalEvent = {
  id: string; name: string; group: string | null; division: string | null
  day: string | null; time: string | null; venue: string | null; published?: number; results?: Result[]; marshalling?: string | null
}
type Board = {
  competition: string; events: CarnivalEvent[]
  houses?: { id: string; name: string; points: number }[]
}

const db = useSupabaseClient()
const board = ref<Board>()
const announcements=ref<{id:string;kind:string;message:string;event:string|null}[]>([])
const family = ref(false)
const includeProgress = ref(false)
const progressOpen = ref(false)
const progress = ref<InstanceType<typeof StudentSeasonProgress>['$props']['records']>()
import StudentSeasonProgress from '~/components/StudentSeasonProgress.vue'
const loading = ref(true)
const error = ref('')
const updated = ref('')
let timer: ReturnType<typeof setTimeout> | undefined
let active = false
let code = ''
let requestVersion = 0

async function refresh() {
  if (!active || !code) return
  const version = ++requestVersion
  clearTimeout(timer)
  try {
    const [{ data, error: failure }, announcementResponse, progressResponse] = await Promise.all([
      db.rpc(family.value ? 'carnival_family_view' : 'carnival_board', { p_code: code }),
      db.rpc('carnival_announcements', { p_code: code, p_family: family.value }),
      includeProgress.value && progressOpen.value ? db.rpc('family_student_progress', { p_code: code }) : null,
    ])
    if (!active || version !== requestVersion) return
    if (failure) throw failure
    board.value = (data ?? undefined) as Board | undefined
    progress.value = data && Array.isArray(progressResponse?.data) ? progressResponse.data : undefined
    announcements.value = data && !announcementResponse.error ? (announcementResponse.data ?? []) as typeof announcements.value : []
    error.value = data ? '' : 'This carnival link is unavailable or has expired.'
    updated.value = data ? new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : ''
  } catch {
    if (!active || version !== requestVersion) return
    error.value = board.value ? 'Connection lost. Showing the last update.' : 'Unable to load the carnival. Retrying.'
  } finally {
    if (active && version === requestVersion) {
      loading.value = false
      timer = setTimeout(refresh, 12000)
    }
  }
}

function readLink() {
  ++requestVersion
  clearTimeout(timer)
  const fragment = window.location.hash.slice(1)
  includeProgress.value = fragment.startsWith('family-progress=')
  family.value = includeProgress.value || fragment.startsWith('family=')
  const token = family.value ? fragment.slice(fragment.indexOf('=') + 1) : fragment
  progress.value = undefined
  progressOpen.value = false
  code = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(token) ? token : ''
  board.value = undefined
  announcements.value=[]
  loading.value = Boolean(code)
  error.value = code ? '' : 'Use the carnival link provided by your school.'
  void refresh()
}

onMounted(() => {
  active = true
  window.addEventListener('hashchange', readLink)
  readLink()
})
onBeforeUnmount(() => {
  active = false
  clearTimeout(timer)
  window.removeEventListener('hashchange', readLink)
})

function dateLabel(day: string | null) {
  return day ? new Intl.DateTimeFormat('en-AU', { dateStyle: 'medium', timeZone: 'UTC' })
    .format(new Date(day + 'T00:00:00Z')) : ''
}
</script>

<template>
  <main class="min-h-screen bg-slate-950 px-4 py-8 text-slate-100 sm:px-8 sm:py-12">
    <div class="mx-auto max-w-5xl space-y-8">
      <header class="flex flex-wrap items-end justify-between gap-3 border-b border-slate-700 pb-5">
        <div>
          <p class="text-sm font-semibold text-sky-300">{{ family ? 'Family carnival view' : 'Live carnival scoreboard' }}</p>
          <h1 class="mt-1 text-3xl font-bold tracking-tight sm:text-5xl">{{ board?.competition ?? 'SportsTracker' }}</h1>
        </div>
        <p v-if="updated" class="text-sm text-slate-300">Updated {{ updated }}</p>
      </header>

      <p v-if="error" role="status" class="rounded-xl border border-amber-500/60 p-4 text-amber-200">{{ error }}</p>
      <p v-if="loading" role="status">Loading the carnival…</p>
      <template v-if="board">
        <section v-if="announcements.length" aria-labelledby="announcements-heading">
          <h2 id="announcements-heading" class="mb-3 text-xl font-bold">Announcements</h2>
          <ul class="divide-y divide-slate-700 rounded-xl border border-slate-700">
            <li v-for="item in announcements" :key="item.id" class="p-4">
              <p class="text-sm font-semibold capitalize text-sky-200">{{ item.kind }}<template v-if="item.event"> ? {{ item.event }}</template></p>
              <p class="mt-1 break-words">{{ item.message }}</p>
            </li>
          </ul>
        </section>
        <details v-if="includeProgress" class="space-y-3 rounded-xl border border-slate-700 p-4" @toggle="progressOpen = ($event.target as HTMLDetailsElement).open; refresh()">
          <summary class="cursor-pointer font-semibold">Season progress</summary>
          <StudentSeasonProgress v-if="progress" :records="progress" />
          <p v-else class="text-sm">Season progress is loading or unavailable for this link.</p>
        </details>
        <section v-if="!family" aria-labelledby="house-heading">
          <h2 id="house-heading" class="mb-3 text-xl font-bold">House points</h2>
          <ol v-if="board.houses?.length" class="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <li v-for="house in board.houses" :key="house.id" class="min-w-0 rounded-xl bg-slate-800 p-4">
              <p class="break-words text-sm font-semibold text-slate-200">{{ house.name }}</p>
              <p class="mt-2 text-3xl font-bold tabular-nums text-sky-200">{{ house.points }}</p>
            </li>
          </ol>
          <p v-else class="text-slate-300">No house points have been published yet.</p>
        </section>

        <section aria-labelledby="events-heading">
          <h2 id="events-heading" class="mb-3 text-xl font-bold">{{ family ? 'Your events' : 'Running order' }}</h2>
          <p v-if="!board.events.length" class="text-slate-300">No events to show.</p>
          <ul v-else class="divide-y divide-slate-700 rounded-xl border border-slate-700">
            <li v-for="(event, index) in board.events" :key="event.id + ':' + index" class="p-4">
              <div class="flex flex-wrap items-start justify-between gap-2">
                <div>
                  <p class="font-semibold">{{ event.name }}</p>
                  <p class="text-sm text-slate-300">{{ [event.group, event.division, event.venue].filter(Boolean).join(' · ') }}</p>
                </div>
                <div class="text-sm text-slate-300">
                  <p>{{ [dateLabel(event.day), event.time?.slice(0, 5)].filter(Boolean).join(' · ') || 'Time to be confirmed' }}</p>
                  <p v-if="family && event.marshalling" class="capitalize text-sky-200">{{ event.marshalling }}</p>
                  <p v-if="!family && event.published" class="text-sky-200">{{ event.published }} published {{ event.published === 1 ? 'result' : 'results' }}</p>
                </div>
              </div>
              <ul v-if="event.results?.length" class="mt-3 flex flex-wrap gap-2">
                <li v-for="result in event.results" :key="result.round" class="rounded-md bg-slate-800 px-3 py-2 text-sm">
                  {{ result.round }} · {{ result.status === 'valid' ? formatPerformance(result.measurement, result.value) : result.status.toUpperCase() }}
                  <template v-if="result.place"> · Place {{ result.place }}</template>
                </li>
              </ul>
            </li>
          </ul>
        </section>
      </template>
    </div>
  </main>
</template>
