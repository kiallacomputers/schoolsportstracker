<script setup lang="ts">
const props = defineProps<{ student: string }>()
const db = useSupabaseClient()
const records = ref<ComponentProps['records']>()
type ComponentProps = InstanceType<typeof StudentSeasonProgress>['$props']
import StudentSeasonProgress from '~/components/StudentSeasonProgress.vue'
const loading = ref(false)
const error = ref('')
async function load() {
  if (loading.value || records.value) return
  loading.value = true
  error.value = ''
  try {
    const { data, error: failure } = await db.rpc('school_student_progress', { p_student: props.student })
    if (failure || !Array.isArray(data)) throw failure ?? new Error('Student progress is unavailable.')
    records.value = data
  } catch (failure) {
    error.value = (failure as {message?: string}).message ?? 'Could not load progress.'
  } finally { loading.value = false }
}
</script>

<template>
  <details class="space-y-3 rounded-lg border border-[var(--border)] p-3" @toggle="($event.target as HTMLDetailsElement).open && load()">
    <summary class="cursor-pointer font-semibold">Season progress</summary>
    <p v-if="loading" role="status">Loading published results</p>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <StudentSeasonProgress v-if="records" :records="records" />
  </details>
</template>
