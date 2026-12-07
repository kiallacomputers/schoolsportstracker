<script setup lang="ts">
import { crossCountryTeams, exportMeetCsv, highJumpCountback, readTimingCsv } from '~/utils/meetOperations'
import { formatPerformance } from '~/utils/resultPerformance'

type Entry = { id: string; house_id: string | null; team_name: string | null }
type Result = { id: string; entry_id: string; status: string; performance_value: number | null; placing_position: number | null; points: number; published_at: string | null }
type Change = { entry_id: string; before_value: number; after_value: number; before_place: number; after_place: number; before_points: number; after_points: number }
type Preview = { version: string; changes: Change[] }
type History = { actor: string; reason: string; changes: Change[]; created_at: string }

const props = defineProps<{
  round: string; roundName: string; event: string; measurement: string; stage: string; sport: string; teamEvent: boolean
  results: Result[]; entries: Entry[]; entryName: (id: string) => string; houseName: (id: string) => string
  manage: boolean
}>()
const emit = defineEmits<{ changed: [] }>()
const db = useSupabaseClient()
const tab = ref('qualifiers')
const busy = ref(false)
const error = ref('')
const message = ref('')
const limit = ref(3)
const reserveCount = ref(2)
const standard = ref<number>()
const timingRows = ref<ReturnType<typeof readTimingCsv>>([])
const selectedResult = ref('')
const performance = ref<number>()
const reason = ref('')
const preview = ref<Preview>()
const history = ref<History[]>([])
const loadedHistory = ref(false)
let correctionEdit = 0
const runners = ref(4)
const jumpInputs = ref<Record<string,string>>({})
const timed = computed(() => ['time_ms','duration_ms'].includes(props.measurement))
const field = computed(() => ['distance_mm','height_mm'].includes(props.measurement))
const finalRound = computed(() => /^final$/i.test(props.roundName.trim()))
const published = computed(() => props.results.filter(result => result.published_at && result.status === 'valid' &&
  Number.isFinite(Number(result.performance_value)) && Number(result.performance_value) > 0)
  .sort((a,b)=>(a.placing_position??Infinity)-(b.placing_position??Infinity) || a.id.localeCompare(b.id)))
const navigation = computed(() => [
  { id:'qualifiers', label:'District qualifiers' },
  ...(props.manage && timed.value && props.stage==='active' && !props.results.some(r=>r.published_at) ? [{id:'timing',label:'Timing CSV'}] : []),
  ...(props.manage && published.value.length ? [{id:'corrections',label:'Corrections'}] : []),
  {id:'sport',label:'Sport scoring'},
])
watch(navigation, options => { if (!options.some(option=>option.id===tab.value)) tab.value=options[0]!.id })
watch([selectedResult,performance], () => { correctionEdit++; preview.value = undefined })

const qualifying = computed(() => {
  if (!finalRound.value || !Number.isInteger(limit.value) || limit.value<1 || limit.value>200 ||
    !Number.isInteger(reserveCount.value) || reserveCount.value<0 || reserveCount.value>100) return []
  const entered = Number(standard.value)
  const threshold = entered > 0 ? Math.round(entered * (timed.value || field.value ? 1000 : 1)) : null
  const eligible = published.value.filter(row => row.placing_position &&
    (threshold === null || (timed.value ? Number(row.performance_value)<=threshold : Number(row.performance_value)>=threshold)))
  const last = eligible[limit.value-1]?.placing_position
  const count = last == null ? eligible.length : eligible.filter(row=>Number(row.placing_position)<=last).length
  const end = eligible[Math.min(eligible.length,count+reserveCount.value)-1]?.placing_position
  return eligible.filter((row,index)=>index<count||reserveCount.value>0&&end!=null&&Number(row.placing_position)<=end)
    .map((row,index)=>({...row,selection:index<count?'Qualifier':'Reserve'}))
})
const included = ref<Record<string,boolean>>({})
watch(qualifying, () => { included.value = {} })
const teamScores = computed(() => {
  const count = Number(runners.value)
  if (!Number.isInteger(count)||count<1||count>30) return []
  return crossCountryTeams(published.value.flatMap(row=>{
    const entry=props.entries.find(item=>item.id===row.entry_id)
    return entry?.house_id && row.placing_position ? [{team:props.houseName(entry.house_id),place:row.placing_position}] : []
  }),count)
})
const jump = computed(() => props.event.trim().toLowerCase().startsWith('high jump'))
const crossCountry = computed(() => /cross.country/i.test(props.sport || props.event))
const jumpReview = computed(() => {
  const reviewed: { name: string; best: number; missesAtBest: number; missesThroughBest: number }[] = []
  const errors: string[] = []
  for (const entry of props.entries) {
    const input=jumpInputs.value[entry.id]?.trim()
    if (!input) continue
    try { reviewed.push({name:props.entryName(entry.id),...highJumpCountback(input)}) }
    catch (failure) { errors.push(props.entryName(entry.id)+': '+(failure as Error).message) }
  }
  reviewed.sort((a,b)=>b.best-a.best||a.missesAtBest-b.missesAtBest||a.missesThroughBest-b.missesThroughBest)
  return { reviewed, errors }
})

async function act(work:()=>Promise<void>) {
  if (busy.value) return
  busy.value=true
  error.value=''
  message.value=''
  try { await work() } catch (failure) { error.value=(failure as Error)?.message || 'The request failed.' }
  finally { busy.value=false }
}
async function chooseTiming(event: Event) {
  const file=(event.target as HTMLInputElement).files?.[0]
  if (!file) return
  await act(async ()=>{
    timingRows.value=[]
    if (file.size>200000) throw new Error('Choose a timing CSV under 200 KB.')
    const rows=readTimingCsv(await file.text())
    const known=new Set(props.entries.map(row=>row.id))
    const existing=new Set(props.results.map(row=>row.entry_id))
    const problems=rows.filter(row=>!known.has(row.entry_id)||existing.has(row.entry_id))
    if (problems.length) throw new Error(problems.length+' timing rows are unmatched or already have a result. Check the current round template.')
    timingRows.value=rows
  })
}
const saveTimes = () => act(async ()=>{
  const {data,error:failure}=await db.rpc('import_meet_times',{p_round:props.round,p_rows:timingRows.value})
  if (failure) throw failure
  timingRows.value=[]
  message.value=data+' draft times imported. Review and publish them in Event Day.'
  emit('changed')
})
const loadHistory = () => act(async ()=>{
  const {data,error:failure}=await db.rpc('meet_result_correction',{p_round:props.round})
  if (failure) throw failure
  history.value=(data??[]) as History[]
  loadedHistory.value=true
})
async function correct(apply=false) {
  if (apply && !preview.value?.version) return
  const version=correctionEdit
  await act(async ()=>{
    const score=Number(performance.value)
    if (!selectedResult.value || !Number.isFinite(score)||score<=0) throw new Error('Choose a result and enter a positive performance.')
    const {data,error:failure}=await db.rpc('meet_result_correction',{
      p_round:props.round,p_result:selectedResult.value,p_value:Math.round(score*(timed.value||field.value?1000:1)),
      ...(apply?{p_reason:reason.value.trim(),p_version:preview.value?.version}:{}),
    })
    if (failure) throw failure
    if (!apply) { if (version===correctionEdit) preview.value=data as Preview; return }
    preview.value=undefined
    reason.value=''
    loadedHistory.value=false
    message.value='Correction applied. Placings and house points refreshed.'
    emit('changed')
  })
}

const format = (value: number) => formatPerformance(props.measurement,value)
function saveQualifiers() {
  exportMeetCsv('district-qualifiers.csv',[
    ['event','round','competitor','place','performance','selection'],
    ...qualifying.value.filter(row=>included.value[row.id]!==false).map(row=>[props.event,props.roundName,props.entryName(row.entry_id),row.placing_position,format(row.performance_value!),row.selection]),
  ])
}
function timingTemplate() {
  const existing=new Set(props.results.map(row=>row.entry_id))
  exportMeetCsv('timing-import-template.csv',[['entry_id','time_ms'],...props.entries.filter(row=>!existing.has(row.id)).map(row=>[row.id,''])])
}
const fieldClass='rounded-lg border border-[var(--border)] bg-[var(--surface)] px-3 py-2 text-sm'
const buttonClass='min-h-11 rounded-lg border border-[var(--border)] px-3 py-2 text-sm font-semibold disabled:opacity-50'
</script>

<template>
  <UiPanel class="space-y-4">
    <h2 class="text-lg font-bold">Meet operations</h2>
    <nav class="flex flex-wrap gap-2" aria-label="Meet operations">
      <button v-for="tool in navigation" :key="tool.id" type="button" :aria-pressed="tab===tool.id" :class="[buttonClass,tab===tool.id?'bg-[var(--panel)]':'']" @click="tab=tool.id; error=''; message=''">{{ tool.label }}</button>
    </nav>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <p v-if="message" role="status" class="text-sm text-[var(--muted)]">{{ message }}</p>

    <div v-if="tab==='qualifiers'" class="space-y-3">
      <p v-if="!finalRound" class="text-sm">Select a Final round with published results to review qualifiers.</p>
      <template v-else>
        <div class="flex flex-wrap gap-3">
          <label class="grid gap-1 text-sm">Places <input v-model.number="limit" type="number" min="1" max="200" :class="fieldClass"></label>
          <label class="grid gap-1 text-sm">Reserves <input v-model.number="reserveCount" type="number" min="0" max="100" :class="fieldClass"></label>
          <label class="grid gap-1 text-sm">Optional standard {{ timed ? '(seconds)' : field ? '(metres)' : '' }} <input v-model.number="standard" type="number" min="0" step="0.001" :class="fieldClass"></label>
        </div>
        <p class="text-sm text-[var(--muted)]">Tied places at the cutoff are included for review. Untick anyone who should be excluded from this export.</p>
        <ul v-if="qualifying.length" class="max-h-64 divide-y divide-[var(--border)] overflow-y-auto">
          <li v-for="row in qualifying" :key="row.id" class="py-2 text-sm">
            <label class="flex items-center gap-2"><input type="checkbox" :checked="included[row.id]!==false" @change="included[row.id]=($event.target as HTMLInputElement).checked">
              {{ row.selection }} Â· {{ row.placing_position }}. {{ entryName(row.entry_id) }} Â· {{ format(row.performance_value!) }}</label>
          </li>
        </ul>
        <p v-else class="text-sm">No published performances match these settings.</p>
        <button type="button" :class="buttonClass" :disabled="!qualifying.some(row=>included[row.id]!==false)" @click="saveQualifiers">Export reviewed qualifiers</button>
        <DistrictNominationTracker v-if="manage" :round="round" :shortlist="qualifying.filter(row => included[row.id] !== false)" :entry-name="entryName" />
      </template>
    </div>

    <div v-else-if="tab==='timing'" class="space-y-3">
      <p class="text-sm">Use a standard timed round. Match the timing file to the entry IDs from this round. Imported times remain drafts.</p>
      <button type="button" :class="buttonClass" @click="timingTemplate">Download timing template</button>
      <label class="block text-sm">Timing CSV <input type="file" accept=".csv,text/csv" :disabled="busy" class="block py-2" @change="chooseTiming"></label>
      <ul v-if="timingRows.length" class="max-h-52 divide-y divide-[var(--border)] overflow-y-auto">
        <li v-for="row in timingRows" :key="row.entry_id" class="py-1 text-sm">{{ entryName(row.entry_id) }} Â· {{ format(row.time_ms) }}</li>
      </ul>
      <button v-if="timingRows.length" type="button" :class="buttonClass" :disabled="busy" @click="saveTimes">Import {{ timingRows.length }} draft times</button>
    </div>

    <div v-else-if="tab==='corrections'" class="space-y-3">
      <div class="flex flex-wrap gap-3">
        <label class="grid gap-1 text-sm">Published result
          <select v-model="selectedResult" :disabled="busy" :class="fieldClass"><option value="">Select a result</option><option v-for="row in published" :key="row.id" :value="row.id">{{ entryName(row.entry_id) }} Â· {{ format(row.performance_value!) }}</option></select>
        </label>
        <label class="grid gap-1 text-sm">Corrected performance {{ timed ? '(seconds)' : field ? '(metres)' : '' }}
          <input v-model.number="performance" :disabled="busy" type="number" min="0.001" step="0.001" :class="fieldClass">
        </label>
      </div>
      <button type="button" :class="buttonClass" :disabled="busy" @click="correct()">Preview correction</button>
      <div v-if="preview" class="space-y-3 rounded-lg border border-[var(--border)] p-3">
        <p class="text-sm">Review the affected placings and points before applying. Results linked to records require separate review.</p>
        <ul class="space-y-1 text-sm">
          <li v-for="change in preview.changes" :key="change.entry_id">
            {{ entryName(change.entry_id) }} Â· {{ format(change.before_value) }} to {{ format(change.after_value) }} Â· place {{ change.before_place }} to {{ change.after_place }} Â· {{ change.before_points }} to {{ change.after_points }} points
          </li>
        </ul>
        <label class="grid gap-1 text-sm">Reason <textarea v-model="reason" maxlength="500" :class="fieldClass" /></label>
        <button type="button" :class="buttonClass" :disabled="busy||reason.trim().length<8" @click="correct(true)">Apply correction</button>
      </div>
      <button type="button" :class="buttonClass" :disabled="busy" @click="loadHistory">Load correction history</button>
      <ul v-if="history.length" class="space-y-2 text-sm"><li v-for="item in history" :key="item.created_at">{{ new Date(item.created_at).toLocaleString() }} Â· {{ item.actor }} ? {{ item.reason }} Â· {{ item.changes.length }} affected results</li></ul>
      <p v-else-if="loadedHistory" class="text-sm">No corrections have been recorded.</p>
    </div>

    <div v-else class="space-y-3">
      <template v-if="jump">
        <p class="text-sm">Preview High Jump countback. Enter one height and its attempts per line, such as 1.30,XO. Use O for clearance, X for a miss and - for a pass. Tied records after countback require referee review.</p>
        <label v-for="entry in entries" :key="entry.id" class="grid gap-1 text-sm">{{ entryName(entry.id) }}
          <textarea v-model="jumpInputs[entry.id]" rows="2" placeholder="1.30,XO" :class="fieldClass" />
        </label>
        <ul class="space-y-1 text-sm"><li v-for="(row,index) in jumpReview.reviewed" :key="index">{{ row.name }} Â· {{ row.best || 'No clearance' }}{{ row.best ? ' m' : '' }} Â· {{ row.missesAtBest }} misses at best height Â· {{ row.missesThroughBest }} through best height</li></ul>
        <p v-for="failure in jumpReview.errors" :key="failure" role="alert" class="text-sm text-red-600">{{ failure }}</p>
      </template>
      <template v-else-if="crossCountry">
        <label class="block text-sm">Scoring runners per house <input v-model.number="runners" type="number" min="1" max="30" :class="fieldClass"></label>
        <p class="text-sm">Preview by published finish places. The lowest total leads. Incomplete teams and tied totals need review.</p>
        <ul class="space-y-1 text-sm"><li v-for="row in teamScores" :key="row.name">{{ row.name }} Â· {{ row.total ?? 'Incomplete team' }}<template v-if="row.places.length"> Â· {{ row.places.join(', ') }}</template></li></ul>
      </template>
      <template v-else-if="teamEvent">
        <p class="text-sm">Published team-event points already include the competitionâ€™s team multiplier.</p>
        <ul class="space-y-1 text-sm"><li v-for="row in published" :key="row.id">{{ entryName(row.entry_id) }} Â· {{ row.points }} points</li></ul>
      </template>
      <p v-else class="text-sm">Select a High Jump, cross-country or team event for sport-specific scoring.</p>
    </div>
  </UiPanel>
</template>
