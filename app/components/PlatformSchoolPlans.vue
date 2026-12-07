<script setup lang="ts">
type Plan = 'core' | 'plus' | 'district'
type Assignment = { school_id:string; name:string; code:string|null; active:boolean; plan:Plan; complimentary:boolean; expires_on:string|null; updated_at:string|null; effective_plan:Plan; expired:boolean }

const db = useSupabaseClient()
const schools = ref<Assignment[]>([])
const schoolId = ref('')
const draft = reactive<{ plan: Plan; complimentary: boolean; expiry: string }>({ plan:'core', complimentary:false, expiry:'' })
const current = computed(() => schools.value.find(school => school.school_id === schoolId.value))
const busy = ref(false)
const error = ref('')
const notice = ref('')
const labels: Record<Plan, string> = { core:'School Core', plus:'School Plus', district:'District' }
const input = 'mt-1 block w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2.5 text-sm'

function select(id: string) {
  schoolId.value = id
  draft.plan = current.value?.plan ?? 'core'
  draft.complimentary = current.value?.complimentary ?? false
  draft.expiry = current.value?.expires_on ?? ''
  notice.value = ''
  error.value = ''
}

async function load() {
  busy.value = true
  error.value = ''
  try {
    const {data,error:failure} = await db.rpc('platform_school_plans')
    if (failure) throw failure
    schools.value = (data ?? []) as Assignment[]
  } catch (failure) {
    error.value = (failure as {message?:string}).message ?? 'Unable to load school plans.'
  } finally { busy.value = false }
}

async function save() {
  if (!current.value?.active || busy.value) return
  busy.value = true
  error.value = ''
  notice.value = ''
  try {
    const {data,error:failure} = await db.rpc('platform_school_plans', {
      p_school:schoolId.value, p_plan:draft.plan, p_complimentary:draft.complimentary, p_expires_on:draft.expiry||null,
    })
    if (failure) throw failure
    const saved = (data as Assignment[])[0]
    if (!saved) throw new Error('The school plan could not be loaded after saving.')
    schools.value = schools.value.map(school => school.school_id === saved.school_id ? saved : school)
    select(saved.school_id)
    notice.value = saved.name + ' has been assigned ' + labels[saved.plan] + (saved.complimentary ? ' with complimentary access.' : '.')
  } catch (failure) {
    error.value = (failure as {message?:string}).message ?? 'Unable to save the school plan.'
  } finally { busy.value = false }
}

onMounted(load)
</script>

<template>
  <UiPanel class="space-y-4">
    <h2 class="text-lg font-bold">School plans</h2>
    <p class="text-sm text-[var(--muted)]">Assign a plan to a school and record complimentary access. Set an end date if the assignment is temporary.</p>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <p v-if="notice" role="status" class="text-sm text-green-700">{{ notice }}</p>
    <p v-if="busy && !schools.length" role="status" class="text-sm">Loading school plans</p>
    <ul v-if="schools.length" class="divide-y divide-[var(--border)]">
      <li v-for="school in schools" :key="school.school_id" class="flex flex-wrap items-center justify-between gap-3 py-3 text-sm">
        <div>
          <p class="font-semibold">{{ school.name }}</p>
          <p>{{ labels[school.effective_plan] }}<template v-if="school.expired"> · Assignment expired</template><template v-else-if="school.complimentary"> · Complimentary</template><template v-if="!school.active"> · Deactivated</template></p>
        </div>
        <button type="button" :disabled="busy || !school.active" class="rounded-lg border border-[var(--border)] px-3 py-2 font-semibold disabled:opacity-50" @click="select(school.school_id)">Edit plan</button>
      </li>
    </ul>
    <form v-if="current" class="grid max-w-xl gap-4 rounded-xl border border-[var(--border)] p-4 sm:grid-cols-2" @submit.prevent="save">
      <h3 class="font-bold sm:col-span-2">{{ current.name }}</h3>
      <label class="text-sm font-semibold">School plan
        <select v-model="draft.plan" :class="input">
          <option v-for="(name,id) in labels" :key="id" :value="id">{{ name }}</option>
        </select>
      </label>
      <label class="text-sm font-semibold">Expiry date (optional)
        <input v-model="draft.expiry" :class="input" type="date">
      </label>
      <label class="flex items-center gap-2 text-sm font-semibold sm:col-span-2">
        <input v-model="draft.complimentary" type="checkbox"> Complimentary access
      </label>
      <div class="flex gap-2 sm:col-span-2">
        <button :disabled="busy" class="rounded-lg bg-blue-700 px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">Save plan</button>
        <button type="button" :disabled="busy" class="rounded-lg border border-[var(--border)] px-4 py-2 text-sm font-semibold" @click="select('')">Close</button>
      </div>
    </form>
  </UiPanel>
</template>
