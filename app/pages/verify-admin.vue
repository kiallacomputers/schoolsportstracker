<script setup lang="ts">
definePageMeta({ layout: false })
useHead({title:'Administrator verification | SportsTracker',meta:[{name:'robots',content:'noindex'}]})
const db = useSupabaseClient()
const route = useRoute()
const ready = ref(false)
const error = ref('')
async function check(){
  ready.value = false
  error.value = ''
  try {
    const {data:{user}} = await db.auth.getUser()
    if (!user) return navigateTo('/login',{replace:true})
    const {data,error:failure} = await db.rpc('sst_admin_mfa_required')
    if (failure || typeof data !== 'boolean') throw new Error()
    if (data) { ready.value = true; return }
    const next = route.query.next
    return navigateTo(typeof next === 'string' && /^\/(?:school\/|admin\/|dashboard(?:$|[?#]))/.test(next) && !next.includes('\\') ? next : '/dashboard',{replace:true})
  } catch { error.value = 'Unable to verify access. Please retry.' }
}
onMounted(check)
async function leave(){
  await db.auth.signOut({scope:'local'})
  await navigateTo('/login',{replace:true})
}
</script>
<template>
  <main class="grid min-h-screen place-items-center bg-slate-50 p-4 text-slate-900">
    <div class="w-full max-w-md space-y-5 rounded-2xl border bg-white p-8 shadow-sm">
      <img src="/logo.png" alt="SportsTracker" class="mx-auto h-24 object-contain">
      <AdminMfa v-if="ready" @verified="check"/>
      <p v-else-if="error" role="alert">{{error}} <button @click="check">Retry</button></p>
      <p v-else role="status">Checking access…</p>
      <button class="text-sm font-semibold text-blue-700" @click="leave">Sign out</button>
    </div>
  </main>
</template>
