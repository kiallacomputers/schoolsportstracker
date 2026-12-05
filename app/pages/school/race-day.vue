<script setup lang="ts">
definePageMeta({layout:'workspace'})
const route=useRoute()
const router=useRouter()
const db=useSupabaseClient()
const {schoolId,schoolRole}=useSchool()
const competitions=ref<any[]>([]),events=ref<any[]>([]),rounds=ref<any[]>([]),entries=ref<any[]>([]),results=ref<any[]>([]),houses=ref<any[]>([]),totals=ref<any[]>([])
const competitionId=ref(''),eventId=ref(''),roundId=ref('')
const activeCompetitions=computed(()=>competitions.value.filter(competition=>competition.status==='active'))
async function chooseCompetition(event: Event){
 const id=(event.target as HTMLSelectElement).value
 await router.replace({query:{...route.query,competition:id||undefined}})
}

const heatRecordBaselines=ref<any[]>([]),heatRecordError=ref(''),activeHeatIndex=ref(0),heatResultsOnly=ref(false),heatDialog=ref(false),heatEvent=ref<any>(null),heatEntries=ref<any[]>([]),heatParticipants=ref<any[]>([]),heatStudents=ref<any[]>([]),heatLoading=ref(false),heatError=ref(''),heatSaving=ref(false),heatSaved=ref(false),heatAllocations=ref<any[]>([]),heatResults=ref<any[]>([]),heatResultRows=ref<Record<string,{status:string;performance_value:string}>>({}),heatResultsSaving=ref(false),heatResultsNotice=ref('')
const raceLaneCount=(event:any)=>Math.max(1,Math.min(12,Number(event?.race_lanes)||8))
const heatLaneCount=computed(()=>raceLaneCount(heatEvent.value))
const heatCapacityMessage=computed(()=>{
 if(heatSaved.value)return ''
 const maxHeats=Number(heatEvent.value?.race_max_heats)
 const capacity=maxHeats*heatLaneCount.value
 const count=heatEntries.value.length
 if(!Number.isInteger(maxHeats)||maxHeats<1||count<=capacity)return ''
 return count+' entries exceed the configured capacity of '+capacity+' ('+maxHeats+' '+(maxHeats===1?'heat':'heats')+' × '+heatLaneCount.value+' lanes). Review the event limits or registrations before allocating heats.'
})
const heatGroups=computed(()=>{const lanes=heatLaneCount.value;const count=Math.ceil(heatEntries.value.length/lanes);const groups:Array<Array<{entry_id:string;lane:number;name:string;house:string}>>=Array.from({length:count},()=>[]);heatEntries.value.forEach((entry,i)=>{const members=heatParticipants.value.filter(p=>p.entry_id===entry.id).map(p=>heatStudents.value.find(st=>st.id===p.student_id)).filter(Boolean);const name=entry.team_name||members.map(st=>[st.given_name,st.family_name].filter(Boolean).join(' ')).join(', ')||'Unknown participant';const group=i%count;groups[group].push({entry_id:entry.id,lane:Math.floor(i/count)+1,name,house:houses.value.find(h=>h.id===entry.house_id)?.name||'Unassigned'})});return groups})
async function previewHeats(ev:any,resultsOnly=false){heatRecordBaselines.value=[];heatRecordError.value='';heatResultsOnly.value=resultsOnly;heatEvent.value=ev;heatEntries.value=[];heatParticipants.value=[];heatStudents.value=[];heatError.value='';heatSaved.value=false;heatAllocations.value=[];heatResults.value=[];heatResultRows.value={};resetRaceSaveState();heatResultsNotice.value='';finalRows.value=[];finalError.value='';finalNotice.value='';activeHeatIndex.value=0;heatDialog.value=true;heatLoading.value=true;try{if(schoolId.value){const {data:benchmarks,error:benchmarkError}=await db.from('school_records').select('record_scope,performance_value').eq('school_id',schoolId.value).eq('event_definition_id',ev.event_definition_id).eq('age_group',ev.age_group).eq('division',ev.division).in('record_scope',['SR','ISR']);if(benchmarkError)heatRecordError.value='Record benchmarks unavailable: '+benchmarkError.message;else heatRecordBaselines.value=benchmarks||[]}const {data:alloc,error:allocError}=await db.from('race_heat_allocations').select('entry_id,heat_number,lane_number').eq('competition_event_id',ev.id).order('heat_number').order('lane_number');if(allocError)throw allocError;heatAllocations.value=alloc||[];heatSaved.value=heatAllocations.value.length>0;const {data:existingHeatResults,error:hrError}=await db.from('race_heat_results').select('entry_id,status,performance_value,updated_at').eq('competition_event_id',ev.id);if(hrError)throw hrError;heatResults.value=existingHeatResults||[];const {data:confirmedFinal,error:finalReadError}=await db.from('race_finalists').select('*').eq('competition_event_id',ev.id).order('lane_number');if(finalReadError)throw finalReadError;finalRows.value=(confirmedFinal||[]).map(f=>({...f,final_time_input:f.performance_value==null?'':formatRaceTime(f.performance_value)}));if(heatSaved.value){const numbers=[...new Set(heatAllocations.value.map(a=>a.heat_number))].sort((a,b)=>a-b);const firstIncomplete=numbers.findIndex(n=>heatAllocations.value.filter(a=>a.heat_number===n).some(a=>!heatResults.value.some(v=>v.entry_id===a.entry_id)));activeHeatIndex.value=firstIncomplete<0?0:firstIncomplete}heatResultRows.value=Object.fromEntries(heatResults.value.map(x=>[x.entry_id,{status:x.status,performance_value:x.performance_value==null?'':formatRaceTime(x.performance_value)}]));for(const x of heatResults.value)raceSaveState.value[raceKey('heat',x.entry_id)]='saved';for(const x of finalRows.value)if(x.status)raceSaveState.value[raceKey('final',x.entry_id)]='saved';const {data:en,error:e}=await db.from('event_entries').select('id,house_id,team_name').eq('competition_event_id',ev.id).order('id');if(e)throw e;heatEntries.value=en||[];if(!heatEntries.value.length)return;const {data:ep,error:pe}=await db.from('entry_participants').select('entry_id,student_id').in('entry_id',heatEntries.value.map(x=>x.id));if(pe)throw pe;heatParticipants.value=ep||[];const ids=[...new Set(heatParticipants.value.map(p=>p.student_id))];if(ids.length){const {data:st,error:se}=await db.from('students').select('id,given_name,family_name').in('id',ids);if(se)throw se;heatStudents.value=st||[]}}catch(e:any){heatError.value=e.message||'Unable to preview heats'}finally{heatLoading.value=false}}
const displayedHeatGroups=computed(()=>{
 if(!heatSaved.value)return heatGroups.value
 return [...new Set(heatAllocations.value.map(a=>a.heat_number))].sort((a,b)=>a-b).map(heat=>heatAllocations.value.filter(a=>a.heat_number===heat).sort((a,b)=>a.lane_number-b.lane_number).map(a=>{
  const entry=heatEntries.value.find(e=>e.id===a.entry_id)
  const members=heatParticipants.value.filter(p=>p.entry_id===a.entry_id).map(p=>heatStudents.value.find(st=>st.id===p.student_id)).filter(Boolean)
  return {entry_id:a.entry_id,lane:a.lane_number,name:entry?.team_name||members.map(st=>[st.given_name,st.family_name].filter(Boolean).join(' ')).join(', ')||'Unknown participant',house:houses.value.find(h=>h.id===entry?.house_id)?.name||'Unassigned'}
 }))
})
async function saveHeats(){
 if(!heatEvent.value||heatSaved.value||heatSaving.value||heatCapacityMessage.value)return
 if(heatEntries.value.length<=heatLaneCount.value){heatError.value='All competitors fit in one race. Open the Final to enter results.';return}
 heatSaving.value=true;heatError.value=''
 try{
  const allocation=heatGroups.value.flatMap((group,i)=>group.map(person=>({competition_event_id:heatEvent.value.id,entry_id:person.entry_id,heat_number:i+1,lane_number:person.lane})))
  const {error}=await db.from('race_heat_allocations').insert(allocation)
  if(error)throw error
  heatAllocations.value=allocation;heatSaved.value=true
  notice.value='Heat allocations saved for '+eventLabel(heatEvent.value)
 }catch(e:any){heatError.value=e.message||'Unable to save heat allocations';const {data}=await db.from('race_heat_allocations').select('entry_id,heat_number,lane_number').eq('competition_event_id',heatEvent.value.id);heatAllocations.value=data||[];heatSaved.value=heatAllocations.value.length>0}
 finally{heatSaving.value=false}
}
// Accept digits-only race entry: 1452 -> 0:14:52, 13598 -> 1:35:98.
// Existing colon-separated times remain editable. Fewer than four digits stay
// unformatted until the runner has entered a complete seconds/hundredths value.
function autoRaceTime(value:string):string{
 const digits=String(value??'').replace(/\D/g,'').slice(0,8)
 if(digits.length<4)return digits
 const hundredths=digits.slice(-2),seconds=digits.slice(-4,-2),minutes=digits.slice(0,-4)||'0'
 return minutes+':'+seconds+':'+hundredths
}
// Shared per-entry auto-save state for track heats and finals.
const raceSaveState=ref<Record<string,'editing'|'saving'|'saved'|'error'>>({})
const raceSaveTimers=new Map<string,ReturnType<typeof setTimeout>>()
const raceSaveVersions=new Map<string,number>()
function raceKey(kind:'heat'|'final',entryId:string){return kind+':'+entryId}
function resetRaceSaveState(){
 for(const timer of raceSaveTimers.values())clearTimeout(timer)
 raceSaveTimers.clear();raceSaveVersions.clear();raceSaveState.value={}
}
function queueRaceSave(kind:'heat'|'final',entryId:string){
 const key=raceKey(kind,entryId),version=(raceSaveVersions.get(key)||0)+1
 raceSaveVersions.set(key,version);raceSaveState.value[key]='editing'
 const prior=raceSaveTimers.get(key);if(prior)clearTimeout(prior)
 const eventId=heatEvent.value?.id
 if(!eventId)return
 const f=kind==='final'?finalRows.value.find(x=>x.entry_id===entryId):null
 if(kind==='final'&&(finalPublished.value||finalNeedsReview.value))return
 const status=kind==='final'?f?.status:heatResultRows.value[entryId]?.status||'valid'
 const raw=kind==='final'?f?.final_time_input:heatResultRows.value[entryId]?.performance_value
 const performance=status==='valid'?parseRaceTime(raw||''):null
 if(!status||(status==='valid'&&performance===null))return
 raceSaveTimers.set(key,setTimeout(async()=>{
  if(raceSaveVersions.get(key)!==version)return
  raceSaveState.value[key]='saving'
  let error:any=null
  if(kind==='heat'){
   const response=await db.from('race_heat_results').upsert({competition_event_id:eventId,entry_id:entryId,status,performance_value:performance},{onConflict:'competition_event_id,entry_id'})
   error=response.error
   if(!error){
    const {data,error:e}=await db.from('race_heat_results').select('entry_id,status,performance_value,updated_at').eq('competition_event_id',eventId)
    error=e
    if(!error&&raceSaveVersions.get(key)===version)heatResults.value=data||[]
   }
  }else{
   const response=await db.from('race_finalists').update({status,performance_value:performance}).eq('competition_event_id',eventId).eq('entry_id',entryId).is('published_at',null).select('entry_id')
   error=response.error||(!response.data?.length?new Error('Final is locked or unavailable'):null)
   if(!error&&raceSaveVersions.get(key)===version&&f){f.status=status;f.performance_value=performance}
  }
  if(raceSaveVersions.get(key)===version)raceSaveState.value[key]=error?'error':'saved'
 },1000))
}
function raceSaveLabel(kind:'heat'|'final',entryId:string){return raceSaveState.value[raceKey(kind,entryId)]}
function onHeatTimeInput(entryId:string,event:Event){
 const input=event.target as HTMLInputElement
 const formatted=autoRaceTime(input.value)
 input.value=formatted
 heatResultRows.value[entryId]={status:heatResultRows.value[entryId]?.status||'valid',performance_value:formatted}
 queueRaceSave('heat',entryId)
}
function onFinalTimeInput(row:any,event:Event){
 const input=event.target as HTMLInputElement
 const formatted=autoRaceTime(input.value)
 input.value=formatted
 row.final_time_input=formatted
 queueRaceSave('final',row.entry_id)
}
// Race times are entered as minutes:seconds:hundredths and stored as milliseconds.
function parseRaceTime(value:string):number|null{
 const raw=String(value??'').trim()
 const match=/^(\d+):([0-5]\d):([0-9]{2})$/.exec(raw)
 if(!match)return null
 const ms=(Number(match[1])*60+Number(match[2]))*1000+Number(match[3])*10
 return Number.isSafeInteger(ms)&&ms>0?ms:null
}
const simultaneousHeatEntry=computed(()=>competitionSettings.value?.heat_entry_mode==='simultaneous')
function heatRecordBadges(entryId:string):string[]{
 const row=heatResultRows.value[entryId]
 if(!row||(row.status||'valid')!=='valid')return []
 const time=parseRaceTime(row.performance_value)
 if(time==null)return []
 const all=displayedHeatGroups.value.flat().map(p=>({id:p.entry_id,time:parseRaceTime(heatResultRows.value[p.entry_id]?.performance_value||''),status:heatResultRows.value[p.entry_id]?.status||'valid'}))
 const isFirst=!all.some(p=>p.id!==entryId&&p.status==='valid'&&p.time!=null&&p.time<time)
 return ['SR','ISR'].filter(scope=>{
  if(scope==='SR'&&!isFirst)return false
  const benchmark=heatRecordBaselines.value.find(b=>b.record_scope===scope)
  return benchmark?.performance_value!=null&&time<Number(benchmark.performance_value)
 })
}
function heatPlace(entryId:string):number|null{
 const group=displayedHeatGroups.value.find(g=>g.some(p=>p.entry_id===entryId))
 if(!group)return null
 const row=heatResultRows.value[entryId]
 if(!row||(row.status||'valid')!=='valid')return null
 const time=parseRaceTime(row.performance_value)
 if(time===null)return null
 return 1+group.filter(p=>{
  if(p.entry_id===entryId)return false
  const other=heatResultRows.value[p.entry_id]
  if(!other||(other.status||'valid')!=='valid')return false
  const t=parseRaceTime(other.performance_value)
  return t!==null&&t<time
 }).length
}
const currentHeat=computed(()=>displayedHeatGroups.value[activeHeatIndex.value]||[])
const heatComplete=(index:number)=>{const group=displayedHeatGroups.value[index]||[];return group.length>0&&group.every(p=>heatResults.value.some(r=>r.entry_id===p.entry_id))}
const savedHeatCount=computed(()=>displayedHeatGroups.value.filter((_,i)=>heatComplete(i)).length)
const finalRows=ref<any[]>([]),finalSaving=ref(false),finalNotice=ref(''),finalError=ref('')
const finalCreated=computed(()=>finalRows.value.length>0)
const finalPublished=computed(()=>finalRows.value.some(f=>!!f.published_at))
const finalNeedsReview=computed(()=>finalCreated.value&&(finalRows.value.length!==heatQualifiers.value.length||finalRows.value.some(f=>{
 const heat=heatResults.value.find(h=>h.entry_id===f.entry_id)
 return !heat||Number(heat.performance_value)!==Number(f.qualifying_time_ms)||String(heat.updated_at)!==String(f.heat_result_updated_at)||!heatQualifiers.value.some(q=>q.entry_id===f.entry_id)
})))
const finalComplete=computed(()=>finalCreated.value&&finalRows.value.every(f=>f.status==='valid'?f.performance_value!=null:!!f.status))
const finalPlace=(f:any)=>f.status!=='valid'||f.performance_value==null?null:1+finalRows.value.filter(x=>x.entry_id!==f.entry_id&&x.status==='valid'&&x.performance_value!=null&&Number(x.performance_value)<Number(f.performance_value)).length
function finalLane(rank:number,lanes:number){
 if(lanes===8)return [4,5,3,6,2,7,1,8][rank]||rank+1
 const centre=Math.ceil(lanes/2),order=[centre]
 for(let d=1;order.length<lanes;d++){if(centre+d<=lanes)order.push(centre+d);if(centre-d>=1)order.push(centre-d)}
 return order[rank]||rank+1
}
async function createFinal(){
 if(!heatEvent.value||!heatResultsComplete.value||finalCreated.value||finalSaving.value)return
 if(heatQualifiers.value.length>heatLaneCount.value){finalError.value='A tie produces more qualifiers than available lanes. Resolve the tie before creating the Final.';return}
 if(!window.confirm('Confirm '+heatQualifiers.value.length+' finalists and assign lanes? This locks the lineup; later heat changes will flag it for review.'))return
 finalSaving.value=true;finalError.value='';finalNotice.value=''
 try{
  const rows=heatQualifiers.value.map((q:any,i:number)=>({
   competition_event_id:heatEvent.value.id,entry_id:q.entry_id,lane_number:finalLane(i,heatLaneCount.value),
   qualifying_time_ms:Number(q.performance_value),qualification_method:q.method,
   heat_result_updated_at:heatResults.value.find(h=>h.entry_id===q.entry_id)?.updated_at,
   status:null,performance_value:null
  }))
  if(rows.some(r=>!r.heat_result_updated_at))throw new Error('A heat result is missing its saved timestamp.')
  const {error:e}=await db.from('race_finalists').insert(rows)
  if(e)throw e
  const {data,error:readError}=await db.from('race_finalists').select('*').eq('competition_event_id',heatEvent.value.id).order('lane_number')
  if(readError)throw readError
  finalRows.value=data||[];finalNotice.value='Finalists confirmed. Enter the Final times below.'
 }catch(e:any){finalError.value=e.message||'Unable to create Final'}finally{finalSaving.value=false}
}
const confirmFinalPublish=ref(false)
watch([heatDialog,heatEvent],()=>{confirmFinalPublish.value=false})
async function publishFinalResults(){
 if(!heatEvent.value||!finalComplete.value||finalPublished.value||finalNeedsReview.value||finalSaving.value)return
 confirmFinalPublish.value=false
 finalSaving.value=true;finalError.value='';finalNotice.value=''
 try{
  const {data,error:e}=await db.rpc('publish_race_final',{p_event:heatEvent.value.id})
  if(e)throw e
  const {data:confirmed,error:readError}=await db.from('race_finalists').select('*').eq('competition_event_id',heatEvent.value.id).order('lane_number')
  if(readError)throw readError
  finalRows.value=(confirmed||[]).map(f=>({...f,final_time_input:f.performance_value==null?'':formatRaceTime(f.performance_value)}))
  const {data:updatedTotals,error:totalsError}=await db.from('competition_house_totals').select('competition_id,school_id,house_id,total_points,scored_results').eq('competition_id',competitionId.value)
  if(totalsError)throw totalsError
  totals.value=(updatedTotals||[]).filter((t:any)=>t.school_id===schoolId.value)
  finalNotice.value=data+' Final results published; house points updated.'
  await loadSchedule()
 }catch(e:any){finalError.value=e.message||'Unable to publish Final results'}finally{finalSaving.value=false}
}
async function saveFinalResults(){
 if(!heatEvent.value||!finalCreated.value||finalSaving.value||finalNeedsReview.value||finalPublished.value)return
 finalSaving.value=true;finalError.value='';finalNotice.value=''
 try{
  const rows=finalRows.value.map(f=>({entry_id:f.entry_id,status:f.status||null,performance_value:f.status==='valid'?parseRaceTime(f.final_time_input||''):null}))
  if(rows.some(r=>!r.status||(r.status==='valid'&&r.performance_value==null)))throw new Error('Enter a Final time for every valid runner, or choose DNS, DNF or DQ.')
  for(const row of rows){
   const {error:e}=await db.from('race_finalists').update({status:row.status,performance_value:row.performance_value}).eq('competition_event_id',heatEvent.value.id).eq('entry_id',row.entry_id)
   if(e)throw e
  }
  const {data,error:e}=await db.from('race_finalists').select('*').eq('competition_event_id',heatEvent.value.id).order('lane_number')
  if(e)throw e
  finalRows.value=(data||[]).map(f=>({...f,final_time_input:f.performance_value==null?'':formatRaceTime(f.performance_value)}))
  finalNotice.value='Final results saved. Placings are calculated from Final times.'
 }catch(e:any){finalError.value=e.message||'Unable to save Final results'}finally{finalSaving.value=false}
}
const heatResultsComplete=computed(()=>heatSaved.value&&heatAllocations.value.length>0&&heatAllocations.value.every(a=>heatResults.value.some(r=>r.entry_id===a.entry_id)))
const heatQualifiers=computed(()=>{
 if(!heatResultsComplete.value)return []
 const lanes=heatLaneCount.value
 const results=heatResults.value.filter(r=>r.status==='valid'&&r.performance_value!=null).map(r=>({...r,heat_number:heatAllocations.value.find(a=>a.entry_id===r.entry_id)?.heat_number||0}))
 const heatCount=new Set(heatAllocations.value.map(a=>a.heat_number)).size
 const automaticPlaces=heatCount>1?Math.min(2,Math.floor(lanes/heatCount)):lanes
 const sorted=[...results].sort((a,b)=>Number(a.performance_value)-Number(b.performance_value))
 const autoIds=new Set<string>()
 for(const heat of new Set(results.map(r=>r.heat_number))){
  const group=sorted.filter(r=>r.heat_number===heat)
  const threshold=group[Math.min(automaticPlaces,group.length)-1]?.performance_value
  for(const r of group)if(threshold!=null&&Number(r.performance_value)<=Number(threshold))autoIds.add(r.entry_id)
 }
 const remaining=sorted.filter(r=>!autoIds.has(r.entry_id))
 const cutoff=remaining[Math.max(0,lanes-autoIds.size)-1]?.performance_value
 return sorted.filter(r=>autoIds.has(r.entry_id)||(autoIds.size<lanes&&cutoff!=null&&Number(r.performance_value)<=Number(cutoff))).map(r=>({...r,method:autoIds.has(r.entry_id)?'Heat position':'Fastest remaining'}))
})
async function saveHeatResults(){
 if(!heatEvent.value||!heatSaved.value||heatResultsSaving.value)return
 heatResultsSaving.value=true;heatError.value='';heatResultsNotice.value=''
 try{
  const targetGroups=simultaneousHeatEntry.value?displayedHeatGroups.value:[currentHeat.value]
  const rows=targetGroups.flat().map(p=>({competition_event_id:heatEvent.value.id,entry_id:p.entry_id,status:heatResultRows.value[p.entry_id]?.status||'valid',performance_value:(heatResultRows.value[p.entry_id]?.status||'valid')==='valid'?parseRaceTime(heatResultRows.value[p.entry_id]?.performance_value||''):null}))
  if(rows.some(r=>r.status==='valid'&&(r.performance_value==null)))throw new Error('Enter a time as M:SS:HH (for example 0:14:52 or 1:35:98), or choose DNS, DNF or DQ.')
  const {error:e}=await db.from('race_heat_results').upsert(rows,{onConflict:'competition_event_id,entry_id'})
  if(e)throw e
  const {data,error:readError}=await db.from('race_heat_results').select('entry_id,status,performance_value,updated_at').eq('competition_event_id',heatEvent.value.id)
  if(readError)throw readError
  heatResults.value=data||[];heatResultsNotice.value=simultaneousHeatEntry.value?'All heat results saved.':'Heat '+(activeHeatIndex.value+1)+' results saved. You can now select the next heat.'
 }catch(e:any){heatError.value=e.message||'Unable to save heat results'}finally{heatResultsSaving.value=false}
}
function supportsRaceHeats(event: any, sportName: string | undefined): boolean {
 const definition = event?.event_definitions
 return /^100\s*m$/i.test(definition?.name?.trim() ?? '') ||
  (sportName === 'Swimming' && ['time_ms', 'duration_ms'].includes(definition?.measurement))
}
const heatReadiness=ref<Record<string,'pending'|'ready'|'created'>>({})
watch(heatDialog,(open)=>{if(!open&&competitionId.value)void loadSchedule()})
const resultsDialog=ref(false),editingResults=ref(false),scheduleRows=ref<any[]>([]),scheduleLoading=ref(false),scheduleError=ref('')
const scheduleDay=ref('')
const hasUnscheduledRows=computed(()=>scheduleRows.value.some(row=>!row.scheduled_on))
const scheduleDates=computed(()=>[...new Set<string>(
 scheduleRows.value.map(row=>row.scheduled_on).filter(Boolean)
)].sort())
watch(scheduleRows,rows=>{
 if(scheduleDay.value==='unscheduled'&&!hasUnscheduledRows.value) scheduleDay.value=''
 else if(scheduleDay.value&&scheduleDay.value!=='unscheduled'&&!rows.some(row=>row.scheduled_on===scheduleDay.value)) scheduleDay.value=''
})
const publishedFinalEvents=computed(()=>new Set(scheduleRows.value.filter(row=>row.is_final&&row.status==='Published').map(row=>row.event_id)))
const scheduleView=computed(()=>scheduleRows.value.filter(row=>
 !(row.has_heat_allocations&&/^heats?$/i.test(String(row.name).trim())&&publishedFinalEvents.value.has(row.event_id))&&
 (!scheduleDay.value||(scheduleDay.value==='unscheduled'?!row.scheduled_on:row.scheduled_on===scheduleDay.value))
).sort((a,b)=>String(a.scheduled_on||'9999').localeCompare(String(b.scheduled_on||'9999'))||String(a.starts_at||'99:99').localeCompare(String(b.starts_at||'99:99'))||(a.schedule_order??9999)-(b.schedule_order??9999)||(a.round_order??0)-(b.round_order??0)))
const scheduleDateFormatter = new Intl.DateTimeFormat('en-AU', {
 weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC'
})
function formatScheduleDate(date: string) {
 return scheduleDateFormatter.format(new Date(date + 'T00:00:00Z'))
}
const finalResultsRow=ref<any>(null)
async function openFinalHeatHistory(){
 const event=selectedEvent.value
 if(!event)return
 resultsDialog.value=false
 await previewHeats(event,true)
}
async function backToFinalResults(){
 heatDialog.value=false
 if(finalResultsRow.value)await openScheduledRound(finalResultsRow.value)
}
async function openScheduledRound(row:any){
 finalResultsRow.value=row.is_final&&row.status==='Published'&&row.has_heat_allocations?row:null
 if(row.locked)return
 const ev=events.value.find(e=>e.id===row.event_id)
 if(ev&&row.supports_heats&&!(row.is_final&&row.status==='Published')){
  const {data:alloc,error:allocError}=await db.from('race_heat_allocations').select('entry_id').eq('competition_event_id',row.event_id).limit(1)
  if(allocError){error.value=allocError.message;return}
  if(alloc?.length){await previewHeats(ev,true);return}
 }
 eventId.value=row.event_id;await loadRounds();roundId.value=row.id;await loadResults();await loadRecordBaselines();editingResults.value=results.value.length===0;resultsDialog.value=true
}
async function closeScheduledRound(){if(busy.value||publishing.value)return;if(editingResults.value&&Object.values(roundSaveState.value).some(x=>x==='editing'||x==='saving'||x==='error')&&!window.confirm('Some results are not saved yet. Close anyway?'))return;resultsDialog.value=false;editingResults.value=false;await loadSchedule()}
async function loadSchedulePages(table:string, columns:string, filterColumn:string, ids:string[], orderColumn:string){
 const rows:any[]=[]
 const batchSize=50
 const pageSize=500
 for(let start=0;start<ids.length;start+=batchSize){
  const batch=ids.slice(start,start+batchSize)
  for(let offset=0;;offset+=pageSize){
   const page=db.from(table).select(columns).in(filterColumn,batch).order(filterColumn)
   if(orderColumn!==filterColumn)page.order(orderColumn)
   const {data,error}=await page.range(offset,offset+pageSize-1)
   if(error)throw error
   rows.push(...(data||[]))
   if(!data||data.length<pageSize)break
  }
 }
 return rows
}
let scheduleRequest=0
async function loadSchedule(){
 const competition=competitionId.value
 if(!competition)return
 const request=++scheduleRequest
 const isCurrent=()=>request===scheduleRequest&&competitionId.value===competition
 scheduleLoading.value=true;scheduleError.value=''
 try{
  const currentEvents=await query('competition_events','id,competition_id,event_definition_id,age_group,division,is_team,min_age,max_age,max_participants,race_lanes,race_max_heats,scheduled_on,starts_at,venue,schedule_order,event_definitions(name,measurement)','competition_id',competition)
  if(!isCurrent())return
  const ids=currentEvents.map(e=>e.id)
  const [roundsAll,entriesAll]=await Promise.all([
   loadSchedulePages('event_rounds','id,name,round_order,competition_event_id','competition_event_id',ids,'id'),
   loadSchedulePages('event_entries','id,competition_event_id','competition_event_id',ids,'id')
  ])
  const sportName=competitions.value.find(c=>c.id===competition)?.sports?.name
  const heatEventIds=new Set(currentEvents.filter(e=>supportsRaceHeats(e,sportName)).map(e=>e.id))
  const raceIds=[...heatEventIds]
  const readiness:typeof heatReadiness.value={}
  const finalistIdsByEvent=new Map<string,Set<string>>()
  const eventsWithHeatAllocations=new Set<string>()
  const heatProgress=new Map<string,{assigned:number;saved:number}>()
  if(raceIds.length){
   const [alloc,heat,finals]=await Promise.all([
    loadSchedulePages('race_heat_allocations','competition_event_id,entry_id','competition_event_id',raceIds,'entry_id'),
    loadSchedulePages('race_heat_results','competition_event_id,entry_id,status,performance_value','competition_event_id',raceIds,'entry_id'),
    loadSchedulePages('race_finalists','competition_event_id,entry_id','competition_event_id',raceIds,'entry_id')
   ])
   for(const finalist of finals){
    const ids=finalistIdsByEvent.get(finalist.competition_event_id)||new Set<string>()
    ids.add(finalist.entry_id)
    finalistIdsByEvent.set(finalist.competition_event_id,ids)
   }
   for(const allocation of alloc)eventsWithHeatAllocations.add(allocation.competition_event_id)
   for(const id of raceIds){
    const assigned=alloc.filter(a=>a.competition_event_id===id)
    const completed=new Set(heat.filter(h=>h.competition_event_id===id&&(h.performance_value!=null||h.status!=='valid')).map(h=>h.entry_id))
    heatProgress.set(id,{assigned:assigned.length,saved:assigned.filter(a=>completed.has(a.entry_id)).length})
    readiness[id]=finalistIdsByEvent.has(id)?'created':assigned.length>0&&assigned.every(a=>completed.has(a.entry_id))?'ready':'pending'
   }
  }
  const resultAll=await loadSchedulePages('event_results','round_id,entry_id,published_at','round_id',roundsAll.map(r=>r.id),'id')
  if(!isCurrent())return
  events.value=currentEvents
  heatReadiness.value=readiness
  scheduleRows.value=roundsAll.map(r=>{
   const ev=currentEvents.find(e=>e.id===r.competition_event_id)
   const entryIds=new Set(entriesAll.filter(e=>e.competition_event_id===r.competition_event_id).map(e=>e.id))
   const isFinal=(round:any)=>String(round.name).trim().toLowerCase()==='final'
   const isHeats=(round:any)=>/^heats?$/i.test(String(round.name).trim())
   const expected=(round:any)=>(isFinal(round)?finalistIdsByEvent.get(round.competition_event_id):undefined)??entryIds
   const status=(round:any)=>{
    const progress=isHeats(round)?heatProgress.get(round.competition_event_id):undefined
    if(progress?.assigned){
     if(progress.saved===progress.assigned)return 'Complete'
     return progress.saved?'Results entered':'Ready'
    }
    const expectedIds=expected(round)
    const saved=resultAll.filter(x=>x.round_id===round.id&&expectedIds.has(x.entry_id))
    if(expectedIds.size&&saved.length===expectedIds.size&&saved.every(x=>x.published_at))return 'Published'
    return saved.length?'Results entered':'Ready'
   }
   const roundStatus=status(r)
   const locked=roundStatus!=='Published'&&roundsAll.some(prev=>{
    if(prev.competition_event_id!==r.competition_event_id||(prev.round_order??0)>=(r.round_order??0))return false
    const previousStatus=status(prev)
    return previousStatus!=='Published'&&previousStatus!=='Complete'
   })
   return {...r,registered_count:expected(r).size,supports_heats:heatEventIds.has(r.competition_event_id),needs_heats:entryIds.size>raceLaneCount(ev)||eventsWithHeatAllocations.has(r.competition_event_id),is_final:isFinal(r),has_heat_allocations:eventsWithHeatAllocations.has(r.competition_event_id),event_id:r.competition_event_id,event_name:ev?.event_definitions?.name||'Event',age_group:ev?.age_group||'',division:ev?.division||'',scheduled_on:ev?.scheduled_on,starts_at:ev?.starts_at,venue:ev?.venue,schedule_order:ev?.schedule_order,locked,status:locked?'Awaiting previous round':roundStatus}
  })
 }catch(e:any){if(isCurrent())scheduleError.value=e.message||'Unable to load running order'}
 finally{if(request===scheduleRequest)scheduleLoading.value=false}
}

const completedRoundIds=ref<string[]>([])
const availableRounds=computed(()=>rounds.value.filter(r=>!completedRoundIds.value.includes(r.id)))
const multipleActiveCompetitions=computed(()=>competitions.value.filter(c=>c.status==='active').length>1)
const loading=ref(false),busy=ref(false),error=ref(''),notice=ref(''),confirm=ref(false),publishConfirm=ref(false),publishing=ref(false)
const students=ref<any[]>([]),participants=ref<any[]>([]),entryDialog=ref(false),entryConfirm=ref(false),entryBusy=ref(false),entryStudentId=ref(''),entryStudentIds=ref<string[]>([]),entrySearch=ref(''),entryTeamName=ref(''),entryTeamStudents=ref<string[]>([]),entryDeleteConfirm=ref(false),editingEntry=ref<any|null>(null)
const studentName=(id:string)=>{const s=students.value.find(v=>v.id===id);return s?[s.given_name,s.family_name].filter(Boolean).join(' '):'Unknown student'}
const entryMembers=(id:string)=>participants.value.filter(p=>p.entry_id===id).sort((a,b)=>(a.leg_order||0)-(b.leg_order||0)).map(p=>studentName(p.student_id))
const entryName=(e:any)=>e?(e.team_name||entryMembers(e.id).join(', ')||'Entry '+e.id.slice(0,8)):'Unknown entry'
const competitionSettings=computed(()=>competitions.value.find(c=>c.id===competitionId.value))
function studentEligibility(student:any):string[]{
 const issues:string[]=[]
 const c=competitionSettings.value,e=selectedEvent.value
 if(!c||!e)return issues
 const cutoff=c.age_cutoff_mode==='custom_date'&&c.age_cutoff_date?c.age_cutoff_date:`${c.school_year}-12-31`
 const age=student.date_of_birth?Number(cutoff.slice(0,4))-Number(student.date_of_birth.slice(0,4))-(cutoff.slice(5)<student.date_of_birth.slice(5)?1:0):null
 if((e.min_age!=null||e.max_age!=null||/^Under \\d+$/i.test(e.age_group||''))&&age===null)issues.push('Date of birth is required')
 if(age!==null){
  if(e.min_age!=null&&age<e.min_age)issues.push('Below minimum age '+e.min_age)
  if(e.max_age!=null&&age>e.max_age)issues.push('Above maximum age '+e.max_age)
  const under=/^Under (\\d+)$/i.exec(e.age_group||'')
  if(under&&age>=Number(under[1]))issues.push('Not eligible for '+e.age_group)
 }
 const year=/^Year (\\d+)$/i.exec(e.age_group||'')
 if(year&&String(student.year_level||'').replace(/^Year /i,'')!==year[1])issues.push('Not enrolled in '+e.age_group)
 if(e.age_group==='Prep'&&!['Prep','Foundation','0'].includes(String(student.year_level)))issues.push('Not enrolled in Prep')
 const division=(e.division||'').toLowerCase()
 const studentDivision=String(student.sporting_division||student.gender||'').toLowerCase()
 if(division==='boys'&&!['boys','boy','male','m'].includes(studentDivision))issues.push('Boys division eligibility not confirmed')
 if(division==='girls'&&!['girls','girl','female','f'].includes(studentDivision))issues.push('Girls division eligibility not confirmed')
 if(!student.house_id)issues.push('No house assigned')
 return issues
}
const availableStudents=computed(()=>students.value.filter(s=>!entries.value.some(e=>participants.value.some(p=>p.entry_id===e.id&&p.student_id===s.id&&e.id!==editingEntry.value?.id))))
const eligibleStudents=computed(()=>availableStudents.value.filter(s=>!studentEligibility(s).length))
const filteredEligibleStudents=computed(()=>eligibleStudents.value.filter(s=>studentName(s.id).toLowerCase().includes(entrySearch.value.trim().toLowerCase())))
const remainingSlots=computed(()=>selectedEvent.value?.max_participants==null?null:Math.max(0,selectedEvent.value.max_participants-entries.value.length))
function toggleAllVisible(){
 const ids=filteredEligibleStudents.value.map(s=>s.id)
 const all=ids.length>0&&ids.every(id=>entryStudentIds.value.includes(id))
 entryStudentIds.value=all?entryStudentIds.value.filter(id=>!ids.includes(id)):[...new Set([...entryStudentIds.value,...ids])]
}
const ineligibleStudents=computed(()=>availableStudents.value.filter(s=>studentEligibility(s).length))
async function loadStudents(){
 students.value=[]
 if(!schoolId.value||!competitionId.value)return
 const competition=competitions.value.find(c=>c.id===competitionId.value)
 const year=competition?.school_year||new Date().getFullYear()
 const {data,error:e}=await db.from('student_enrolments').select('student_id,house_id,year_level,students(id,given_name,family_name,is_active,date_of_birth,gender,sporting_division)').eq('school_id',schoolId.value).eq('school_year',year)
 if(e)throw e
 students.value=(data||[]).filter((v:any)=>v.students?.is_active).map((v:any)=>({...v.students,house_id:v.house_id,year_level:v.year_level})).sort((a:any,b:any)=>a.family_name.localeCompare(b.family_name))
}
async function loadParticipants(){
 participants.value=[]
 if(!entries.value.length)return
 const {data,error:e}=await db.from('entry_participants').select('entry_id,student_id,leg_order').in('entry_id',entries.value.map(e=>e.id))
 if(e)throw e
 participants.value=data||[]
}
function openEntry(entry:any=null){
 editingEntry.value=entry
 entryStudentId.value=entry&&!selectedEvent.value?.is_team?entryMembers(entry.id).length?participants.value.find(p=>p.entry_id===entry.id)?.student_id||'':'':''
 entryTeamStudents.value=entry?participants.value.filter(p=>p.entry_id===entry.id).sort((a,b)=>(a.leg_order||0)-(b.leg_order||0)).map(p=>p.student_id):[]
 entryTeamName.value=entry?.team_name||''
 entryStudentIds.value=[];entrySearch.value=''
 entryConfirm.value=false;entryDeleteConfirm.value=false;entryDialog.value=true;error.value=''
}
function askEntrySave(){
 if(selectedEvent.value?.is_team){
  if(!entryTeamName.value.trim()||!entryTeamStudents.value.length){error.value='Enter a team name and select at least one student';return}
 }else if(!(editingEntry.value?entryStudentId.value:entryStudentIds.value.length)){error.value='Select at least one student';return}
 error.value='';entryConfirm.value=true
}
async function saveEntry(){
 if(entryBusy.value||!eventId.value)return
 entryBusy.value=true;entryConfirm.value=false;error.value=''
 try{
  const ids=selectedEvent.value?.is_team?entryTeamStudents.value:editingEntry.value?[entryStudentId.value]:entryStudentIds.value
  for(const id of ids){const student=students.value.find(s=>s.id===id);if(student&&studentEligibility(student).length)throw new Error(studentName(id)+': '+studentEligibility(student).join('; '))}
  if(!ids.length||ids.some(id=>!students.value.some(s=>s.id===id)))throw new Error('Select valid enrolled students')
  if(new Set(ids).size!==ids.length)throw new Error('Duplicate student in team')
  const assigned=students.value.filter(s=>ids.includes(s.id))
  if(selectedEvent.value?.max_participants!=null&&!editingEntry.value&&entries.value.length+(selectedEvent.value.is_team?1:ids.length)>selectedEvent.value.max_participants)throw new Error('Event has reached its participant limit')
  const houseIds=[...new Set(assigned.map(s=>s.house_id))]
  if(houseIds.includes(null)||houseIds.includes(undefined)||!houseIds.length)throw new Error('Every participant needs a house')
  if(selectedEvent.value?.is_team&&houseIds.length!==1)throw new Error('All team members must be assigned to the same house')
  if(entries.value.some(e=>e.id!==editingEntry.value?.id&&participants.value.some(p=>p.entry_id===e.id&&ids.includes(p.student_id))))throw new Error('A student is already registered for this event')
  if(!selectedEvent.value?.is_team&&!editingEntry.value){
   let completed=0
   const failures:string[]=[]
   for(const student of assigned){
    const {data,error:e}=await db.from('event_entries').insert({competition_event_id:eventId.value,school_id:schoolId.value,house_id:student.house_id,team_name:null}).select('id').single()
    if(e){failures.push(studentName(student.id)+': '+e.message);continue}
    const {error:pe}=await db.from('entry_participants').insert({entry_id:data.id,student_id:student.id,leg_order:1})
    if(pe){
     const {error:cleanupError}=await db.from('event_entries').delete().eq('id',data.id)
     failures.push(studentName(student.id)+': '+pe.message+(cleanupError?' (cleanup failed: '+cleanupError.message+')':''))
    }else completed++
   }
   await loadRounds()
   if(failures.length)throw new Error(completed+' registered; '+failures.length+' failed. '+failures.join(' | '))
   entryDialog.value=false
   notice.value=completed+' students registered successfully'
   return
  }
  const payload={competition_event_id:eventId.value,school_id:schoolId.value,house_id:houseIds[0],team_name:selectedEvent.value?.is_team?entryTeamName.value.trim():null}
  let id=editingEntry.value?.id
  if(id){
   const {error:e}=await db.from('event_entries').update(payload).eq('id',id)
   if(e)throw e
   const {error:de}=await db.from('entry_participants').delete().eq('entry_id',id)
   if(de)throw de
  }else{
   const {data,error:e}=await db.from('event_entries').insert(payload).select('id').single()
   if(e)throw e
   id=data.id
  }
  const {error:pe}=await db.from('entry_participants').insert(ids.map((student_id,i)=>({entry_id:id,student_id,leg_order:i+1})))
  if(pe)throw pe
  entryDialog.value=false;await loadRounds();notice.value='Participant registration saved'
 }catch(e:any){error.value=e.message||'Unable to save participant registration'}
 finally{entryBusy.value=false}
}
async function deleteEntry(){
 if(!editingEntry.value||entryBusy.value)return
 entryBusy.value=true;entryDeleteConfirm.value=false;error.value=''
 try{
  const {count,error:e}=await db.from('event_results').select('id',{count:'exact',head:true}).eq('entry_id',editingEntry.value.id)
  if(e)throw e
  if(count)throw new Error('This entry has results. Remove those results before deleting the registration.')
  const {error:de}=await db.from('event_entries').delete().eq('id',editingEntry.value.id)
  if(de)throw de
  entryDialog.value=false;await loadRounds();notice.value='Registration deleted'
 }catch(e:any){error.value=e.message||'Unable to delete registration'}finally{entryBusy.value=false}
}
const roundDialog=ref(false),roundConfirm=ref(false),roundDeleteConfirm=ref(false),roundBusy=ref(false)
const editingRound=ref<any|null>(null)
const roundForm=reactive({name:'',round_order:'1'})
function openRound(r:any=null){
 editingRound.value=r
 roundForm.name=r?.name||'Final'
 roundForm.round_order=String(r?.round_order??(rounds.value.length+1))
 roundConfirm.value=false;roundDeleteConfirm.value=false;roundDialog.value=true;error.value=''
}
function requestRoundSave(){
 if(!roundForm.name.trim()||roundForm.name.trim().length>80){error.value='Round name must be 1 to 80 characters';return}
 if(!Number.isInteger(Number(roundForm.round_order))||Number(roundForm.round_order)<1){error.value='Round order must be a positive whole number';return}
 error.value='';roundConfirm.value=true
}
async function saveRound(){
 if(!eventId.value||roundBusy.value)return
 roundBusy.value=true;roundConfirm.value=false;error.value=''
 try{
  const payload={name:roundForm.name.trim(),round_order:Number(roundForm.round_order)}
  const r=editingRound.value
   ?await db.from('event_rounds').update(payload).eq('id',editingRound.value.id).eq('competition_event_id',eventId.value).select('id').single()
   :await db.from('event_rounds').insert({...payload,competition_event_id:eventId.value}).select('id').single()
  if(r.error)throw r.error
  const savedId=r.data.id
  roundDialog.value=false
  await loadRounds()
  roundId.value=savedId
  await loadResults()
  notice.value=editingRound.value?'Round updated':'Round created'
 }catch(e:any){error.value=e.message||'Unable to save round'}
 finally{roundBusy.value=false}
}
async function deleteRound(){
 if(!editingRound.value||roundBusy.value)return
 roundBusy.value=true;roundDeleteConfirm.value=false;error.value=''
 try{
  const {count,error:countError}=await db.from('event_results').select('id',{count:'exact',head:true}).eq('round_id',editingRound.value.id)
  if(countError)throw countError
  if(count){throw new Error('This round has recorded results. Remove or relocate those results before deleting the round.')}
  const {error:e}=await db.from('event_rounds').delete().eq('id',editingRound.value.id).eq('competition_event_id',eventId.value)
  if(e)throw e
  roundDialog.value=false;await loadRounds();notice.value='Round deleted'
 }catch(e:any){error.value=e.message||'Unable to delete round'}
 finally{roundBusy.value=false}
}
const form=reactive({entry_id:'',performance_value:'',status:'valid'})
const selectedEvent=computed(()=>events.value.find(e=>e.id===eventId.value))
const fieldMeasurement = computed(() => {
 const measurement = selectedEvent.value?.event_definitions?.measurement
 const name = selectedEvent.value?.event_definitions?.name ?? ''
 if (measurement === 'height_mm' || (measurement === 'distance_mm' && /high jump|pole vault/i.test(name))) return 'Height'
 if (measurement === 'distance_mm') return 'Distance'
 return ''
})
const lowerIsBetter=computed(()=>/^(time|duration)/i.test(String(selectedEvent.value?.event_definitions?.measurement||'')))
function roundPerformance(result:{status:string;performance_value:number|null}):string{
 if(result.status!=='valid')return (result.status||'').toUpperCase()
 if(result.performance_value==null)return ''
 const measurement=selectedEvent.value?.event_definitions?.measurement
 return formatPerformance(measurement, result.performance_value)
}
const placingPreview=computed(()=>{
 if(form.status!=='valid'||!/^\d+$/.test(form.performance_value))return null
 const value=Number(form.performance_value)
 return 1+results.value.filter(r=>r.entry_id!==form.entry_id&&r.status==='valid'&&r.performance_value!=null&&(lowerIsBetter.value?Number(r.performance_value)<value:Number(r.performance_value)>value)).length
})
const selectedRound=computed(()=>rounds.value.find(r=>r.id===roundId.value))
const selectedResult=computed(()=>results.value.find(r=>r.entry_id===form.entry_id))
const allResultsEntered=computed(()=>entries.value.length>0&&entries.value.every(e=>results.value.some(r=>r.entry_id===e.id)))
const publishedFinal=computed(()=>{
 const row=finalResultsRow.value
 return row?.id===roundId.value&&row.event_id===eventId.value?row:null
})
const roundEntrantCount=computed(()=>publishedFinal.value?.registered_count??entries.value.length)
const roundPublished=computed(()=>!!publishedFinal.value||(allResultsEntered.value&&results.value.every(r=>!!r.published_at)))
const sortedRoundResults=computed(()=>[...results.value].sort((a,b)=>(a.placing_position??Number.MAX_SAFE_INTEGER)-(b.placing_position??Number.MAX_SAFE_INTEGER)||Number(b.performance_value??-1)-Number(a.performance_value??-1)||entryName(entries.value.find(e=>e.id===a.entry_id)).localeCompare(entryName(entries.value.find(e=>e.id===b.entry_id)))))
const houseName=(id:string)=>houses.value.find(h=>h.id===id)?.name||'Unassigned'
const eventLabel=(e:any)=>[e?.event_definitions?.name||'Event',e?.age_group,e?.division].filter(Boolean).join(' · ')
const orderedTotals=computed(()=>[...totals.value].sort((a,b)=>Number(b.total_points)-Number(a.total_points)))
async function query(table:string,select:string,field:string,value:string){
 const {data,error:e}=await db.from(table).select(select).eq(field,value)
 if(e)throw e
 return data||[]
}
async function loadCompetitions(){
 error.value='';competitionId.value='';events.value=[];eventId.value='';roundId.value='';scheduleDay.value='';scheduleRows.value=[]
 if(!schoolId.value)return
 loading.value=true
 try{
  const [c,h]=await Promise.all([
   query('competitions','id,name,status,organiser_school_id,school_year,age_cutoff_mode,age_cutoff_date,max_events_per_student,heat_entry_mode,sports(name)','organiser_school_id',schoolId.value),
   query('school_houses','id,name,colour','school_id',schoolId.value)
  ])
  competitions.value=c;houses.value=h
  const active=activeCompetitions.value
  const requested=typeof route.query.competition==='string'?route.query.competition:''
  if(requested){const match=active.find(x=>x.id===requested);if(match){competitionId.value=match.id;await loadEvents()}else error.value='The selected competition is not active or is unavailable for this school.'}
  else if(active.length===1){competitionId.value=active[0].id;await loadEvents()}
 }catch(e:any){error.value=e.message||'Unable to load competitions'}finally{loading.value=false}
}
async function loadEvents(){
 eventId.value='';roundId.value='';events.value=[];totals.value=[]
 if(!competitionId.value)return
 loading.value=true;error.value=''
 try{
  const [t]=await Promise.all([
   query('competition_house_totals','competition_id,school_id,house_id,total_points,scored_results','competition_id',competitionId.value),
   loadStudents(),
   loadSchedule()
  ])
  totals.value=t.filter((v:any)=>v.school_id===schoolId.value)
 }catch(e:any){error.value=e.message||'Unable to load events'}finally{loading.value=false}
}
async function loadRounds(){
 roundId.value='';rounds.value=[];entries.value=[];results.value=[];batchRows.value=[];completedRoundIds.value=[]
 if(!eventId.value)return
 loading.value=true;error.value=''
 try{
  const [r,en]=await Promise.all([
   query('event_rounds','id,name,round_order','competition_event_id',eventId.value),
   query('event_entries','id,house_id,team_name,school_id','competition_event_id',eventId.value)
  ])
  rounds.value=r.sort((a:any,b:any)=>(a.round_order||0)-(b.round_order||0))
  entries.value=en.filter((v:any)=>v.school_id===schoolId.value)
  await loadParticipants()
  await refreshRoundAvailability()
  if(availableRounds.value.length===1){roundId.value=availableRounds.value[0].id;await loadResults()}
 }catch(e:any){error.value=e.message||'Unable to load rounds'}finally{loading.value=false}
}
async function refreshRoundAvailability(){
 completedRoundIds.value=[]
 if(!rounds.value.length||!entries.value.length)return
 const {data,error:e}=await db.from('event_results').select('round_id,entry_id,published_at').in('round_id',rounds.value.map(r=>r.id))
 if(e)throw e
 const registered=new Set(entries.value.map(e=>e.id))
 completedRoundIds.value=rounds.value.filter(round=>{
  const records=(data||[]).filter(r=>r.round_id===round.id&&registered.has(r.entry_id))
  return records.length===registered.size&&new Set(records.map(r=>r.entry_id)).size===registered.size&&records.every(r=>!!r.published_at)
 }).map(r=>r.id)
}
async function loadResults(){
 resetRoundSave();results.value=[];form.entry_id=''
 if(!roundId.value)return
 try{results.value=await query('event_results','id,entry_id,placing_position,performance_value,status,points,published_at,record_badge','round_id',roundId.value);populateBatch();await loadJumpAttempts();snapshotJump();for(const result of results.value)roundSaveState.value[result.entry_id]='saved'}
 catch(e:any){error.value=e.message||'Unable to load results'}
}
const recordBaselines=ref<any[]>([]),recordCheckError=ref('')
async function loadRecordBaselines(){
 recordBaselines.value=[];recordCheckError.value=''
 const ev=selectedEvent.value
 if(!schoolId.value||!ev)return
 const {data,error:e}=await db.from('school_records').select('record_scope,performance_value').eq('school_id',schoolId.value).eq('event_definition_id',ev.event_definition_id).eq('age_group',ev.age_group).eq('division',ev.division).in('record_scope',['SR','ISR'])
 if(e){recordCheckError.value='Record benchmarks unavailable: '+e.message;return}
 recordBaselines.value=data||[]
}
function potentialRecords(row:{entry_id:string;performance_value:string;status:string}){
 if(row.status!=='valid'||!validPerformance(row.performance_value))return []
 return ['SR','ISR'].filter(scope=>{
  if(scope==='SR'&&batchPlace(row)!==1)return false
  const b=recordBaselines.value.find(x=>x.record_scope===scope)
  return b&&b.performance_value!=null&&(lowerIsBetter.value?Number(row.performance_value)<Number(b.performance_value):Number(row.performance_value)>Number(b.performance_value))
 })
}
const isLongJump=computed(()=>String(selectedEvent.value?.event_definitions?.name||'').trim().toLowerCase()==='long jump')
type JumpAttempt={status:'valid'|'foul'|'pass';distance:string}
const jumpAttempts=ref<Record<string,JumpAttempt[]>>({})
function jumpRows(entryId:string):JumpAttempt[]{if(!jumpAttempts.value[entryId])jumpAttempts.value[entryId]=Array.from({length:3},()=>({status:'valid',distance:''}));return jumpAttempts.value[entryId]}
const jumpSaveState=ref<Record<string,'saved'|'saving'|'error'|'editing'>>({})
const jumpSaveTimers=new Map<string,ReturnType<typeof setTimeout>>()
const jumpSaveVersions=new Map<string,number>()
function jumpSaveKey(entryId:string,index:number){return entryId+':'+index}
function jumpAttemptChanged(entryId:string,index:number){
 const key=jumpSaveKey(entryId,index)
 const version=(jumpSaveVersions.get(key)||0)+1
 jumpSaveVersions.set(key,version)
 jumpSaveState.value[key]='editing'
 const prior=jumpSaveTimers.get(key);if(prior)clearTimeout(prior)
 const attempt=jumpRows(entryId)[index]
 if(!roundId.value||roundPublished.value||!attempt||(attempt.status==='valid'&&!attempt.distance.trim()))return
 if(attempt.status==='valid'&&jumpMm(attempt.distance)===null)return
 const round=roundId.value
 const status=attempt.status
 const distance=status==='valid'?jumpMm(attempt.distance):null
 jumpSaveTimers.set(key,setTimeout(async()=>{
  if(jumpSaveVersions.get(key)!==version)return
  jumpSaveState.value[key]='saving'
  const {error:e}=await db.from('field_event_attempts').upsert({
   round_id:round,entry_id:entryId,attempt_number:index+1,status,distance_mm:distance
  },{onConflict:'round_id,entry_id,attempt_number'})
  if(jumpSaveVersions.get(key)!==version)return
  if(e){jumpSaveState.value[key]='error';return}
  // Persist the derived round result for publishing; attempts alone are not round results.
  const athlete=jumpRows(entryId)
  const best=athlete.filter(a=>a.status==='valid').map(a=>jumpMm(a.distance)).filter((n):n is number=>n!==null)
  const performance=best.length?Math.max(...best):null
  const currentRow=batchRows.value.find(r=>r.entry_id===entryId)
  const allAttemptsComplete=athlete.every(a=>a.status!=='valid'||jumpMm(a.distance)!==null)
  const selectedStatus=currentRow?.status||'valid'
  const resultStatus=selectedStatus==='valid'&&performance===null&&allAttemptsComplete?'nm':selectedStatus
  if(currentRow&&resultStatus==='nm')currentRow.status='nm'
  if(performance!==null||resultStatus!=='valid'){
   const {error:resultError}=await db.from('event_results').upsert({
    round_id:round,entry_id:entryId,status:resultStatus,
    performance_value:resultStatus==='valid'?performance:null,
    placing_position:resultStatus==='valid'?batchPlace(currentRow!):null,
    published_at:null
   },{onConflict:'round_id,entry_id'})
   if(jumpSaveVersions.get(key)!==version)return
   if(resultError){jumpSaveState.value[key]='error';return}
   const {data,error:refreshError}=await db.from('event_results').select('id,entry_id,placing_position,performance_value,status,points,published_at,record_badge').eq('round_id',round)
   if(jumpSaveVersions.get(key)!==version)return
   if(refreshError){jumpSaveState.value[key]='error';return}
   if(roundId.value===round&&data){
    results.value=data
    // Refresh draft placings for all completed competitors as their best distances change.
    const valid=data.filter(r=>r.status==='valid'&&r.performance_value!=null)
    for(const candidate of valid){
     const place=1+valid.filter(other=>other.entry_id!==candidate.entry_id&&(lowerIsBetter.value?Number(other.performance_value)<Number(candidate.performance_value):Number(other.performance_value)>Number(candidate.performance_value))).length
     if(candidate.placing_position!==place){
      const {error:placeError}=await db.from('event_results').update({placing_position:place}).eq('id',candidate.id).is('published_at',null)
      if(placeError){jumpSaveState.value[key]='error';return}
      candidate.placing_position=place
     }
    }
   }
  }
  jumpSaveState.value[key]='saved'
 },1000))
}
function resetJumpSaveState(){
 for(const timer of jumpSaveTimers.values())clearTimeout(timer)
 jumpSaveTimers.clear();jumpSaveVersions.clear();jumpSaveState.value={}
}
function jumpMm(value:string){const raw=String(value).trim();if(!/^\d+(?:\.\d{1,3})?$/.test(raw))return null;const mm=Math.round(Number(raw)*1000);return Number.isSafeInteger(mm)&&mm>0?mm:null}
function jumpBest(entryId:string){const distances=jumpRows(entryId).filter(a=>a.status==='valid').map(a=>jumpMm(a.distance)).filter((n):n is number=>n!==null);return distances.length?Math.max(...distances):null}
function updateJumpRow(row:{entry_id:string;performance_value:string;status:string}){if(!isLongJump.value)return;const best=jumpBest(row.entry_id);row.performance_value=best===null?'':String(best)}
async function loadJumpAttempts(){
 resetJumpSaveState()
 jumpAttempts.value={}
 if(!isLongJump.value||!roundId.value)return
 const {data,error:e}=await db.from('field_event_attempts').select('entry_id,attempt_number,status,distance_mm').eq('round_id',roundId.value)
 if(e)throw e
 for(const a of data||[]){const row=jumpRows(a.entry_id)[a.attempt_number-1];if(row){row.status=a.status;row.distance=a.distance_mm==null?'':(Number(a.distance_mm)/1000).toFixed(3);jumpSaveState.value[jumpSaveKey(a.entry_id,a.attempt_number-1)]='saved'}}
 for(const row of batchRows.value){
  updateJumpRow(row)
  if(row.status==='valid'&&jumpBest(row.entry_id)===null&&jumpRows(row.entry_id).every(a=>a.status!=='valid')){
   const existing=results.value.find(r=>r.entry_id===row.entry_id)
   if(existing?.status==='nm')row.status='nm'
  }
 }
 batchSnapshot.value=JSON.stringify(batchRows.value)
}
const jumpDirty=computed(()=>isLongJump.value&&JSON.stringify(jumpAttempts.value)!==jumpSnapshot.value)
const jumpSnapshot=ref('{}')
function snapshotJump(){jumpSnapshot.value=JSON.stringify(jumpAttempts.value)}
async function saveJumpAttempts(){
 if(!roundId.value)return
 // Update attempts without deleting the entire athlete's history first.
 // This prevents a failed insert from erasing previously saved jumps.
 for(const row of batchRows.value){
  const attempts=jumpRows(row.entry_id)
  const payload=attempts.flatMap((a,i)=>a.status==='valid'&&!a.distance.trim()?[]:[{round_id:roundId.value,entry_id:row.entry_id,attempt_number:i+1,status:a.status,distance_mm:a.status==='valid'?jumpMm(a.distance):null}])
  if(payload.length){const {error:e}=await db.from('field_event_attempts').upsert(payload,{onConflict:'round_id,entry_id,attempt_number'});if(e)throw e}
  const keep=new Set(payload.map(a=>a.attempt_number))
  for(let n=1;n<=3;n++)if(!keep.has(n)){
   const {error:e}=await db.from('field_event_attempts').delete().eq('round_id',roundId.value).eq('entry_id',row.entry_id).eq('attempt_number',n)
   if(e)throw e
  }
 }
}
type RoundResultInput={entry_id:string;performance_value:string;status:string;timeInput:string;fieldInput:string}
const batchRows=ref<RoundResultInput[]>([])
function onRoundTimeInput(row:RoundResultInput,event:Event){
 const input=event.target as HTMLInputElement
 row.timeInput=autoRaceTime(input.value)
 input.value=row.timeInput
 const milliseconds=parseRaceTime(row.timeInput)
 row.performance_value=milliseconds===null?'':String(milliseconds)
 queueRoundSave(row)
}
function onRoundFieldInput(row: RoundResultInput, event: Event) {
 const input = event.target as HTMLInputElement
 row.fieldInput = input.value
 const metres = input.valueAsNumber
 row.performance_value = Number.isFinite(metres) && metres >= 0.001 && !input.validity.stepMismatch
  ? String(Math.round(metres * 1000))
  : ''
 queueRoundSave(row)
}
const batchSnapshot=ref('')
const batchDirty=computed(()=>JSON.stringify(batchRows.value)!==batchSnapshot.value||jumpDirty.value)
// Standard auto-save for ordinary track/field rounds.
const roundSaveState=ref<Record<string,'editing'|'saving'|'saved'|'error'>>({})
const roundSaveTimers=new Map<string,ReturnType<typeof setTimeout>>()
const roundSaveVersions=new Map<string,number>()
function resetRoundSave(){
 for(const t of roundSaveTimers.values())clearTimeout(t)
 roundSaveTimers.clear();roundSaveVersions.clear();roundSaveState.value={}
}
function queueRoundSave(row:{entry_id:string;performance_value:string;status:string}){
 if(isLongJump.value){updateJumpRow(row);for(let i=0;i<3;i++)if(jumpSaveState.value[jumpSaveKey(row.entry_id,i)]==='saved')jumpAttemptChanged(row.entry_id,i);return}
 const key=row.entry_id,version=(roundSaveVersions.get(key)||0)+1
 roundSaveVersions.set(key,version);roundSaveState.value[key]='editing'
 const previous=roundSaveTimers.get(key);if(previous)clearTimeout(previous)
 if(!roundId.value||roundPublished.value||row.status==='valid'&&!validPerformance(row.performance_value))return
 const round=roundId.value,status=row.status,performance=status==='valid'?Number(row.performance_value):null
 roundSaveTimers.set(key,setTimeout(async()=>{
  if(roundSaveVersions.get(key)!==version)return
  roundSaveState.value[key]='saving'
  const {error:e}=await db.from('event_results').upsert({round_id:round,entry_id:key,status,performance_value:performance,placing_position:batchPlace(row),published_at:null},{onConflict:'round_id,entry_id'})
  if(roundSaveVersions.get(key)!==version)return
  roundSaveState.value[key]=e?'error':'saved'
  if(!e){
   const {data}=await db.from('event_results').select('id,entry_id,placing_position,performance_value,status,points,published_at,record_badge').eq('round_id',round)
   if(roundId.value===round&&data)results.value=data
  }
 },1000))
}
function populateBatch(){batchRows.value=entries.value.map(e=>{const r=results.value.find(v=>v.entry_id===e.id);return {entry_id:e.id,performance_value:r?.performance_value==null?'':String(r.performance_value),status:r?.status||'valid',timeInput:lowerIsBetter.value?formatRaceTime(r?.performance_value):'',fieldInput:fieldMeasurement.value&&r?.performance_value!=null?String(Number(r.performance_value)/1000):''}});batchSnapshot.value=JSON.stringify(batchRows.value)}
const validPerformance=(value:string)=>String(value??'').trim()!==''&&Number.isSafeInteger(Number(value))&&Number(value)>0
const batchReady=computed(()=>batchRows.value.length>0&&batchRows.value.every(r=>r.status!=='valid'||validPerformance(r.performance_value)))
function batchPlace(row:{entry_id:string;performance_value:string;status:string}){if(row.status!=='valid'||!validPerformance(row.performance_value))return null;return 1+batchRows.value.filter(r=>r.entry_id!==row.entry_id&&r.status==='valid'&&validPerformance(r.performance_value)&&(lowerIsBetter.value?Number(r.performance_value)<Number(row.performance_value):Number(r.performance_value)>Number(row.performance_value))).length}
function askBatchSave(){if(isLongJump.value){for(const row of batchRows.value){updateJumpRow(row);if(row.status==='valid'&&jumpRows(row.entry_id).some(a=>a.status==='valid'&&a.distance.trim()&&jumpMm(a.distance)===null)){error.value='Enter jump distances in metres, up to three decimal places (e.g. 4.250).';return}}}if(!isLongJump.value&&!batchReady.value){error.value='Enter a positive whole-number performance for each valid result, or select DNS, DNF or DQ.';return}if(roundPublished.value){error.value='Published results are read-only';return}error.value='';confirm.value=true}
async function saveBatch(){if(busy.value||!roundId.value)return;busy.value=true;confirm.value=false;error.value='';notice.value='';let saved=0
 try{if(isLongJump.value){for(const row of batchRows.value)updateJumpRow(row)}if(!isLongJump.value&&!batchReady.value)throw new Error('Complete all valid performances first')
 for(const row of batchRows.value){if(isLongJump.value&&row.status==='valid'&&!validPerformance(row.performance_value))continue;const old=results.value.find(r=>r.entry_id===row.entry_id);if(old?.published_at)throw new Error('Cannot change published results')
 const payload={round_id:roundId.value,entry_id:row.entry_id,status:row.status,performance_value:row.status==='valid'?Number(row.performance_value):null,placing_position:batchPlace(row),published_at:null}
 const r=old?await db.from('event_results').update(payload).eq('id',old.id).is('published_at',null):await db.from('event_results').insert(payload)
 if(r.error)throw r.error;saved++}
 if(isLongJump.value)await saveJumpAttempts();await loadResults();editingResults.value=false;notice.value=saved+' results saved as drafts. Incomplete Long Jump entries can be completed later before publishing.'
 }catch(e:any){error.value='Saved '+saved+' of '+batchRows.value.length+'. '+(e.message||'Save failed');await loadResults()}finally{busy.value=false}}
const unrecordedEntries=computed(()=>entries.value.filter(e=>!results.value.some(r=>r.entry_id===e.id)))
function editEntry(entry:any){
 if(!entry)return
 const result=results.value.find(r=>r.entry_id===entry.id)
 Object.assign(form,{entry_id:entry.id,performance_value:result?.performance_value==null?'':String(result.performance_value),status:result?.status||'valid'})
 notice.value='';error.value=''
}
function validate(){
 if(!roundId.value||!form.entry_id)throw new Error('Select a round and participant')
 if(form.status==='valid'&&(!form.performance_value||!/^\d+$/.test(form.performance_value)))throw new Error('Valid results require a whole-number performance value in the event measurement unit')
}
function askSave(){try{validate();error.value='';confirm.value=true}catch(e:any){error.value=e.message}}
async function save(){
 if(busy.value)return
 busy.value=true;confirm.value=false;error.value=''
 try{
  validate()
  const payload:any={round_id:roundId.value,entry_id:form.entry_id,status:form.status,placing_position:form.status==='valid'?placingPreview.value:null,performance_value:form.performance_value===''?null:Number(form.performance_value),published_at:selectedResult.value?.published_at||null}
  const old=selectedResult.value
  const r=old?await db.from('event_results').update(payload).eq('id',old.id):await db.from('event_results').insert(payload)
  if(r.error)throw r.error
  await loadResults()
  const ranked=results.value.filter(r=>r.status==='valid'&&r.performance_value!=null)
  for(const result of results.value){
   const position=result.status==='valid'&&result.performance_value!=null
    ?1+ranked.filter(v=>lowerIsBetter.value?Number(v.performance_value)<Number(result.performance_value):Number(v.performance_value)>Number(result.performance_value)).length
    :null
   if(result.placing_position!==position){
    const {error:rankError}=await db.from('event_results').update({placing_position:position}).eq('id',result.id)
    if(rankError)throw rankError
   }
  }
  await loadResults()
  const {data,error:e}=await db.from('competition_house_totals').select('competition_id,school_id,house_id,total_points,scored_results').eq('competition_id',competitionId.value)
  if(e)throw e
  totals.value=(data||[]).filter((v:any)=>v.school_id===schoolId.value)
  notice.value='Result saved successfully'
 }catch(e:any){error.value=e.message||'Unable to save result'}finally{busy.value=false}
}
async function publishRound(){
 if(publishing.value||!roundId.value||!allResultsEntered.value||roundPublished.value)return
 publishing.value=true;publishConfirm.value=false;error.value=''
 try{
  const {data:current,error:readError}=await db.from('event_results').select('id,entry_id,status,performance_value,placing_position,published_at').eq('round_id',roundId.value)
  if(readError)throw readError
  if(!current||current.length!==entries.value.length||!entries.value.every(e=>current.some(r=>r.entry_id===e.id)))throw new Error('Not every registered participant has a result. Refresh and review before publishing.')
  if(current.some(r=>r.status==='valid'&&r.performance_value==null))throw new Error('Some valid results have missing performances.')
  // Recalculate every placing from the persisted results before publishing.
  // Auto-saved individual attempts may have arrived in a different order.
  const ranked=current.filter(r=>r.status==='valid'&&r.performance_value!=null)
  for(const result of current){
   const position=result.status==='valid'
    ?1+ranked.filter(other=>other.entry_id!==result.entry_id&&(lowerIsBetter.value?Number(other.performance_value)<Number(result.performance_value):Number(other.performance_value)>Number(result.performance_value))).length
    :null
   if(result.placing_position!==position){
    const {error:placeError}=await db.from('event_results').update({placing_position:position}).eq('id',result.id).is('published_at',null)
    if(placeError)throw placeError
    result.placing_position=position
   }
  }
  const {data:competition,error:schemeError}=await db.from('competitions').select('scoring_scheme').eq('id',competitionId.value).single()
  if(schemeError)throw schemeError
  const placingPoints=competition?.scoring_scheme?.placing_points
  if(!Array.isArray(placingPoints))throw new Error('Competition placing points are not configured.')
  const timestamp=new Date().toISOString()
  for(const result of current.filter(r=>!r.published_at)){
   const points=result.status==='valid'&&result.placing_position!=null?Number(placingPoints[result.placing_position-1]??0):0
   const {error:publishError}=await db.from('event_results').update({published_at:timestamp,points}).eq('id',result.id).is('published_at',null)
   if(publishError)throw publishError
  }
  await loadResults()
  const {data:updatedTotals,error:totalsError}=await db.from('competition_house_totals').select('competition_id,school_id,house_id,total_points,scored_results').eq('competition_id',competitionId.value)
  if(totalsError)throw totalsError
  totals.value=(updatedTotals||[]).filter((t:any)=>t.school_id===schoolId.value)
  await refreshRoundAvailability()
  if(completedRoundIds.value.includes(roundId.value)){roundId.value='';results.value=[];batchRows.value=[];if(availableRounds.value.length===1){roundId.value=availableRounds.value[0].id;await loadResults()}}
  await loadSchedule()
  notice.value='Round results published and house points updated'
 }catch(e:any){error.value=e.message||'Unable to publish round results. Refresh to check progress before retrying.'}
 finally{publishing.value=false}
}
watch([schoolId,()=>route.query.competition],loadCompetitions,{immediate:true})
</script>
<template>
<div class="space-y-6">
 <header><div class="flex flex-wrap items-center justify-between gap-3"><h1 class="text-3xl font-extrabold">Event Day</h1><div v-if="['school_admin','platform_admin'].includes(schoolRole)" class="flex flex-wrap gap-2"><ScorerRoster :key="competitionId" :school="schoolId" :events="events.map(e=>({id:e.id,label:eventLabel(e)}))"/><NuxtLink :to="{path:'/school/score-entry',query:{school:schoolId}}" class="rounded-lg bg-blue-700 px-4 py-3 font-semibold text-white">Score Entry</NuxtLink></div></div><p class="mt-2 text-[var(--muted)]">Enter results, publish placings and monitor house points.</p></header>
 <p v-if="error" role="alert" class="rounded-xl border border-red-300 bg-red-50 p-4 text-red-700">{{error}}</p>
 <p v-if="notice" role="status" class="rounded-xl border border-green-300 bg-green-50 p-4 text-green-800">{{notice}}</p>
 <UiPanel>
 <div class="mb-4 flex items-center justify-between gap-3"><div><h2 class="text-lg font-bold">Event Day running order</h2><p class="text-xs text-[var(--muted)]">Scheduled times are set by the School Admin.</p></div><button type="button" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm" :disabled="!competitionId||loading||scheduleLoading" @click="loadSchedule">Refresh</button></div>
 <div v-if="activeCompetitions.length>1||(activeCompetitions.length===1&&!competitionId&&!loading)" class="mb-3 flex flex-wrap items-center gap-2">
  <label for="event-day-competition" class="text-sm font-semibold">Competition</label>
  <select id="event-day-competition" :value="competitionId" :disabled="loading||scheduleLoading" @change="chooseCompetition" class="rounded-lg border border-[var(--border)] bg-[var(--surface)] px-3 py-2 text-sm">
   <option value="" disabled>Choose an active competition</option>
   <option v-for="competition in activeCompetitions" :key="competition.id" :value="competition.id">{{competition.name}}</option>
  </select>
 </div>
 <p v-if="!competitionId&&!loading&&!activeCompetitions.length&&!error" class="text-sm">No active competition. Activate a competition to begin Event Day.</p>
 <p v-if="scheduleError" role="alert" class="text-sm text-red-600">{{scheduleError}}</p>
 <div v-if="scheduleDates.length>1||(scheduleDates.length===1&&hasUnscheduledRows)" class="mb-3 flex items-center gap-2">
  <label for="schedule-day" class="text-sm font-semibold">Day</label>
  <select id="schedule-day" v-model="scheduleDay" class="rounded-lg border border-[var(--border)] bg-[var(--surface)] px-3 py-2 text-sm">
   <option value="">All days</option>
   <option v-for="date in scheduleDates" :key="date" :value="date">{{formatScheduleDate(date)}}</option>
   <option v-if="hasUnscheduledRows" value="unscheduled">Unscheduled</option>
  </select>
 </div>
 <p v-if="scheduleLoading" class="text-sm">Loading running order…</p>
 <div v-else-if="competitionId" class="overflow-x-auto"><table class="w-full min-w-[560px] text-left text-sm"><thead class="bg-[var(--panel)]"><tr><th class="p-3">Date / time</th><th class="p-3">Event</th><th class="p-3">Venue</th><th class="p-3 text-center">Registered</th><th class="p-3">Round</th><th class="p-3">Status</th><th class="p-3 text-right">Action</th></tr></thead><tbody><tr v-for="row in scheduleView" :key="row.id" class="border-b border-[var(--border)]"><td class="p-3"><time v-if="row.scheduled_on" :datetime="row.scheduled_on" class="block whitespace-nowrap font-medium">{{formatScheduleDate(row.scheduled_on)}}</time><span>{{row.starts_at?String(row.starts_at).slice(0,5):'Unscheduled'}}</span></td><td class="p-3"><div class="flex items-center gap-2 font-semibold"><span v-if="row.registered_count>0 && heatReadiness[row.event_id] && row.status!=='Published'" class="inline-block h-3 w-3 shrink-0 rounded-full" :class="heatReadiness[row.event_id]==='ready'?'bg-green-500':heatReadiness[row.event_id]==='created'?'bg-blue-500':'bg-orange-400'" :title="heatReadiness[row.event_id]==='ready'?'All heats complete — ready for Finals':heatReadiness[row.event_id]==='created'?'Final created':'Heats not yet complete'" :aria-label="heatReadiness[row.event_id]==='ready'?'Ready for Finals':heatReadiness[row.event_id]==='created'?'Final created':'Heats incomplete'"></span>{{row.event_name}}</div><div class="mt-0.5 text-xs text-[var(--muted)]">{{[row.age_group,row.division].filter(Boolean).join(" · ")||"All ages"}}</div></td><td class="p-3">{{row.venue || '—'}}</td><td class="p-3 text-center"><span class="inline-flex min-w-9 justify-center rounded-lg border border-[var(--border)] px-2 py-1 font-semibold" :class="row.registered_count===0?'text-amber-600':'text-blue-600'">{{row.registered_count}}</span></td><td class="p-3">{{row.name}}</td><td class="p-3" :class="row.locked?'text-amber-600':['Published','Complete'].includes(row.status)?'text-green-600':'text-blue-600'">{{row.status}}</td><td class="p-3 text-right"><button v-if="row.supports_heats && row.needs_heats && row.registered_count > 0 && row.status !== 'Published'" type="button" title="Heats" aria-label="Heats" class="mr-2 inline-flex h-10 w-10 items-center justify-center rounded-lg border border-[var(--border)] text-blue-600 hover:bg-blue-50 focus-visible:outline focus-visible:outline-2 focus-visible:outline-blue-600" @click="previewHeats(events.find(e=>e.id===row.event_id))"><svg aria-hidden="true" xmlns="http://www.w3.org/2000/svg" class="h-5 w-5" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><line x1="10" x2="21" y1="6" y2="6"/><line x1="10" x2="21" y1="12" y2="12"/><line x1="10" x2="21" y1="18" y2="18"/><path d="M4 6h1v4"/><path d="M4 10h2"/><path d="M4 16c0-1 2-1 2 0 0 1-2 2-2 3h2"/></svg></button><button type="button"  :title="row.has_heat_allocations&&!row.is_final?'View heat results':'View results'" :aria-label="row.has_heat_allocations&&!row.is_final?'View heat results':'View results'" class="inline-flex h-10 w-10 items-center justify-center rounded-lg border border-[var(--border)] text-blue-600 hover:bg-blue-50 focus-visible:outline focus-visible:outline-2 focus-visible:outline-blue-600 disabled:opacity-40" :disabled="row.locked" @click="openScheduledRound(row)"><svg aria-hidden="true" xmlns="http://www.w3.org/2000/svg" class="h-5 w-5" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><path d="M14 2v6h6"/><path d="M8 17v-3M12 17v-6M16 17v-4"/></svg></button></td></tr></tbody></table><p v-if="!scheduleView.length" class="py-4 text-sm">{{scheduleDay ? "No event rounds for this day." : "No event rounds configured yet."}}</p></div>
 </UiPanel>
 <div v-if="heatDialog" class="fixed inset-0 z-[70] flex items-center justify-center bg-black/70 p-4" @click.self="heatDialog=false"><section role="dialog" aria-modal="true" aria-label="Heat allocation preview" class="max-h-[90vh] w-full max-w-3xl overflow-y-auto rounded-2xl bg-[var(--surface)] p-5 text-[var(--ink)] shadow-2xl"><div class="mb-3 flex items-center justify-between gap-3"><h2 class="text-xl font-bold">{{heatResultsOnly?'Heat results':'Heat allocation'}} · {{eventLabel(heatEvent)}}</h2><div class="flex items-center gap-2"><button v-if="heatResultsOnly&&finalResultsRow" type="button" class="rounded-lg border px-3 py-2 text-sm" @click="backToFinalResults">Back to final</button><button type="button" title="Close" aria-label="Close heat preview" class="rounded-lg border px-3 py-2" @click="heatDialog=false">✕</button></div></div><p v-if="!heatResultsOnly" class="mb-4 text-sm text-[var(--muted)]">{{heatSaved?'Saved heat and lane allocations.':'Review the proposed heat allocation, then save it.'}} {{heatLaneCount}} lanes per heat. Heat result entry and final qualification will follow in the next stage.</p><p v-if="heatLoading">Loading participants…</p><p v-else-if="heatError" role="alert" class="text-red-600">{{heatError}}</p><p v-else-if="heatCapacityMessage" role="alert" class="text-amber-700">{{heatCapacityMessage}}</p><p v-else-if="!heatEntries.length">No registered participants.</p><div v-else class="space-y-4"><div v-if="!heatResultsOnly" v-for="(group,i) in displayedHeatGroups" :key="i" class="rounded-lg border border-[var(--border)] p-3"><h3 class="mb-2 font-bold">Heat {{i+1}} · {{group.length}} participants<span v-if="group.length<heatLaneCount"> · {{heatLaneCount-group.length}} empty {{heatLaneCount-group.length===1?"lane":"lanes"}}</span></h3><table class="w-full text-left text-sm"><thead><tr><th class="py-1">Lane</th><th>Student</th><th>House</th></tr></thead><tbody><tr v-for="person in group" :key="person.lane" class="border-t border-[var(--border)]"><td class="py-2">{{person.lane}}</td><td>{{person.name}}</td><td>{{person.house}}</td></tr></tbody></table></div><div v-if="heatSaved" class="space-y-3"><div v-if="heatResultsComplete&&!(heatResultsOnly&&finalResultsRow)" class="rounded-lg border border-[var(--border)] p-3"><div class="flex flex-wrap items-center justify-between gap-2"><h4 class="font-bold">{{finalCreated?'Confirmed Final lineup':'Final lineup preview'}} ({{finalCreated?finalRows.length:heatQualifiers.length}} qualifiers)</h4><button v-if="!finalCreated" type="button" :disabled="finalSaving||heatQualifiers.length>heatLaneCount" class="rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40" @click="createFinal">{{finalSaving?'Creating…':'Confirm Finalists & Create Final'}}</button><span v-else class="text-sm font-semibold text-green-600">Final created</span></div><p v-if="finalError" role="alert" class="my-2 text-sm text-red-600">{{finalError}}</p><p v-if="finalNotice" role="status" class="my-2 text-sm text-green-600">{{finalNotice}}</p><p v-if="finalNeedsReview" role="alert" class="my-2 rounded-lg border border-amber-400 p-3 text-sm text-amber-900">Heat results have changed since this Final was created. Review the lineup before entering or saving Final results.</p><p class="mb-2 text-xs text-[var(--muted)]">Top two from each heat plus fastest remaining runners. {{finalCreated?'Final lanes are confirmed.':'Confirm the qualifiers to assign Final lanes.'}}</p><div v-if="!finalCreated" class="overflow-x-auto"><table class="w-full text-left text-sm"><thead><tr class="border-b border-[var(--border)] text-xs"><th class="py-2">Final lane*</th><th>Student</th><th>Heat time</th><th>Qualified by</th></tr></thead><tbody><tr v-for="(r,i) in heatQualifiers" :key="r.entry_id" class="border-b border-[var(--border)]"><td class="py-2">{{i+1<=heatLaneCount?i+1:'TBD'}}</td><td>{{displayedHeatGroups.flat().find(p=>p.entry_id===r.entry_id)?.name||'Runner'}}</td><td>{{formatRaceTime(r.performance_value)}}</td><td>{{r.method}}</td></tr></tbody></table></div><p v-if="!finalCreated" class="mt-2 text-xs text-[var(--muted)]">*Preview lane numbers are placeholders, not official lane assignments.</p><div v-if="finalCreated" class="mt-3 space-y-3"><h5 class="font-semibold">Enter Final results</h5><p class="text-xs text-[var(--muted)]">Final times use M:SS:HH. Final placings are based on these times, not the heats.</p><div class="overflow-x-auto"><table class="w-full text-left text-sm"><thead><tr class="border-b"><th class="p-2">Lane</th><th>Runner</th><th>Heat time</th><th>Final status</th><th>Final time</th><th>Place</th></tr></thead><tbody><tr v-for="f in finalRows" :key="f.entry_id" class="border-b"><td class="p-2">{{f.lane_number}}</td><td>{{displayedHeatGroups.flat().find(p=>p.entry_id===f.entry_id)?.name||'Runner'}}</td><td>{{formatRaceTime(f.qualifying_time_ms)}}</td><td><select v-model="f.status" @change="queueRaceSave('final',f.entry_id)" :disabled="finalNeedsReview||finalPublished" class="rounded border p-2"><option :value="null">Not run</option><option value="valid">Valid</option><option value="dns">DNS</option><option value="dnf">DNF</option><option value="dq">DQ</option></select></td><td><input :value="f.final_time_input||''" @input="onFinalTimeInput(f,$event)" type="text" inputmode="numeric" :disabled="f.status!=='valid'||finalNeedsReview||finalPublished" placeholder="0:14:52" class="w-28 rounded border p-2"/><span v-if="raceSaveLabel('final',f.entry_id)==='saved'" class="ml-1 text-xs text-green-600">● Saved</span><span v-else-if="raceSaveLabel('final',f.entry_id)==='saving'" class="ml-1 text-xs text-amber-600">Saving…</span><span v-else-if="raceSaveLabel('final',f.entry_id)==='error'" class="ml-1 text-xs text-red-600">Not saved</span></td><td>{{finalPlace(f)??'—'}}</td></tr></tbody></table></div><p v-if="finalComplete" class="text-sm font-semibold text-green-600">{{finalPublished?'Final published — results locked':'All Final results saved'}}</p><div v-if="finalComplete&&!finalPublished">
 <div v-if="confirmFinalPublish" class="space-y-3 rounded-lg border border-[var(--border)] p-3">
  <p class="text-sm">Publishing locks the final results and awards house points.</p>
  <div class="flex flex-wrap gap-2">
   <button type="button" class="rounded-lg border border-[var(--border)] px-4 py-2 text-sm" @click="confirmFinalPublish=false">Cancel</button>
   <button type="button" :disabled="finalSaving||finalNeedsReview" class="rounded-lg bg-green-700 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40" @click="publishFinalResults">Confirm and publish</button>
  </div>
 </div>
 <button v-else type="button" :disabled="finalSaving||finalNeedsReview" class="rounded-lg bg-green-700 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40" @click="confirmFinalPublish=true">{{finalSaving?'Publishing…':'Publish Final Results & Award Points'}}</button>
</div></div></div><h3 class="text-lg font-bold">Enter heat results</h3><p class="text-sm text-[var(--muted)]">Enter times as minutes:seconds:hundredths (M:SS:HH), for example 0:14:52 or 1:35:98. Times are stored as milliseconds automatically. DNS, DNF and DQ do not require a time.</p><p v-if="heatRecordError" class="text-xs text-red-600">{{heatRecordError}}</p><p v-else-if="!heatRecordBaselines.some(b=>b.record_scope==='SR')" role="status" class="rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm text-amber-950">The best eligible published result sets the first school record for this event, age group and division. ISR badges require an inter-school benchmark.</p><div v-if="!simultaneousHeatEntry" class="flex flex-wrap items-center gap-3"><label for="active-heat-results" class="text-sm font-semibold">Race / Heat</label><select id="active-heat-results" v-model.number="activeHeatIndex" @change="heatResultsNotice='';heatError=''" class="rounded-md border border-[var(--border)] bg-[var(--surface)] p-2 text-sm"><option v-for="(group,i) in displayedHeatGroups" :key="i" :value="i">Heat {{i+1}} · {{group.length}} runners {{heatComplete(i)?'(Saved)':'(Awaiting results)'}}</option></select><span class="text-sm text-[var(--muted)]">{{savedHeatCount}} of {{displayedHeatGroups.length}} heats saved</span></div><div v-for="(group,heatIndex) in (simultaneousHeatEntry?displayedHeatGroups:[currentHeat])" :key="heatIndex" class="rounded-lg border border-[var(--border)] p-3"><h4 class="mb-2 font-semibold">Heat {{simultaneousHeatEntry?heatIndex+1:activeHeatIndex+1}}</h4><div class="hidden grid-cols-[minmax(0,1fr)_110px_125px_60px_110px] gap-2 text-xs font-semibold text-[var(--muted)] sm:grid"><span>Student / lane</span><span>Status</span><span>Time</span><span>Place</span><span>Records</span></div><div v-for="person in group" :key="person.entry_id" class="grid grid-cols-1 items-center gap-2 border-t border-[var(--border)] py-2 sm:grid-cols-[minmax(0,1fr)_110px_125px_60px_110px]"><div class="min-w-0 text-sm"><div class="font-medium">{{person.name}} <span class="text-xs text-[var(--muted)]">· Lane {{person.lane}}</span></div></div><select :disabled="finalPublished" :value="heatResultRows[person.entry_id]?.status||'valid'" @change="heatResultRows[person.entry_id]={status:($event.target as HTMLSelectElement).value,performance_value:heatResultRows[person.entry_id]?.performance_value||''};queueRaceSave('heat',person.entry_id)" class="rounded-md border border-[var(--border)] bg-[var(--surface)] p-2 text-sm"><option value="valid">Valid</option><option value="dns">DNS</option><option value="dnf">DNF</option><option value="dq">DQ</option></select><input type="text" inputmode="numeric" placeholder="0:14:52" :aria-label="'Time for '+person.name" :disabled="finalPublished||(heatResultRows[person.entry_id]?.status||'valid')!=='valid'" :value="heatResultRows[person.entry_id]?.performance_value||''" @input="onHeatTimeInput(person.entry_id,$event)" class="w-full rounded-md border border-[var(--border)] bg-[var(--surface)] p-2 text-sm disabled:opacity-40"/><span v-if="raceSaveLabel('heat',person.entry_id)==='saved'" class="text-xs text-green-600">● Saved</span><span v-else-if="raceSaveLabel('heat',person.entry_id)==='saving'" class="text-xs text-amber-600">Saving…</span><span v-else-if="raceSaveLabel('heat',person.entry_id)==='error'" class="text-xs text-red-600">Not saved</span><div class="text-sm font-bold"><span class="sm:hidden text-xs font-normal text-[var(--muted)]">Place: </span>{{heatPlace(person.entry_id)??'—'}}</div><div class="flex flex-wrap gap-1"><span v-for="scope in heatRecordBadges(person.entry_id)" :key="scope" class="rounded px-2 py-1 text-xs font-semibold" :class="scope==='SR'?'bg-amber-100 text-amber-900':'bg-violet-100 text-violet-900'">{{scope==='SR'?'SR':'ISR Standard'}}</span><span v-if="!heatRecordBadges(person.entry_id).length" class="text-xs text-[var(--muted)]">—</span></div></div></div><div class="flex flex-wrap items-center justify-between gap-3"><p v-if="heatResultsNotice" role="status" class="text-sm text-green-600">{{heatResultsNotice}}</p></div></div><div class="flex justify-end gap-3"><span v-if="heatSaved" class="text-sm font-semibold text-green-600">Allocations saved</span><button v-else type="button" :disabled="heatSaving" class="rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40" @click="saveHeats">{{heatSaving?'Saving…':'Save heat allocations'}}</button></div></div></section></div>
 <div v-if="resultsDialog" class="fixed inset-0 z-[60] flex items-center justify-center bg-black/70 p-3 sm:p-6" @click.self="closeScheduledRound"><section role="dialog" aria-modal="true" aria-label="Event results" class="flex max-h-[94vh] w-full max-w-6xl flex-col overflow-hidden rounded-2xl bg-[var(--surface)] text-[var(--ink)] shadow-2xl"><header class="flex shrink-0 items-center justify-between border-b border-[var(--border)] px-5 py-4"><div><h2 class="text-xl font-bold">{{eventLabel(selectedEvent)}} · {{selectedRound?.name}}</h2></div><div class="flex flex-wrap items-center justify-end gap-2"><button v-if="finalResultsRow" type="button" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm font-semibold" @click="openFinalHeatHistory">View heat results</button><button type="button" aria-label="Close results" title="Close" class="rounded-lg border px-3 py-2" @click="closeScheduledRound">✕</button></div></header><div class="min-h-0 overflow-y-auto p-4 sm:p-6">
 <div v-if="roundId" class="space-y-4"><div class="flex flex-wrap items-center justify-between gap-3"><p class="text-sm text-[var(--muted)]">{{roundPublished?'Published results are read-only.':editingResults?'Enter or edit draft results below.':'Review saved results or switch to editing without leaving this window.'}}</p><button v-if="!roundPublished && !editingResults" type="button" title="Enter or edit results" aria-label="Enter or edit results" class="rounded-lg border border-[var(--border)] px-4 py-2 text-sm font-semibold text-blue-600" @click="editingResults=true"><span class="inline-flex items-center gap-2"><svg aria-hidden="true" xmlns="http://www.w3.org/2000/svg" class="h-4 w-4" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><path d="M14 2v6h6"/><path d="M12 18h6"/><path d="m15 13 3 3-3 3"/></svg>Enter / Edit Results</span></button></div>
 <UiPanel v-if="editingResults">
  <div class="mb-3 flex flex-wrap items-center justify-between gap-3"><div><h2 class="text-lg font-bold">Enter round results</h2><p class="text-xs text-[var(--muted)]">{{selectedRound?.name}} · {{results.length}}/{{entries.length}} saved</p></div><div class="flex gap-2"><button type="button" class="rounded-lg border border-[var(--border)] px-3 py-2 text-sm" :disabled="busy" @click="populateBatch">Reset</button><button v-if="false" type="button" class="rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40" :disabled="busy||roundPublished||!batchDirty" @click="askBatchSave">{{busy?'Saving…':'Save all results'}}</button></div></div>
  <div class="overflow-x-auto rounded-lg border border-[var(--border)]"><table class="w-full min-w-[490px] text-left text-sm"><thead class="bg-[var(--panel)] text-xs"><tr><th class="px-3 py-2">Student / team</th><th class="px-2 py-2">House</th><th v-if="isLongJump" class="px-2 py-2">Jump attempts (metres)</th><th class="px-2 py-2">{{isLongJump?'Best (mm)':'Performance'}}</th><th class="px-2 py-2">Status</th><th class="px-2 py-2">Place</th><th class="px-2 py-2">Records</th></tr></thead><tbody><tr v-for="row in batchRows" :key="row.entry_id" class="border-t border-[var(--border)]"><td class="px-3 py-1.5 font-medium">{{entryName(entries.find(e=>e.id===row.entry_id))}}</td><td class="px-2 py-1.5 text-xs">{{houseName(entries.find(e=>e.id===row.entry_id)?.house_id)}}</td><td v-if="isLongJump" class="px-2 py-1.5"><div class="flex flex-wrap gap-2"><label v-for="(attempt,i) in jumpRows(row.entry_id)" :key="i" class="flex min-w-24 flex-col gap-1 text-xs"><span>Attempt {{i+1}}</span><select v-model="attempt.status" :disabled="roundPublished||row.status!=='valid'" class="rounded border border-[var(--border)] bg-[var(--surface)] p-1" @change="updateJumpRow(row);jumpAttemptChanged(row.entry_id,i)"><option value="valid">Jump</option><option value="foul">Foul</option><option value="pass">Pass</option></select><input v-if="attempt.status==='valid'" v-model="attempt.distance" type="text" inputmode="decimal" placeholder="4.250" :disabled="roundPublished||row.status!=='valid'" class="w-24 rounded border border-[var(--border)] bg-[var(--surface)] p-1" @input="updateJumpRow(row);jumpAttemptChanged(row.entry_id,i)"/><span v-if="jumpSaveState[jumpSaveKey(row.entry_id,i)]==='saved'" class="text-green-600" title="Saved to database" aria-label="Saved">● Saved</span><span v-else-if="jumpSaveState[jumpSaveKey(row.entry_id,i)]==='saving'" class="text-amber-600">Saving…</span><span v-else-if="jumpSaveState[jumpSaveKey(row.entry_id,i)]==='error'" class="text-red-600" title="Save failed; edit to retry">● Not saved</span></label></div></td><td class="px-2 py-1.5"><input v-if="lowerIsBetter" :value="row.timeInput" @input="onRoundTimeInput(row,$event)" type="text" inputmode="numeric" :disabled="roundPublished||row.status!=='valid'" :aria-label="'Time for '+entryName(entries.find(e=>e.id===row.entry_id))" class="w-28 rounded-md border border-[var(--border)] bg-[var(--surface)] px-2 py-1.5 disabled:opacity-40" placeholder="0:48:32"/><input v-else-if="fieldMeasurement" :value="row.fieldInput" @input="onRoundFieldInput(row,$event)" type="number" inputmode="decimal" min="0.001" step="0.001" :disabled="isLongJump||roundPublished||row.status!=='valid'" :aria-label="fieldMeasurement+' in metres for '+entryName(entries.find(e=>e.id===row.entry_id))" class="w-28 rounded-md border border-[var(--border)] bg-[var(--surface)] px-2 py-1.5 disabled:opacity-40" :placeholder="fieldMeasurement+' (m)'"/><input v-else v-model="row.performance_value" @input="queueRoundSave(row)" type="number" min="1" step="1" :disabled="isLongJump||roundPublished||row.status!=='valid'" :aria-label="'Performance for '+entryName(entries.find(e=>e.id===row.entry_id))" class="w-28 rounded-md border border-[var(--border)] bg-[var(--surface)] px-2 py-1.5 disabled:opacity-40" placeholder="Value"/><span v-if="!isLongJump&&roundSaveState[row.entry_id]==='saved'" class="text-xs text-green-600">● Saved</span><span v-else-if="!isLongJump&&roundSaveState[row.entry_id]==='saving'" class="text-xs text-amber-600">Saving…</span><span v-else-if="!isLongJump&&roundSaveState[row.entry_id]==='error'" class="text-xs text-red-600">Not saved</span></td><td class="px-2 py-1.5"><select v-model="row.status" @change="queueRoundSave(row)" :disabled="roundPublished" :aria-label="'Status for '+entryName(entries.find(e=>e.id===row.entry_id))" class="w-24 rounded-md border border-[var(--border)] bg-[var(--surface)] px-2 py-1.5"><option value="valid">Valid</option><option value="dns">DNS</option><option value="dnf">DNF</option><option value="dq">DQ</option><option v-if="isLongJump" value="nm">No Mark (NM)</option></select></td><td class="px-2 py-1.5 font-bold">{{batchPlace(row)??'—'}}</td><td class="px-2 py-1.5"><div class="flex flex-wrap gap-1"><span v-for="scope in potentialRecords(row)" :key="scope" class="rounded px-2 py-1 text-xs font-semibold" :class="scope==='SR'?'bg-amber-100 text-amber-900':'bg-violet-100 text-violet-900'">{{scope==='ISR'?'ISR Standard':'SR'}}</span><span v-if="!potentialRecords(row).length" class="text-xs text-[var(--muted)]">—</span></div></td></tr></tbody></table></div>
  <p v-if="recordCheckError" role="alert" class="mt-2 text-xs text-red-600">{{recordCheckError}}</p><p v-else class="mt-2 text-xs text-[var(--muted)]">SR appears for first place (including ties); ISR Standard appears for every performance beating the saved interschool benchmark, regardless of placing or competition type. These are provisional; official ISR recognition requires verification. <span v-if="!recordBaselines.length">The best eligible published result can set the first school record.</span></p><p v-if="!entries.length" class="mt-3 text-sm text-[var(--muted)]">Register participants to enter results.</p><p class="mt-2 text-xs text-[var(--muted)]">{{lowerIsBetter?'Enter times as minutes:seconds:hundredths, for example 0:48:32.':'Enter millimetres for distance.'}} Placings calculate automatically.</p>
 </UiPanel>
 <UiPanel><div class="flex flex-wrap items-center justify-between gap-3"><div><h2 class="text-lg font-bold">Round results</h2><p class="text-xs text-[var(--muted)]">{{results.length}}/{{roundEntrantCount}} saved · {{roundPublished?'Published':'Draft'}}</p></div><button type="button" class="rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white disabled:opacity-40" :disabled="!allResultsEntered||roundPublished||publishing||(isLongJump?Object.values(jumpSaveState).some(x=>x==='editing'||x==='saving'||x==='error'):Object.values(roundSaveState).some(x=>x==='editing'||x==='saving'||x==='error'))" @click="publishConfirm=true">{{roundPublished?'Results published':'Publish Results'}}</button></div><p v-if="isLongJump&&Object.values(jumpSaveState).some(x=>x==='editing'||x==='saving'||x==='error')" class="mt-2 text-xs text-amber-700">Wait for all attempts to show Saved before publishing.</p><p v-else-if="!isLongJump&&Object.values(roundSaveState).some(x=>x==='editing'||x==='saving'||x==='error')" class="mt-2 text-xs text-amber-700">Wait for results to finish saving before publishing.</p><p v-if="isLongJump&&batchRows.some(r=>r.status==='valid'&&!validPerformance(r.performance_value))" class="mt-2 text-xs text-amber-700">Every valid competitor needs a measured jump. Three completed passes or fouls are recorded as No Mark (NM).</p><div class="mt-3 flex flex-wrap gap-2 text-xs"><span v-for="r in sortedRoundResults" :key="r.id" class="rounded-md border border-[var(--border)] px-2 py-1">{{r.placing_position??'—'}} · {{entryName(entries.find(e=>e.id===r.entry_id))}} <span v-if="roundPerformance(r)">· {{roundPerformance(r)}}</span> <strong v-if="r.record_badge" class="rounded px-1" :class="r.record_badge==='SR'?'bg-[#C99700] text-[#1F1700]':'bg-violet-100 text-violet-900'">{{r.record_badge}}</strong> · {{r.points||0}} pts</span></div></UiPanel>
 </div>
 <UiPanel v-if="competitionId"><h2 class="mb-4 text-xl font-bold">House leaderboard</h2><p v-if="!orderedTotals.length" class="text-[var(--muted)]">House points will appear when valid results are published.</p><div v-for="(t,i) in orderedTotals" :key="t.house_id" class="flex items-center justify-between border-b border-[var(--border)] py-3"><div class="flex items-center gap-3"><strong>{{i+1}}</strong><span class="h-4 w-4 rounded-full" :style="{background:houses.find(h=>h.id===t.house_id)?.colour||'#64748b'}"/><span>{{houseName(t.house_id)}}</span></div><strong>{{t.total_points}} points</strong></div></UiPanel>
 <div v-if="roundDialog" class="fixed inset-0 z-[65] grid place-items-center bg-black/65 p-4"><section role="dialog" aria-modal="true" aria-label="Round settings" class="w-full max-w-md rounded-2xl bg-[var(--surface)] p-6 text-[var(--ink)] shadow-xl">
  <h2 class="mb-4 text-xl font-bold">{{editingRound?'Edit round':'Add round'}}</h2>
  <form class="space-y-4" @submit.prevent="requestRoundSave">
   <label class="block font-semibold">Round name<input v-model="roundForm.name" maxlength="80" required class="mt-2 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3" placeholder="Final or Heat 1"/></label>
   <label class="block font-semibold">Round order<input v-model="roundForm.round_order" type="number" min="1" step="1" required class="mt-2 w-full rounded-lg border border-[var(--border)] bg-[var(--panel)] p-3"/></label>
   <div class="flex justify-between gap-2">
    <button v-if="editingRound" type="button" aria-label="Delete round" class="rounded-lg border border-red-500 px-3 py-2 text-red-500" @click="roundDeleteConfirm=true">Delete</button>
    <span v-else/>
    <div class="flex gap-2"><button type="button" aria-label="Cancel round changes" class="rounded-lg border border-[var(--border)] px-4 py-2" @click="roundDialog=false">Cancel</button><button type="submit" aria-label="Save round" class="rounded-lg bg-blue-600 px-4 py-2 text-white" :disabled="roundBusy">Save</button></div>
   </div>
  </form>
 </section></div>
 <div v-if="roundConfirm||roundDeleteConfirm" class="fixed inset-0 z-[80] grid place-items-center bg-black/70 p-4"><section role="alertdialog" aria-modal="true" class="w-full max-w-sm rounded-2xl bg-[var(--surface)] p-6 shadow-2xl">
  <h2 class="text-xl font-bold">{{roundDeleteConfirm?'Delete round?':'Save round?'}}</h2>
  <p class="mt-3 text-[var(--muted)]">{{roundDeleteConfirm?'Delete '+roundForm.name+'? This cannot be undone.':'Save '+roundForm.name+' for this event?'}}</p>
  <div class="mt-6 flex justify-end gap-3"><button type="button" aria-label="Cancel confirmation" class="rounded-lg border border-[var(--border)] px-4 py-2" @click="roundConfirm=false;roundDeleteConfirm=false">Cancel</button><button type="button" :aria-label="roundDeleteConfirm?'Confirm delete round':'Confirm save round'" :disabled="roundBusy" class="rounded-lg px-4 py-2 text-white" :class="roundDeleteConfirm?'bg-red-600':'bg-blue-600'" @click="roundDeleteConfirm?deleteRound():saveRound()">{{roundDeleteConfirm?'Delete':'Save'}}</button></div>
 </section></div>
 </div></section></div>
 <div v-if="publishConfirm" class="fixed inset-0 z-[80] grid place-items-center bg-black/70 p-4"><section role="alertdialog" aria-modal="true" aria-label="Publish round results" class="w-full max-w-md rounded-2xl bg-[var(--surface)] p-6 shadow-2xl"><h2 class="text-xl font-bold">Publish all round results?</h2><p class="mt-3 text-[var(--muted)]">This publishes all {{results.length}} results for {{selectedRound?.name}} and awards house points using the competition scoring scheme.</p><div class="mt-6 flex justify-end gap-3"><button type="button" class="rounded-lg border border-[var(--border)] px-4 py-2" @click="publishConfirm=false">Cancel</button><button type="button" class="rounded-lg bg-blue-600 px-4 py-2 font-semibold text-white" :disabled="publishing" @click="publishRound">Confirm publish</button></div></section></div>
 <div v-if="confirm" class="fixed inset-0 z-[70] grid place-items-center bg-black/70 p-4"><section role="alertdialog" aria-modal="true" class="w-full max-w-md rounded-2xl bg-[var(--surface)] p-6 shadow-2xl"><h2 class="text-xl font-bold">Save result?</h2><p class="mt-3 text-[var(--muted)]">Confirm saving all entered results as drafts. Publish separately when ready.</p><div class="mt-6 flex justify-end gap-3"><button type="button" aria-label="Cancel" class="rounded-xl border border-[var(--border)] px-4 py-2" @click="confirm=false">Cancel</button><button type="button" aria-label="Confirm save" :disabled="busy" class="rounded-xl bg-blue-600 px-4 py-2 text-white" @click="saveBatch">Confirm save</button></div></section></div>
</div>
</template>
