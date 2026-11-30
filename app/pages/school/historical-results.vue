<script setup lang="ts">
import { parseHistoricalResultsCsv, type HistoricalResult } from '~/utils/historicalResultsCsv'

definePageMeta({ layout: 'workspace' })
const db = useSupabaseClient()
const { schoolId, schoolRole, schoolOptions } = useSchool()
const canManage = computed(() => ['school_admin', 'platform_admin'].includes(schoolRole.value))
const schoolName = computed(() => schoolOptions.value.find(school => school.id === schoolId.value)?.name)
const archive = ref<{ source_competition_id: string; name: string }[]>([])
const pending = ref<(ReturnType<typeof parseHistoricalResultsCsv>[number] & { name: string })[]>([])
const results = ref<HistoricalResult[]>([])
const file = ref<HTMLInputElement>()
const selected = ref('')
const eventFilter = ref('')
const page = ref(1)
const busy = ref(false)
const error = ref('')
const notice = ref('')
const table = 'historical_competition_results'
const pageSize = 50
const events = computed(() => [...new Set(results.value.map(row => row.event_label))])
const filtered = computed(() => results.value.filter(row => !eventFilter.value || row.event_label === eventFilter.value))
const visible = computed(() => filtered.value.slice((page.value - 1) * pageSize, page.value * pageSize))

async function loadArchive(school: string) {
  const { data, error: failure } = await db.from(table).select('source_competition_id,name')
    .eq('school_id', school).order('imported_at', { ascending: false })
  if (school !== schoolId.value) return
  if (failure) error.value = failure.message
  else archive.value = data ?? []
}
async function chooseFile(event: Event) {
  const chosen = (event.target as HTMLInputElement).files?.[0]
  pending.value = []
  error.value = ''
  notice.value = ''
  if (!chosen) return
  const school = schoolId.value
  busy.value = true
  try {
    if (chosen.size > 4000000) throw new Error('Choose a CSV under 4 MB.')
    const groups = parseHistoricalResultsCsv(await chosen.text())
    if (school === schoolId.value) pending.value = groups.map(group => ({ ...group, name: `Competition ${group.source_competition_id}` }))
  } catch (failure) {
    if (school === schoolId.value) error.value = (failure as Error).message
  } finally {
    busy.value = false
  }
}
async function importResults() {
  const school = schoolId.value
  if (!school || !canManage.value || busy.value || !pending.value.length) return
  busy.value = true
  error.value = ''
  notice.value = ''
  const batch = pending.value.map(group => ({ ...group, school_id: school, name: group.name.trim() }))
  try {
    const { error: failure } = await db.from(table).insert(batch)
    if (school !== schoolId.value) return
    if (failure) {
      error.value = failure.code === '23505' ? 'A competition in this file is already in the archive. No rows from this file were added.' : failure.message
      return
    }
    notice.value = `Imported ${batch.reduce((sum, group) => sum + group.results.length, 0)} results across ${batch.length} competition(s).`
    pending.value = []
    if (file.value) file.value.value = ''
    await loadArchive(school)
    if (school === schoolId.value) selected.value = batch[0]!.source_competition_id
  } finally {
    busy.value = false
  }
}
watch([schoolId, canManage], ([school, allowed]) => {
  archive.value = []
  pending.value = []
  selected.value = ''
  results.value = []
  notice.value = ''
  error.value = ''
  if (file.value) file.value.value = ''
  if (school && allowed) void loadArchive(school)
}, { immediate: true })
watch(selected, async id => {
  results.value = []
  eventFilter.value = ''
  page.value = 1
  const school = schoolId.value
  if (!id || !school) return
  const { data, error: failure } = await db.from(table).select('results')
    .eq('school_id', school).eq('source_competition_id', id).single()
  if (school !== schoolId.value || id !== selected.value) return
  if (failure) error.value = failure.message
  else results.value = data.results
})
watch(eventFilter, () => { page.value = 1 })
</script>

<template>
  <div class="space-y-5">
    <UiPageHeader title="Historical Results" description="Import and view final results from previous competitions." />
    <p v-if="!canManage">School Admin access is required.</p>
    <template v-else>
      <p>Import destination: <strong>{{ schoolName }}</strong></p>
      <p class="text-sm text-[var(--muted)]">Use the historical competition CSV. The archive preserves original results and points.</p>
      <label class="block">
        Choose historical results CSV
        <input ref="file" type="file" accept=".csv,text/csv" :disabled="busy" @change="chooseFile">
      </label>
      <form v-if="pending.length" class="space-y-3" @submit.prevent="importResults">
        <label v-for="group in pending" :key="group.source_competition_id" class="flex flex-wrap items-center gap-2">
          Competition {{ group.source_competition_id }} ({{ group.results.length }} rows)
          <input v-model="group.name" required maxlength="150" :disabled="busy" class="rounded border bg-transparent p-2">
        </label>
        <button type="submit" :disabled="busy" class="rounded bg-blue-600 px-4 py-2 text-white disabled:opacity-50">
          Import into {{ schoolName }}
        </button>
      </form>
      <p v-if="error" role="alert" class="text-red-600">{{ error }}</p>
      <p v-if="notice" role="status">{{ notice }}</p>
      <div class="flex flex-wrap gap-3">
        <label>Archived competition
          <select v-model="selected" class="rounded border bg-[var(--panel)] p-2">
            <option value="">Select competition</option>
            <option v-for="item in archive" :key="item.source_competition_id" :value="item.source_competition_id">{{ item.name }}</option>
          </select>
        </label>
        <label v-if="events.length">Event
          <select v-model="eventFilter" class="rounded border bg-[var(--panel)] p-2">
            <option value="">All events</option>
            <option v-for="event in events" :key="event">{{ event }}</option>
          </select>
        </label>
      </div>
      <div v-if="visible.length" class="overflow-x-auto">
        <table class="w-full text-left text-sm">
          <thead><tr><th v-for="heading in ['Event', 'Place', 'Name', 'Team', 'Result', 'Points']" :key="heading" class="p-2">{{ heading }}</th></tr></thead>
          <tbody>
            <tr v-for="row in visible" :key="row.source_sheet + ':' + row.source_row" class="border-t border-[var(--border)]">
              <td class="p-2">{{ row.event_label }}</td><td class="p-2">{{ row.place }}</td>
              <td class="p-2">{{ row.name }}</td><td class="p-2">{{ row.team }}</td>
              <td class="p-2">{{ row.result }}</td><td class="p-2">{{ row.points }}</td>
            </tr>
          </tbody>
        </table>
        <div class="flex items-center gap-3 py-2">
          <button type="button" :disabled="page === 1" class="rounded border px-3 py-1 disabled:opacity-50" @click="page--">Previous</button>
          <span>Page {{ page }} of {{ Math.ceil(filtered.length / pageSize) }}</span>
          <button type="button" :disabled="page * pageSize >= filtered.length" class="rounded border px-3 py-1 disabled:opacity-50" @click="page++">Next</button>
        </div>
      </div>
    </template>
  </div>
</template>
