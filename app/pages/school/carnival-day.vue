<script setup lang="ts">
import type { IScannerControls } from '@zxing/browser'

definePageMeta({ layout: 'workspace' })
const db = useSupabaseClient()
const route = useRoute()
const { schoolId } = useSchool()
const { has } = useSchoolPermissions()
const manage = computed(() => has('race_day.manage'))
const allowed = computed(() => manage.value || has('race_day.enter_results'))

type Choice = { id: string; name: string; status: string }
type Event = { id: string; age_group: string | null; division: string | null; event_definitions: { name: string } | null }
type RosterRow = { id: string; name: string; status: string | null }
type Board = { enabled: boolean; code: string | null }
type Pass = { bib: string; family: string | null; expires: string | null }
type Mark = 'present' | 'called' | 'ready' | 'absent'

const competitions = ref<Choice[]>([])
const events = ref<Event[]>([])
const roster = ref<RosterRow[]>([])
const competition = ref('')
const eventId = ref('')
const status = ref<Mark>('present')
const query = ref('')
const bibInput = ref('')
const board = ref<Board>()
const boardLink = ref('')
const busy = ref(false)
const loading = ref(false)
const error = ref('')
const notice = ref('')
const selected = ref<RosterRow>()
const passImage = ref('')
const passCode = ref('')
const passLink = ref('')
const familyExpiry = ref('')
const camera = ref(false)
const video = ref<HTMLVideoElement>()
let scanner: IScannerControls | undefined
let cameraVersion = 0

const statuses: Mark[] = ['present', 'called', 'ready', 'absent']
const visibleRoster = computed(() => roster.value.filter(row =>
  row.name.toLocaleLowerCase().includes(query.value.trim().toLocaleLowerCase())))
const selectedCompetition = computed(() => competitions.value.find(row => row.id === competition.value))
const canMark = computed(() => ['registration', 'active'].includes(selectedCompetition.value?.status ?? ''))
const eventLabel = (event: Event) => [event.event_definitions?.name ?? 'Event', event.age_group, event.division].filter(Boolean).join(' · ')
const message = (failure: unknown) => (failure as { message?: string } | null)?.message || 'Carnival Day could not complete the request.'
const shareUrl = (fragment: string) => window.location.origin + '/live#' + fragment

watch([schoolId, allowed], async ([school, access], _, onCleanup) => {
  let active = true
  onCleanup(() => { active = false })
  competitions.value = []
  competition.value = ''
  if (!school || !access) return
  error.value = ''
  const { data, error: failure } = await db.from('competitions')
    .select('id,name,status').eq('organiser_school_id', school)
    .in('status', ['draft', 'registration', 'active', 'completed']).order('starts_on', { ascending: false })
  if (!active) return
  if (failure) { error.value = message(failure); return }
  competitions.value = (data || []) as Choice[]
  const requested = route.query.competition
  competition.value = typeof requested === 'string' && competitions.value.some(c => c.id === requested)
    ? requested : competitions.value.find(c => c.status === 'active')?.id ?? competitions.value[0]?.id ?? ''
}, { immediate: true })

watch([competition, manage], async ([id, canManage], _, onCleanup) => {
  let active = true
  onCleanup(() => { active = false })
  events.value = []
  eventId.value = ''
  board.value = undefined
  boardLink.value = ''
  if (!id) return
  const [eventResponse, boardResponse] = await Promise.all([
    db.from('competition_events').select('id,age_group,division,event_definitions(name)')
      .eq('competition_id', id).order('scheduled_on').order('starts_at').order('schedule_order').order('id'),
    canManage ? db.rpc('carnival_control', { p_competition: id }) : null,
  ])
  if (!active) return
  const failure = eventResponse.error ?? boardResponse?.error
  if (failure) { error.value = message(failure); return }
  events.value = (eventResponse.data || []) as unknown as Event[]
  eventId.value = events.value[0]?.id ?? ''
  if (boardResponse?.data) setBoard(boardResponse.data as Board)
})

function setBoard(value: Board) {
  board.value = value
  boardLink.value = value.enabled && value.code ? shareUrl(value.code) : ''
}

watch(eventId, () => {
  stopCamera()
  clearPass()
  query.value = ''
  bibInput.value = ''
  roster.value = []
  void loadRoster()
})

async function loadRoster() {
  const id = eventId.value
  if (!id) { loading.value = false; return }
  loading.value = true
  const { data, error: failure } = await db.rpc('carnival_roster', { p_event: id })
  if (id !== eventId.value) return
  loading.value = false
  if (failure) { error.value = message(failure); return }
  roster.value = (data ?? []) as RosterRow[]
}

async function action(run: () => Promise<void>) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  notice.value = ''
  try { await run() } catch (failure) { error.value = message(failure) }
  finally { busy.value = false }
}

function updateBoard(enabled: boolean, rotate = false) {
  return action(async () => {
    const id = competition.value
    const { data, error: failure } = await db.rpc('carnival_control', {
      p_competition: id, p_enabled: enabled, p_rotate: rotate,
    })
    if (failure) throw failure
    if (competition.value === id) setBoard(data as Board)
    notice.value = enabled ? 'Scoreboard link is active.' : 'Scoreboard and family links are hidden.'
  })
}

function clearPass() {
  selected.value = undefined
  passImage.value = ''
  passCode.value = ''
  passLink.value = ''
  familyExpiry.value = ''
}

function openPass(row: RosterRow) {
  return action(async () => {
    const id = eventId.value
    const { data, error: failure } = await db.rpc('carnival_pass', { p_event: id, p_student: row.id })
    if (failure) throw failure
    const qr = await import('qrcode')
    const image = await qr.toDataURL((data as Pass).bib, { width: 240, margin: 3 })
    if (eventId.value !== id) return
    selected.value = row
    passImage.value = image
    passCode.value = (data as Pass).bib
    passLink.value = ''
    familyExpiry.value = ''
  })
}

function family(mode: 'issue' | 'revoke' | 'progress') {
  const row = selected.value
  if (!row) return
  return action(async () => {
    const id = eventId.value
    const { data, error: failure } = await (mode === 'progress'
      ? db.rpc('issue_family_progress_link', { p_event: id, p_student: row.id })
      : db.rpc('carnival_pass', { p_event: id, p_student: row.id, p_family: mode }))
    if (failure) throw failure
    if (eventId.value !== id) return
    const pass = data as Pass
    passLink.value = pass.family ? shareUrl((mode === 'progress' ? 'family-progress=' : 'family=') + pass.family) : ''
    familyExpiry.value = pass.expires ? new Date(pass.expires).toLocaleString() : ''
    notice.value = mode === 'revoke' ? 'Family link revoked.' : 'Family link created. Share it privately.'
  })
}

const uuidPattern = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i
function mark(row?: RosterRow, bib?: string) {
  return action(async () => {
    const code = bib?.trim()
    if (!row && (!code || !uuidPattern.test(code))) throw new Error('Enter a valid bib code or choose a student from the roster.')
    const id = eventId.value
    const currentStatus = status.value
    const { data, error: failure } = await db.rpc('carnival_mark', {
      p_event: id, p_status: currentStatus, p_student: row?.id ?? null, p_bib: code ?? null,
    })
    if (failure) throw failure
    if (eventId.value !== id) return
    const student = roster.value.find(item => item.id === data)
    if (student) student.status = currentStatus
    notice.value = (student?.name ?? 'Student') + ' marked ' + currentStatus + '.'
    bibInput.value = ''
  })
}

function stopCamera() {
  cameraVersion++
  scanner?.stop()
  scanner = undefined
  camera.value = false
}
async function startCamera() {
  if (!canMark.value || !eventId.value || camera.value) return
  const version = ++cameraVersion
  error.value = ''
  camera.value = true
  await nextTick()
  try {
    const { BrowserQRCodeReader } = await import('@zxing/browser')
    if (version !== cameraVersion || !video.value) return
    const controls = await new BrowserQRCodeReader().decodeFromConstraints(
      { video: { facingMode: { ideal: 'environment' } }, audio: false }, video.value,
      result => {
        if (!result || version !== cameraVersion) return
        stopCamera()
        void mark(undefined, result.getText())
      },
    )
    if (version !== cameraVersion) controls.stop()
    else scanner = controls
  } catch {
    if (version !== cameraVersion) return
    stopCamera()
    error.value = 'Camera unavailable. Enter a bib code or use the roster below.'
  }
}
onBeforeUnmount(stopCamera)
</script>

<template>
  <div class="mx-auto max-w-5xl space-y-5">
    <UiPageHeader title="Carnival Day" />
    <p v-if="!allowed" class="rounded-xl border border-[var(--border)] p-4">Carnival Day requires marshalling or Event Day access.</p>
    <template v-else>
      <div class="grid gap-4 sm:grid-cols-2">
        <label class="block text-sm font-semibold">Competition
          <select v-model="competition" :disabled="busy" class="mt-1 block w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-3">
            <option value="">Choose a competition</option>
            <option v-for="item in competitions" :key="item.id" :value="item.id">{{ item.name }}</option>
          </select>
        </label>
        <label class="block text-sm font-semibold">Event
          <select v-model="eventId" :disabled="busy || !competition" class="mt-1 block w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-3">
            <option value="">Choose an event</option>
            <option v-for="item in events" :key="item.id" :value="item.id">{{ eventLabel(item) }}</option>
          </select>
        </label>
      </div>

      <p v-if="error" role="alert" class="text-red-600">{{ error }}</p>
      <p v-if="notice" role="status" class="text-sm text-[var(--muted)]">{{ notice }}</p>

      <UiPanel v-if="manage && competition && board" class="space-y-3">
        <h2 class="font-bold">Live scoreboard</h2>
        <p class="text-sm text-[var(--muted)]">The shared scoreboard shows the running order and house points. Family links show one student's schedule and published results.</p>
        <div class="flex flex-wrap items-center gap-3">
          <button type="button" :disabled="busy" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm font-semibold" @click="updateBoard(!board.enabled)">
            {{ board.enabled ? 'Hide scoreboard' : 'Enable scoreboard' }}
          </button>
          <button v-if="board.enabled" type="button" :disabled="busy" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm" @click="updateBoard(true, true)">Replace scoreboard link</button>
          <a v-if="boardLink" :href="boardLink" target="_blank" rel="noopener" class="font-semibold underline">Open scoreboard</a>
        </div>
        <label v-if="boardLink" class="block text-sm font-semibold">Share link
          <input readonly :value="boardLink" class="mt-1 block w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2" @focus="($event.target as HTMLInputElement).select()">
        </label>
        <p v-if="board.enabled && selectedCompetition?.status === 'draft'" class="text-sm">The board becomes visible when Registrations opens.</p>
      </UiPanel>

      <CarnivalAnnouncements v-if="manage && competition && board" :competition="competition" :event="eventId" :board-enabled="board.enabled" />

      <UiPanel v-if="eventId" class="space-y-4">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <h2 class="font-bold">Event marshalling</h2>
          <button type="button" :disabled="loading || busy" class="min-h-11 underline" @click="loadRoster">Refresh roster</button>
        </div>
        <p v-if="!canMark" class="text-sm text-[var(--muted)]">Attendance can be marked during Registrations and Event Day.</p>
        <div v-else class="flex flex-wrap items-end gap-3">
          <label class="block text-sm font-semibold">Mark as
            <select v-model="status" :disabled="busy || camera" class="mt-1 block rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2 capitalize">
              <option v-for="item in statuses" :key="item" :value="item">{{ item }}</option>
            </select>
          </label>
          <button type="button" class="rounded-lg bg-blue-700 px-3 py-2 text-sm font-semibold text-white" :disabled="busy" @click="camera ? stopCamera() : startCamera()">
            {{ camera ? 'Stop camera' : 'Scan bib QR' }}
          </button>
          <form class="flex flex-wrap items-end gap-2" @submit.prevent="mark(undefined, bibInput)">
            <label class="block text-sm font-semibold">Bib code
              <input v-model="bibInput" class="mt-1 block rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2" autocomplete="off" required>
            </label>
            <button type="submit" :disabled="busy" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm">Mark bib</button>
          </form>
        </div>
        <video v-if="camera" ref="video" autoplay playsinline muted class="w-full max-w-sm rounded-lg" />
        <label class="block text-sm font-semibold">Find a student
          <input v-model="query" type="search" class="mt-1 block w-full max-w-sm rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2">
        </label>
        <p v-if="loading" role="status">Loading roster…</p>
        <p v-else-if="!visibleRoster.length" class="text-sm text-[var(--muted)]">No matching students.</p>
        <ul v-else class="divide-y divide-[var(--border)]">
          <li v-for="row in visibleRoster" :key="row.id" class="flex flex-wrap items-center justify-between gap-2 py-3">
            <div><span class="block font-semibold">{{ row.name }}</span><span class="text-sm capitalize text-[var(--muted)]">{{ row.status ?? 'Not marked' }}</span></div>
            <div class="flex flex-wrap gap-2">
              <button v-if="canMark" type="button" :disabled="busy" :aria-label="'Mark ' + row.name + ' ' + status" class="min-h-11 rounded-lg border border-[var(--border)] px-3 text-sm" @click="mark(row)">Mark {{ status }}</button>
              <button type="button" :disabled="busy" :aria-label="'Open passes for ' + row.name" class="min-h-11 rounded-lg border border-[var(--border)] px-3 text-sm" @click="openPass(row)">Passes</button>
            </div>
          </li>
        </ul>
      </UiPanel>

      <UiPanel v-if="selected" class="space-y-3">
        <div class="flex items-center justify-between gap-3">
          <h2 class="font-bold">Passes for {{ selected.name }}</h2>
          <button type="button" class="min-h-11 underline" @click="clearPass">Close passes</button>
        </div>
        <img v-if="passImage" :src="passImage" width="240" height="240" alt="Student bib QR code">
        <p v-if="passCode" class="break-all text-sm">Bib code {{ passCode }}</p>
        <a v-if="passImage" :href="passImage" download="sportstracker-bib.png" class="inline-block font-semibold underline">Download QR for printing</a>
        <div v-if="manage" class="flex flex-wrap gap-3">
          <button type="button" :disabled="busy || !board?.enabled" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm" @click="family('issue')">Create or replace family link</button>
          <button type="button" :disabled="busy || !board?.enabled" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm" @click="family('progress')">Replace link and include season history</button>
          <button type="button" :disabled="busy" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm" @click="family('revoke')">Revoke family link</button>
        </div>
        <label v-if="passLink" class="block text-sm font-semibold">Private family link
          <input readonly :value="passLink" class="mt-1 block w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2" @focus="($event.target as HTMLInputElement).select()">
        </label>
        <p v-if="familyExpiry" class="text-sm text-[var(--muted)]">Expires {{ familyExpiry }}.</p>
      </UiPanel>
    </template>
  </div>
</template>
