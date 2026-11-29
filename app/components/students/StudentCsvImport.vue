<script setup lang="ts">
import { parseStudentCsv, studentCsvHeaders } from '~/utils/studentCsv'
import type { StudentCsvRow } from '~/utils/studentCsv'

const props = defineProps<{ schoolId: string; schoolYear: number; houses: string[]; studentNumbers: string[] }>()
const emit = defineEmits<{ close: []; imported: [count: number] }>()
const db = useSupabaseClient()
const preview = ref<StudentCsvRow[]>([])
const issues = ref<string[]>([])
const error = ref('')
const reading = ref(false)
const saving = ref(false)

async function readFile(event: Event) {
  const file = (event.target as HTMLInputElement).files?.[0]
  preview.value = []
  issues.value = []
  error.value = ''
  if (!file) return
  reading.value = true
  try {
    if (file.size > 2_000_000) throw new Error('Choose a CSV smaller than 2 MB.')
    const parsed = parseStudentCsv(await file.text(), props.houses)
    const existing = new Set(props.studentNumbers)
    preview.value = parsed.rows
    issues.value = [...parsed.errors, ...parsed.rows.filter(row => existing.has(row.student_number))
      .map(row => `Line ${row.line}: student number already exists in this school`)]
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'Unable to read CSV'
  } finally {
    reading.value = false
  }
}

async function importStudents() {
  if (reading.value || saving.value || !preview.value.length || issues.value.length) return
  error.value = ''
  saving.value = true
  try {
    const { data, error: importError } = await db.rpc('import_school_students', {
      p_school_id: props.schoolId,
      p_school_year: props.schoolYear,
      p_rows: preview.value
    })
    if (importError) {
      error.value = importError.message
      return
    }
    emit('imported', Number(data))
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'Unable to import students'
  } finally {
    saving.value = false
  }
}
const templateUrl = 'data:text/csv;charset=utf-8,' + encodeURIComponent(studentCsvHeaders.join(',') + '\r\n')
</script>

<template>
  <div class="fixed inset-0 z-50 grid place-items-center bg-black/60 p-4">
    <section role="dialog" aria-modal="true" aria-labelledby="student-csv-title" class="max-h-[90vh] w-full max-w-3xl space-y-4 overflow-y-auto rounded-2xl bg-[var(--surface)] p-6 text-[var(--ink)]">
      <h2 id="student-csv-title" class="text-xl font-bold">Import students for {{ schoolYear }}</h2>
      <p class="text-sm">Use the CSV template. Student number, given name, family name and year level are required. Enter dates as YYYY-MM-DD and use your school’s house names.</p>
      <a :href="templateUrl" download="student-import-template.csv" class="text-sm font-semibold text-blue-600 underline">Download CSV template</a>
      <label class="block text-sm font-semibold">
        Choose CSV file
        <input type="file" accept=".csv,text/csv" :disabled="reading || saving" class="mt-2 block w-full text-sm" @change="readFile" />
      </label>
      <p v-if="reading" role="status" class="text-sm">Reading CSV…</p>
      <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
      <div v-if="issues.length" role="alert" class="text-sm text-red-600">
        <p>{{ issues.length }} issues to correct before importing.</p>
        <ul class="list-disc pl-5"><li v-for="issue in issues.slice(0, 20)" :key="issue">{{ issue }}</li></ul>
        <p v-if="issues.length > 20">Showing the first 20 issues.</p>
      </div>
      <div v-if="preview.length" class="overflow-x-auto">
        <p class="mb-2 text-sm">{{ preview.length }} students in file<span v-if="preview.length > 10">, first 10 shown</span>.</p>
        <table class="w-full text-left text-sm">
          <thead><tr class="border-b border-[var(--border)]"><th>Number</th><th>Student</th><th>Year level</th><th>House</th></tr></thead>
          <tbody><tr v-for="row in preview.slice(0, 10)" :key="row.line" class="border-b border-[var(--border)]">
            <td class="py-2">{{ row.student_number }}</td><td>{{ row.given_name }} {{ row.family_name }}</td><td>{{ row.year_level }}</td><td>{{ row.house || 'Unassigned' }}</td>
          </tr></tbody>
        </table>
      </div>
      <div class="flex justify-end gap-3">
        <button type="button" :disabled="saving" class="rounded-lg border border-[var(--border)] px-4 py-2" @click="emit('close')">Cancel</button>
        <button type="button" :disabled="reading || saving || !preview.length || !!issues.length" class="rounded-lg bg-blue-600 px-4 py-2 text-white disabled:opacity-50" @click="importStudents">
          {{ saving ? 'Importing…' : 'Import students' }}
        </button>
      </div>
    </section>
  </div>
</template>
