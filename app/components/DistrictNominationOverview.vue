<script setup lang="ts">
type NominationSummary = { id: string; round: string; event: string; deadline: string | null; qualifiers: number; reserves: number; awaiting: number; vacancies: number; submitted: number }
const props = defineProps<{ competition: string }>()
const emit = defineEmits<{ select: [event: string, round: string] }>()
const db = useSupabaseClient()
const rows = ref<NominationSummary[]>([])
const busy = ref(false)
const error = ref('')
async function load() {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    const { data, error: failure } = await db.rpc('district_nomination_summary', { p_competition: props.competition })
    if (failure) throw failure
    rows.value = (data ?? []) as NominationSummary[]
  } catch (failure) {
    error.value = (failure as {message?:string}).message ?? 'Could not load nominations.'
  } finally { busy.value = false }
}
</script>

<template>
  <details class="space-y-3 rounded-xl border border-[var(--border)] p-4" @toggle="($event.target as HTMLDetailsElement).open && load()">
    <summary class="cursor-pointer font-semibold">District nomination overview</summary>
    <p v-if="busy" role="status" class="text-sm">Loading nominations</p>
    <p v-else-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <p v-else-if="!rows.length" class="text-sm text-[var(--muted)]">Open a published final and add the reviewed qualifiers and reserves to its nomination tracker.</p>
    <ul v-else class="divide-y divide-[var(--border)]">
      <li v-for="row in rows" :key="row.round" class="flex flex-wrap items-center justify-between gap-2 py-2 text-sm">
        <span><strong>{{ row.event }}</strong><br>{{ row.submitted }}/{{ row.qualifiers }} submitted · {{ row.awaiting }} awaiting response · {{ row.vacancies }} vacancies · {{ row.reserves }} reserves <template v-if="row.deadline">· Due {{ row.deadline }}</template></span>
        <button type="button" class="text-blue-600 underline" @click="emit('select',row.id,row.round)">Open final</button>
      </li>
    </ul>
    <button type="button" class="text-sm text-blue-600 underline disabled:opacity-50" :disabled="busy" @click="load()">Refresh overview</button>
  </details>
</template>
