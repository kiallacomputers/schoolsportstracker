<script setup lang="ts">
type Recipient = {
 result_id:string; student_id:string; student_name:string; event_name:string; age_group:string|null
 division:string|null; record_scope:string; mark:string; achieved_on:string|null; can_email:boolean
}
const props=defineProps<{competition:string}>()
const db=useSupabaseClient()
const records=ref<Recipient[]>([])
const selected=ref<string[]>([])
const accepted=ref<string[]>([])
const loading=ref(true)
const sending=ref(false)
const confirming=ref(false)
const signer=ref('')
const schoolLogo=ref<File>()
const primaryColour=ref('#142a45')
const accentColour=ref('#ad8745')
const downloading=ref(false)
const downloadError=ref('')
const error=ref('')
const notice=ref('')
const key=(record:Recipient)=>[record.result_id,record.student_id,record.record_scope].join(':')
const chosen=computed(()=>records.value.filter(r=>selected.value.includes(key(r))&&r.can_email&&!accepted.value.includes(key(r))))
const dateFormat=new Intl.DateTimeFormat('en-AU',{day:'numeric',month:'short',year:'numeric',timeZone:'UTC'})

async function headers(){
 const {data:{session}}=await db.auth.getSession()
 if(!session?.access_token)throw new Error('Please sign in again')
 return {Authorization:'Bearer '+session.access_token}
}
async function loadRecords(){
 loading.value=true
 error.value=''
 try{
  const response=await $fetch<{records:Recipient[]}>('/api/schools/record-certificates',{
   method:'POST',headers:await headers(),body:{competition:props.competition},
  })
  records.value=response.records
 }catch(failure:any){error.value=failure?.data?.statusMessage||failure.message||'Could not load records'}
 finally{loading.value=false}
}
async function sendSelected(){
 if(sending.value||!chosen.value.length)return
 confirming.value=false
 sending.value=true
 error.value=''
 notice.value=''
 let count=0
 const failures:string[]=[]
 try{
  const auth=await headers()
  for(const record of chosen.value){
   try{
    await $fetch('/api/schools/record-certificates',{
     method:'POST',headers:auth,retry:0,body:{competition:props.competition,result:record.result_id,
      student:record.student_id,scope:record.record_scope},
    })
    accepted.value.push(key(record))
    selected.value=selected.value.filter(id=>id!==key(record))
    count++
   }catch(failure:any){
    failures.push(record.student_name + ' · ' + record.event_name + ' — ' +(failure?.data?.statusMessage||'Email request failed'))
   }
  }
  if(count)notice.value=count+' '+(count===1?'certificate':'certificates')+' accepted for sending.'
  if(failures.length)error.value=failures.join('\n')
 }catch(failure:any){error.value=failure.message||'Could not send certificates'}
 finally{sending.value=false}
}
function selectLogo(event:Event){
 schoolLogo.value=(event.target as HTMLInputElement).files?.[0]
}
async function downloadCertificates(){
 if(!signer.value.trim()||downloading.value||!records.value.length)return
 downloading.value=true
 downloadError.value=''
 try{
  let logo:string|undefined
  if(schoolLogo.value){
   if(schoolLogo.value.size>500*1024)throw new Error('Choose a logo under 500 KB')
   const reader=new FileReader()
   logo=await new Promise<string>((resolve,reject)=>{
    reader.onload=()=>resolve(String(reader.result).split(',')[1]||'')
    reader.onerror=()=>reject(new Error('Could not read the school logo'))
    reader.readAsDataURL(schoolLogo.value!)
   })
  }
  const pdf=await $fetch<Blob>('/api/schools/record-certificates',{
   method:'POST',headers:await headers(),responseType:'blob',body:{competition:props.competition,download:true,signer:signer.value,logo,primary:primaryColour.value,accent:accentColour.value},
  })
  const url=URL.createObjectURL(pdf)
  const link=document.createElement('a')
  link.href=url
  link.download='SportsTracker Record Certificates.pdf'
  document.body.appendChild(link)
  link.click()
  link.remove()
  window.setTimeout(()=>URL.revokeObjectURL(url),1000)
 }catch(failure:any){downloadError.value=failure?.data?.statusMessage||failure.message||'Could not download certificates'}
 finally{downloading.value=false}
}
onMounted(loadRecords)
</script>

<template>
 <UiPanel>
  <h2 class="mb-3 text-xl font-bold">New records from this competition</h2>
  <p v-if="loading" role="status">Loading records…</p>
  <p v-if="error" role="alert" class="mb-3 whitespace-pre-line text-sm text-red-600">{{error}}</p>
  <p v-if="notice" role="status" class="mb-3 text-sm text-green-600">{{notice}}</p>
  <p v-if="!loading&&!records.length&&!error" class="text-sm text-[var(--muted)]">No verified records were set in this competition.</p>
  <div v-if="records.length" class="space-y-3">
   <label v-for="record in records" :key="key(record)" class="flex items-start gap-3 rounded-lg border border-[var(--border)] p-3">
    <input v-model="selected" :value="key(record)" type="checkbox" class="mt-1" :disabled="sending||confirming||!record.can_email||accepted.includes(key(record))">
    <span class="flex-1">
     <strong>{{record.student_name}}</strong>
     <span class="block text-sm">{{[record.event_name,record.age_group,record.division,record.record_scope,record.mark].filter(Boolean).join(' · ')}}</span>
     <time v-if="record.achieved_on" :datetime="record.achieved_on" class="text-sm text-[var(--muted)]">{{dateFormat.format(new Date(record.achieved_on+'T00:00:00Z'))}}</time>
     <span v-if="!record.can_email" class="block text-sm text-[var(--muted)]">No student email address</span>
     <span v-else-if="accepted.includes(key(record))" class="block text-sm text-green-600">Accepted for sending</span>
    </span>
   </label>
   <form class="space-y-3 rounded-lg border border-[var(--border)] p-3" @submit.prevent="downloadCertificates">
    <label class="block text-sm font-semibold">Certificate signer
     <input v-model.trim="signer" type="text" maxlength="100" required class="mt-1 block w-full max-w-sm rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2">
    </label>
    <label class="block text-sm font-semibold">School logo (optional)
     <input type="file" accept="image/png,image/jpeg" class="mt-1 block w-full text-sm" @change="selectLogo">
    </label>
    <div class="flex flex-wrap gap-4">
     <label class="flex items-center gap-2 text-sm font-semibold">Banner colour <input v-model="primaryColour" type="color"></label>
     <label class="flex items-center gap-2 text-sm font-semibold">Accent colour <input v-model="accentColour" type="color"></label>
    </div>
    <p class="text-sm text-[var(--muted)]">Download one PDF with a page for each certificate.</p>
    <p v-if="downloadError" role="alert" class="text-sm text-red-600">{{downloadError}}</p>
    <button type="submit" :disabled="downloading||!signer.trim()" class="rounded-lg border border-[var(--border)] px-4 py-2 font-semibold disabled:opacity-50">
     {{downloading?'Preparing certificates…':'Download all certificates'}}
    </button>
   </form>
   <div v-if="confirming" class="space-y-3 rounded-lg border border-[var(--border)] p-3">
    <p>Email {{chosen.length}} {{chosen.length===1?'certificate':'certificates'}} to the selected students?</p>
    <div class="flex flex-wrap gap-3">
     <button type="button" class="rounded-lg border border-[var(--border)] px-4 py-2" @click="confirming=false">Cancel</button>
     <button type="button" class="rounded-lg bg-blue-700 px-4 py-2 font-semibold text-white" @click="sendSelected">Confirm and send</button>
    </div>
   </div>
   <button v-else type="button" :disabled="!chosen.length||sending" class="rounded-lg bg-blue-700 px-4 py-2 font-semibold text-white disabled:opacity-50" @click="confirming=true">
    {{sending?'Sending…':'Send selected certificates'}}
   </button>
  </div>
 </UiPanel>
</template>
