<script setup lang="ts">
type Candidate = { entry_id: string; selection: string }
type Nomination = { entry: string; seat: 'qualifier' | 'reserve' | 'replaced'; response: string; place: number }
type List = { deadline: string | null; rows: Nomination[] }
const props = defineProps<{ round: string; shortlist: Candidate[]; entryName: (id: string) => string }>()
const db = useSupabaseClient()
const list = ref<List>()
const deadline = ref('')
const busy = ref(false)
const error = ref('')
const responses = ['pending','invited','consented','declined','withdrawn','submitted']
const nextReserve = computed(() => list.value?.rows.find(row => row.seat === 'reserve' && !['declined','withdrawn'].includes(row.response)))
const vacancy = computed(() => list.value?.rows.some(row => row.seat === 'qualifier' && ['declined','withdrawn'].includes(row.response)))
const newEntries = computed(() => props.shortlist.filter(row => !list.value?.rows.some(saved => saved.entry === row.entry_id)))
async function change(action = 'view', fields: Record<string, unknown> = {}) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    const { data, error: failure } = await db.rpc('district_nominations', { p_round: props.round, p_action: action, ...fields })
    if (failure) throw failure
    list.value = data as List
    deadline.value = list.value.deadline ?? ''
  } catch (failure) {
    error.value = (failure as {message?: string}).message ?? 'Unable to update district nominations.'
  } finally { busy.value = false }
}
function add() {
  return change('add', { p_entries: newEntries.value.map(row => ({ entry_id: row.entry_id, seat: row.selection.toLowerCase() })) })
}
const button = 'rounded-lg border border-[var(--border)] px-3 py-2 text-sm font-semibold disabled:opacity-50'
</script>

<template>
  <details class="space-y-3 rounded-lg border border-[var(--border)] p-3" @toggle="!list && ($event.target as HTMLDetailsElement).open && change()">
    <summary class="cursor-pointer font-semibold">District nomination tracker</summary>
    <p class="text-sm text-[var(--muted)]">Save the reviewed shortlist, contact families through your school, and record each response here.</p>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <button v-if="!list" type="button" :class="button" :disabled="busy" @click="change()">{{ busy ? 'Loading nominations' : 'Load nominations' }}</button>
    <template v-else>
      <form class="flex flex-wrap items-end gap-2" @submit.prevent="change('deadline', { p_deadline: deadline || null })">
        <label class="grid gap-1 text-sm">District deadline <input v-model="deadline" type="date" :class="button"></label>
        <button :class="button" :disabled="busy">Save deadline</button>
        <button type="button" :class="button" :disabled="busy || !newEntries.length" @click="add">Add {{ newEntries.length }} reviewed entries</button>
      </form>
      <p v-if="!list.rows.length" class="text-sm">No entries are being tracked for this final.</p>
      <ul v-else class="divide-y divide-[var(--border)]">
        <li v-for="row in list.rows" :key="row.entry" class="flex flex-wrap items-center justify-between gap-2 py-2 text-sm">
          <span><strong>{{ entryName(row.entry) }}</strong> · <span class="capitalize">{{ row.seat }}</span> · Place {{ row.place }}</span>
          <span v-if="row.seat === 'replaced'" class="capitalize">{{ row.response }}</span>
          <select v-else :key="row.response + ':' + error" :value="row.response" :disabled="busy" :class="button"
            :aria-label="'Response for ' + entryName(row.entry)" @change="change('respond', { p_entry: row.entry, p_response: ($event.target as HTMLSelectElement).value })">
            <option v-for="response in responses" :key="response" :value="response"
              :disabled="response === 'submitted' && (row.seat !== 'qualifier' || !['consented','submitted'].includes(row.response))">{{ response[0]?.toUpperCase() + response.slice(1) }}</option>
          </select>
        </li>
      </ul>
      <button v-if="vacancy && nextReserve" type="button" :class="button" :disabled="busy" @click="change('promote', { p_entry: nextReserve.entry })">
        Promote {{ entryName(nextReserve.entry) }} and review consent
      </button>
    </template>
  </details>
</template>
