<script setup lang="ts">
definePageMeta({ layout: 'workspace' })
const db = useSupabaseClient()
const { schoolId, schoolRole, platformAdmin } = useSchool()
const allowed = computed(() => platformAdmin.value || schoolRole.value === 'school_admin')
const sourceYear = ref(new Date().getFullYear())
const destinationYear = computed(() => sourceYear.value + 1)
const validYear = computed(() => Number.isInteger(sourceYear.value) && sourceYear.value >= 2000 && sourceYear.value < 2200)
const preview = ref<{ promoted: number; graduated: number; skipped: number; existing: number } | null>(null)
const busy = ref(false)
const running = ref(false)
const confirmation = ref('')
const error = ref('')
const notice = ref('')
const canRun = computed(() => allowed.value && schoolId.value && validYear.value && !busy.value && !running.value &&
  preview.value && !preview.value.existing && preview.value.promoted + preview.value.graduated > 0 &&
  confirmation.value.trim() === String(destinationYear.value))

let revision = 0
async function load() {
  const request = ++revision
  const school = schoolId.value
  const year = sourceYear.value
  preview.value = null
  confirmation.value = ''
  busy.value = false
  error.value = ''
  if (!school || !allowed.value || !validYear.value) return
  busy.value = true
  try {
    const [students, destination] = await Promise.all([
      loadPreviewRows(school, year),
      db.from('student_enrolments').select('id', { count: 'exact', head: true }).eq('school_id', school).eq('school_year', year + 1)
    ])
    if (destination.error) throw destination.error
    if (request !== revision) return
    const levels = students.filter(row => row.students?.is_active).map(row => (row.year_level ?? '').trim().replace(/^Year\s+/i, ''))
    preview.value = {
      promoted: levels.filter(level => /^(7|8|9|10|11)$/.test(level)).length,
      graduated: levels.filter(level => level === '12').length,
      skipped: students.length - levels.filter(level => /^(7|8|9|10|11|12)$/.test(level)).length,
      existing: destination.count ?? 0
    }
  } catch (cause: any) {
    if (request === revision) error.value = cause.message || 'Unable to preview rollover'
  } finally {
    if (request === revision) busy.value = false
  }
}

async function loadPreviewRows(school: string, year: number) {
  const rows: { year_level: string | null; students: { is_active: boolean } | null }[] = []
  const pageSize = 500
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await db.from('student_enrolments').select('year_level,students(is_active)')
      .eq('school_id', school).eq('school_year', year).order('id').range(offset, offset + pageSize - 1)
    if (error) throw error
    rows.push(...(data ?? []) as unknown as typeof rows)
    if (!data || data.length < pageSize) return rows
  }
}

watch([schoolId, allowed, sourceYear], () => { notice.value = ''; void load() }, { immediate: true })

async function rollover() {
  if (!canRun.value) return
  const school = schoolId.value
  const year = sourceYear.value
  running.value = true
  error.value = ''
  try {
    const { data, error: rolloverError } = await db.rpc('school_rollover_students', { p_school: school, p_from_year: year })
    if (rolloverError) throw rolloverError
    const result = data?.[0]
    if (schoolId.value !== school || sourceYear.value !== year) return
    await load()
    notice.value = `Rollover to ${year + 1} complete. ${result?.promoted_count ?? 0} promoted and ${result?.graduated_count ?? 0} graduated.`
  } catch (cause: any) {
    if (schoolId.value === school) error.value = cause.message || 'Unable to run rollover'
  } finally {
    running.value = false
  }
}
</script>

<template>
<div class="space-y-6">
  <UiPageHeader title="Year Rollover" />
  <UiPanel class="space-y-5">
    <p v-if="!allowed">Year Rollover is available to School Administrators and Platform Admins.</p>
    <template v-else>
      <label class="block text-sm font-semibold">Source school year
        <input v-model.number="sourceYear" type="number" min="2000" max="2199" :disabled="running" class="ml-2 w-28 rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2" />
      </label>
      <p v-if="!validYear" role="alert">Enter a source year between 2000 and 2199.</p>
      <p v-if="busy" role="status">Loading rollover preview…</p>
      <p v-if="error" role="alert" class="text-red-600">{{ error }}</p>
      <p v-if="notice" role="status" class="text-green-600">{{ notice }}</p>
      <template v-if="preview">
        <h2 class="text-lg font-semibold">{{ sourceYear }} to {{ destinationYear }} preview</h2>
        <dl class="grid gap-3 sm:grid-cols-3">
          <div v-for="[label, count] in [['Promoted', preview.promoted], ['Graduated', preview.graduated], ['Skipped', preview.skipped]]" :key="label" class="rounded-lg border border-[var(--border)] p-3">
            <dt>{{ label }}</dt><dd class="text-xl font-bold">{{ count }}</dd>
          </div>
        </dl>
        <p v-if="preview.existing" role="status">Rollover is blocked because {{ destinationYear }} already has student enrolments.</p>
        <p v-else-if="!preview.promoted && !preview.graduated">There are no active Year 7 to 12 students to roll over.</p>
        <form v-else class="space-y-3" @submit.prevent="rollover">
          <p class="text-sm">Years 7 to 11 move up one year and keep their house. Year 12 students become inactive. Prior enrolments are retained.</p>
          <label class="block text-sm font-semibold">Type {{ destinationYear }} to confirm
            <input v-model="confirmation" autocomplete="off" inputmode="numeric" :disabled="running" class="ml-2 w-28 rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2" />
          </label>
          <button :disabled="!canRun" class="rounded-lg bg-blue-600 px-4 py-2 font-semibold text-white disabled:opacity-50">{{ running ? 'Running…' : 'Run rollover' }}</button>
        </form>
      </template>
    </template>
  </UiPanel>
</div>
</template>
