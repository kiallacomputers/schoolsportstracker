<script setup lang="ts">
import { parseRecordCsv, parseRecordTime, recordCsvHeaders } from '~/utils/recordCsv'
definePageMeta({layout:'workspace'})
const db=useSupabaseClient()
const {schoolId}=useSchool()
const definitions=ref<any[]>([]),records=ref<any[]>([]),candidates=ref<any[]>([]),schoolEvents=ref<any[]>([])
const selectedDefinition=ref(''),ageGroup=ref(''),division=ref(''),holder=ref(''),value=ref(''),achieved=ref('')
const busy=ref(false),error=ref(''),notice=ref(''),confirm=ref(false),recordScope=ref('SR')
const importRows=ref<ReturnType<typeof parseRecordCsv>>([])
const importFile=ref<HTMLInputElement>()
const readingCsv=ref(false)
const recordConflict='school_id,event_definition_id,age_group,division,record_scope'

const definition=computed(()=>definitions.value.find(d=>d.id===selectedDefinition.value))
const availableDefinitions=computed(()=>definitions.value.filter(d=>schoolEvents.value.some(e=>e.event_definition_id===d.id)))
const availableAges=computed(()=>[...new Set(schoolEvents.value.filter(e=>e.event_definition_id===selectedDefinition.value).map(e=>e.age_group||''))].sort())
const availableDivisions=computed(()=>[...new Set(schoolEvents.value.filter(e=>e.event_definition_id===selectedDefinition.value&&(e.age_group||'')===ageGroup.value).map(e=>e.division||''))].sort())
function selectFirstAge(){if(!availableAges.value.includes(ageGroup.value))ageGroup.value=availableAges.value[0]||'';selectFirstDivision()}
function selectFirstDivision(){if(!availableDivisions.value.includes(division.value))division.value=availableDivisions.value[0]||''}
const selectedRecordContext=computed(()=>[definition.value?.name,ageGroup.value||'All ages',division.value||'All divisions',recordScope.value].filter(Boolean).join(' · '))
const recordDefinitions=computed(()=>new Map(definitions.value.map(d=>[d.id,d])))
const recordName=(id:string)=>recordDefinitions.value.get(id)?.name||'Unknown event'
const achievedDate=new Intl.DateTimeFormat('en-AU',{day:'numeric',month:'short',year:'numeric',timeZone:'UTC'})
const sportOrder=['Athletics','Swimming','Cross Country']
const recordOrder=new Intl.Collator('en-AU',{numeric:true})
const eventOrder=(name:string)=>/^\d+\s*[×x]/i.test(name)?1:/^\d/.test(name)?0:2
const recordGroups=computed(()=>{
 const groups=new Map<string,typeof records.value>()
 for(const record of records.value){
  const sport=recordDefinitions.value.get(record.event_definition_id)?.sports?.name||'Other'
  const group=groups.get(sport)||[]
  group.push(record)
  groups.set(sport,group)
 }
 const sportRank=(sport:string)=>sportOrder.includes(sport)?sportOrder.indexOf(sport):sportOrder.length
 return [...groups].sort(([a],[b])=>sportRank(a)-sportRank(b)||recordOrder.compare(a,b)).map(([sport,items])=>({
  sport,
  items:items.sort((a,b)=>{
   const first=recordName(a.event_definition_id),second=recordName(b.event_definition_id)
   return eventOrder(first)-eventOrder(second)||recordOrder.compare(first,second)
    ||recordOrder.compare(a.age_group||'',b.age_group||'')||recordOrder.compare(a.division||'',b.division||'')
    ||recordOrder.compare(b.record_scope,a.record_scope)
  })
 }))
})
const current=computed(()=>records.value.find(r=>r.event_definition_id===selectedDefinition.value&&r.age_group===ageGroup.value&&r.division===division.value&&r.record_scope===recordScope.value))
const timeBased=computed(()=>definition.value?.measurement?.startsWith('time'))
const formatTime=(ms:number)=>{const h=Math.round(ms/10);return Math.floor(h/6000)+':'+String(Math.floor(h%6000/100)).padStart(2,'0')+':'+String(h%100).padStart(2,'0')}
function format(v:number,measurement=definition.value?.measurement){
 if(measurement==='distance_mm')return (v/1000).toFixed(3)+' m'
 if(measurement==='time_ms'||measurement==='duration_ms')return formatTime(v)
 return String(v)
}
const matching=computed(()=>candidates.value.filter(r=>r.competition_type===(recordScope.value==='ISR'?'inter_school':'intra_school')&&r.event_definition_id===selectedDefinition.value&&r.age_group===ageGroup.value&&r.division===division.value&&r.status==='valid'&&r.published_at&&r.performance_value>0))
const improved=computed(()=>current.value?matching.value.filter(r=>timeBased.value?r.performance_value<current.value.performance_value:r.performance_value>current.value.performance_value).sort((a,b)=>timeBased.value?a.performance_value-b.performance_value:b.performance_value-a.performance_value):[])
function downloadRecordCsvTemplate(){
 const csv=[
  recordCsvHeaders.join(','),
  'SR,100 m,Under 13,Boys,0:14:52,Example Holder,2025-03-15,',
  'ISR,100 m,Under 13,Boys,0:13:85,Example Holder,2025-04-10,'
 ].join('\r\n')+'\r\n'
 const url=URL.createObjectURL(new Blob(['\uFEFF'+csv],{type:'text/csv;charset=utf-8;'}))
 const link=document.createElement('a')
 link.href=url;link.download='sportstracker-school-records-template.csv'
 document.body.appendChild(link);link.click();link.remove()
 URL.revokeObjectURL(url)
}
function clearImport(){
 importRows.value=[]
 if(importFile.value)importFile.value.value=''
}
async function previewImport(event:Event){
 const file=(event.target as HTMLInputElement).files?.[0]
 importRows.value=[];error.value='';notice.value=''
 if(!file||!schoolId.value)return
 const school=schoolId.value
 readingCsv.value=true
 try{
  if(file.size>2*1024*1024)throw new Error('Choose a CSV under 2 MB')
  const source=await file.text()
  if(school!==schoolId.value)return
  const configuredEvents=schoolEvents.value.flatMap(event=>{
   const definition=definitions.value.find(item=>item.id===event.event_definition_id)
   return definition?[{...event,name:definition.name,measurement:definition.measurement}]:[]
  })
  importRows.value=parseRecordCsv(source,configuredEvents)
 }catch(e:any){
  if(school===schoolId.value)error.value=e.message||'Unable to read the record CSV'
 }finally{readingCsv.value=false}
}
async function importRecords(){
 const school=schoolId.value
 if(!school||busy.value||readingCsv.value||!importRows.value.length)return
 const rows=importRows.value.map(row=>({...row,school_id:school,source_result_id:null}))
 busy.value=true;error.value='';notice.value=''
 try{
  const {error:e}=await db.from('school_records').upsert(rows,{onConflict:recordConflict})
  if(e)throw e
  if(school===schoolId.value){
   clearImport()
   await load()
   if(school===schoolId.value)notice.value=`Imported ${rows.length} school ${rows.length===1?'record':'records'}`
  }
 }catch(e:any){
  if(school===schoolId.value)error.value=e.message||'Unable to import school records'
 }finally{busy.value=false}
}
function resetForm(){holder.value=current.value?.holder_name||'';value.value=current.value?(timeBased.value?formatTime(Number(current.value.performance_value)):String(current.value.performance_value)):'';achieved.value=current.value?.achieved_on||''}
async function load(){
 if(!schoolId.value)return
 busy.value=true;error.value=''
 try{
  const [d,r,c]=await Promise.all([
   db.from('event_definitions').select('id,name,measurement,sports(name)').order('name'),
   db.from('school_records').select('*').eq('school_id',schoolId.value),
   db.from('competition_events').select('id,event_definition_id,age_group,division,scheduled_on,competitions!inner(organiser_school_id,competition_type,starts_on),event_rounds(id,event_results(id,status,published_at,performance_value,entry_id,event_entries(team_name,entry_participants(student_id,students(given_name,family_name)))))').eq('competitions.organiser_school_id',schoolId.value)
  ])
  for(const q of [d,r,c])if(q.error)throw q.error
  definitions.value=d.data||[];records.value=r.data||[];schoolEvents.value=c.data||[]
  candidates.value=(c.data||[]).flatMap((e:any)=>(e.event_rounds||[]).flatMap((round:any)=>(round.event_results||[]).map((result:any)=>({...result,event_definition_id:e.event_definition_id,age_group:e.age_group||'',division:e.division||'',competition_type:e.competitions?.competition_type,achieved_on:e.scheduled_on||e.competitions?.starts_on,holder_name:result.event_entries?.team_name||(result.event_entries?.entry_participants||[]).map((p:any)=>[p.students?.given_name,p.students?.family_name].filter(Boolean).join(' ')).join(', ')||'Unknown student'}))))
  if(!availableDefinitions.value.some(d=>d.id===selectedDefinition.value))selectedDefinition.value=availableDefinitions.value[0]?.id||''
  selectFirstAge()
  resetForm()
 }catch(e:any){error.value=e.message||'Unable to load school records'}finally{busy.value=false}
}
function reviewCandidate(r:any){
 error.value=''
 holder.value=r.holder_name
 value.value=timeBased.value?formatTime(Number(r.performance_value)):String(r.performance_value)
 achieved.value=r.achieved_on||''
 confirm.value=true
}
async function save(){
 if(busy.value||!schoolId.value||!selectedDefinition.value)return
 busy.value=true;error.value='';notice.value=''
 try{
  if(!ageGroup.value||!division.value||!schoolEvents.value.some(e=>e.event_definition_id===selectedDefinition.value&&e.age_group===ageGroup.value&&e.division===division.value))throw new Error('Select a configured event, age group and division before saving the record')
  const n=timeBased.value?parseRecordTime(value.value):Number(value.value)
  if(!holder.value.trim()||n===null||!Number.isSafeInteger(n)||n<=0)throw new Error(timeBased.value?'Enter a record holder and a time in M:SS:HH format (e.g. 0:14:80)':'Enter a holder and a positive whole-number performance')
  const {error:e}=await db.from('school_records').upsert({school_id:schoolId.value,event_definition_id:selectedDefinition.value,age_group:ageGroup.value,division:division.value,record_scope:recordScope.value,holder_name:holder.value.trim(),performance_value:n,achieved_on:achieved.value||null},{onConflict:recordConflict})
  if(e)throw e
  confirm.value=false;await load();notice.value='School record saved'
 }catch(e:any){error.value=e.message||'Unable to save record'}finally{busy.value=false}
}
watch(schoolId,()=>{clearImport();return load()},{immediate:true})
watch(selectedDefinition,selectFirstAge)
watch(ageGroup,selectFirstDivision)
watch([selectedDefinition,ageGroup,division,recordScope],resetForm)
</script>
<template>
<div class="space-y-6">
 <UiPageHeader title="School Records"/>
 <p v-if="error&&!confirm" role="alert" class="rounded-lg bg-red-50 p-3 text-red-700">{{error}}</p>
 <p v-if="notice" role="status" class="text-green-600">{{notice}}</p>
 <div v-if="recordGroups.length" class="space-y-8">
  <section v-for="group in recordGroups" :key="group.sport" class="space-y-3">
   <h2 class="text-xl font-bold">{{group.sport}}</h2>
   <div class="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
    <article v-for="record in group.items" :key="record.id" class="flex flex-col gap-3 rounded-xl border border-[var(--border)] bg-[var(--surface)] p-5">
     <div>
      <h3 class="text-lg font-bold">{{recordName(record.event_definition_id)}}</h3>
      <p class="text-sm text-[var(--muted)]">{{[record.age_group,record.division,record.record_scope==='ISR'?'Inter-school':''].filter(Boolean).join(' · ')}}</p>
     </div>
     <p class="break-words font-medium">{{record.holder_name}}</p>
     <p class="text-2xl font-bold tabular-nums">{{format(Number(record.performance_value),recordDefinitions.get(record.event_definition_id)?.measurement||'')}}</p>
     <time v-if="record.achieved_on" :datetime="record.achieved_on" class="text-sm text-[var(--muted)]">{{achievedDate.format(new Date(record.achieved_on+'T00:00:00Z'))}}</time>
     <p v-else class="text-sm text-[var(--muted)]">Date unavailable</p>
    </article>
   </div>
  </section>
 </div>
 <p v-else-if="busy" role="status" class="text-sm text-[var(--muted)]">Loading records…</p>
 <p v-else-if="!error" class="text-sm text-[var(--muted)]">No school records yet.</p>
 <details class="rounded-xl border border-[var(--border)] bg-[var(--surface)] p-4">
 <summary class="cursor-pointer font-semibold">Manage records</summary>
 <div class="mt-4 space-y-4">
 <div class="flex flex-col items-start gap-3">
  <button type="button" class="rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white" @click="downloadRecordCsvTemplate">Download CSV template</button>
  <p id="records-csv-help" class="max-w-3xl text-sm text-[var(--muted)]">Replace the example rows with your school’s configured events, age groups and divisions. Use SR or ISR, race times in M:SS:HH, distances in millimetres, and dates in YYYY-MM-DD.</p>
  <label class="text-sm font-semibold">Choose records CSV
   <input ref="importFile" type="file" accept=".csv,text/csv" aria-describedby="records-csv-help" :disabled="busy||readingCsv||!schoolId" class="ml-2 text-sm" @change="previewImport"/>
  </label>
  <div v-if="importRows.length" class="flex flex-wrap items-center gap-3">
   <p role="status" class="text-sm">{{importRows.length}} ready to import. Matching records will be replaced.</p>
   <button type="button" :disabled="busy" class="rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white disabled:opacity-50" @click="importRecords">Import records</button>
  </div>
 </div>
 <UiPanel>
  <p class="mb-3 text-sm text-[var(--muted)]">Event, age group and division are populated from competitions configured for this school.</p>
  <div class="grid gap-4 md:grid-cols-4">
   <label class="text-sm font-semibold">Record type<select v-model="recordScope" class="mt-2 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"><option value="SR">SR — School Record</option><option value="ISR">ISR — Inter-School Record</option></select></label>
   <label class="text-sm font-semibold">Event<select v-model="selectedDefinition" class="mt-2 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"><option v-for="d in availableDefinitions" :key="d.id" :value="d.id">{{d.name}}</option></select></label>
   <label class="text-sm font-semibold">Age group<select v-model="ageGroup" class="mt-2 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"><option v-for="a in availableAges" :key="a" :value="a">{{a||"All ages"}}</option></select></label>
   <label class="text-sm font-semibold">Division<select v-model="division" class="mt-2 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"><option v-for="d in availableDivisions" :key="d" :value="d">{{d||"All divisions"}}</option></select></label>
  </div>
 </UiPanel>
 <UiPanel>
  <h2 class="mb-3 text-xl font-bold">Verified record</h2>
  <p class="mb-3 text-sm font-semibold text-blue-600">{{selectedRecordContext}}</p>
  <p v-if="current"><strong>{{current.holder_name}}</strong> · {{format(Number(current.performance_value))}}{{current.achieved_on?' · '+current.achieved_on:''}}</p>
  <p v-else class="text-sm text-[var(--muted)]">No record is saved for this event, age group and division.</p>
  <button type="button" :disabled="!selectedDefinition||!ageGroup||!division" class="mt-4 rounded-lg border border-[var(--border)] px-4 py-2 font-semibold disabled:opacity-40" @click="error='';resetForm();confirm=true">{{current?'Edit verified record':'Enter historical record'}}</button>
 </UiPanel>
 <UiPanel>
  <h2 class="mb-3 text-xl font-bold">Record comparisons</h2>
  <p v-if="!current" class="text-sm text-[var(--muted)]">Record comparisons are unavailable until a verified baseline is entered.</p>
  <p v-else-if="!improved.length" class="text-sm text-[var(--muted)]">No published performance exceeds this verified record.</p>
  <div v-for="r in improved" :key="r.id" class="flex items-center justify-between gap-3 border-b border-[var(--border)] py-3"><div><strong>{{r.holder_name}}</strong><p class="text-sm text-[var(--muted)]">{{format(Number(r.performance_value))}} · Published result</p></div><button type="button" class="rounded-lg bg-blue-600 px-3 py-2 font-semibold text-white" @click="reviewCandidate(r)">Review</button></div>
 </UiPanel>
 </div>
 </details>
 <div v-if="confirm" class="fixed inset-0 z-50 grid place-items-center bg-black/60 p-4" @click.self="confirm=false"><section role="dialog" aria-modal="true" aria-label="Confirm school record" class="w-full max-w-lg space-y-4 rounded-xl bg-[var(--surface)] p-6 text-[var(--ink)]">
  <h2 class="text-xl font-bold">Confirm school record</h2><div class="rounded-lg border border-blue-300 bg-blue-50 p-3 text-sm text-blue-950"><p class="font-bold">Record applies to:</p><p>{{selectedRecordContext}}</p><p class="mt-1 text-xs">Only results matching this event, age group and division will be compared against this record.</p></div><p class="text-sm text-[var(--muted)]">Verify the official result before saving. {{timeBased?'Enter a time in M:SS:HH format. It is saved internally as milliseconds.':'Measurements are stored as '+definition?.measurement+'.'}} This does not change scoring.</p>
  <label class="block text-sm font-semibold">Record holder<input v-model="holder" class="mt-1 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"/></label>
  <label class="block text-sm font-semibold">{{timeBased?'Record time (M:SS:HH)':'Performance ('+definition?.measurement+')'}}<input v-model="value" :type="timeBased?'text':'number'" :placeholder="timeBased?'0:14:80':''" :min="timeBased?undefined:1" :step="timeBased?undefined:1" class="mt-1 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"/></label>
  <label class="block text-sm font-semibold">Date achieved<input v-model="achieved" type="date" class="mt-1 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"/></label>
  <p v-if="error" role="alert" class="rounded-lg bg-red-50 p-3 text-sm text-red-700">{{error}}</p>
  <div class="flex justify-end gap-3"><button type="button" class="rounded-lg border border-[var(--border)] px-4 py-2" @click="confirm=false">Cancel</button><button type="button" :disabled="busy" class="rounded-lg bg-blue-600 px-4 py-2 font-semibold text-white disabled:opacity-50" @click="save">{{busy?"Saving…":"Confirm & save"}}</button></div>
 </section></div>
</div>
</template>
