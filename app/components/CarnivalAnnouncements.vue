<script setup lang="ts">
const props = defineProps<{competition:string; event:string; boardEnabled:boolean}>()
const db=useSupabaseClient()
type Announcement = {id:string;event_id:string|null;kind:string;message:string;created_at:string}
const notices=ref<Announcement[]>([])
const text=ref('')
const kind=ref('update')
const eventOnly=ref(false)
const busy=ref(false)
const error=ref('')
const notice=ref('')
let request=0
async function call(extra:Record<string,string|null>={}) {
 const version=++request
 const competition=props.competition
 busy.value=true
 error.value=''
 try {
  const {data,error:failure}=await db.rpc('manage_carnival_announcements',{p_competition:competition,...extra})
  if(version!==request) return false
  if(failure) throw failure
  notices.value=(data??[]) as Announcement[]
  return true
 } catch(failure) {
  if(version===request)error.value=(failure as Error)?.message||'Unable to update announcements.'
  return false
 } finally { if(version===request)busy.value=false }
}
watch(()=>props.competition,()=>{
 notices.value=[]; text.value=''; notice.value=''; eventOnly.value=false
 void call()
},{immediate:true})
watch(()=>props.event,()=>{eventOnly.value=false})
async function post() {
 if (!props.boardEnabled || !text.value.trim() || busy.value) return
 if(await call({p_event:eventOnly.value?props.event:null,p_kind:kind.value,p_message:text.value.trim()})){
  text.value=''
  notice.value='Announcement posted.'
 }
}
async function withdraw(id:string) {
 if(busy.value) return
 if(await call({p_withdraw:id}))notice.value='Announcement withdrawn.'
}
</script>

<template>
  <UiPanel class="space-y-3">
    <h2 class="font-bold">Carnival announcements</h2>
    <p class="text-sm text-[var(--muted)]">Messages appear on the public scoreboard and relevant family views. Leave out student names and personal details.</p>
    <p v-if="!boardEnabled" class="text-sm">Enable the live scoreboard to post an announcement.</p>
    <form v-else class="space-y-3" @submit.prevent="post">
      <div class="flex flex-wrap items-center gap-4">
        <label class="text-sm">Type
          <select v-model="kind" class="rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2">
            <option value="update">Update</option><option value="delay">Delay</option><option value="venue">Venue change</option><option value="marshalling">Marshalling call</option>
          </select>
        </label>
        <label v-if="event" class="text-sm"><input v-model="eventOnly" type="checkbox"> Selected event only</label>
      </div>
      <label class="block text-sm">Public message
        <textarea v-model="text" maxlength="240" required class="mt-1 block w-full rounded-lg border border-[var(--border)] bg-[var(--surface)] p-2" />
      </label>
      <button type="submit" :disabled="busy||!text.trim()" class="min-h-11 rounded-lg bg-blue-700 px-3 text-sm font-semibold text-white disabled:opacity-50">Post announcement</button>
    </form>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
    <p v-if="notice" role="status" class="text-sm">{{ notice }}</p>
    <ul v-if="notices.length" class="divide-y divide-[var(--border)]">
      <li v-for="item in notices" :key="item.id" class="flex flex-wrap items-center justify-between gap-2 py-2 text-sm">
        <p><strong class="capitalize">{{ item.kind }}</strong> · {{ item.message }}</p>
        <button type="button" :disabled="busy" class="min-h-11 underline" @click="withdraw(item.id)">Withdraw</button>
      </li>
    </ul>
  </UiPanel>
</template>
