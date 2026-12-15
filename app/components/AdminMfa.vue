<script setup lang="ts">
const emit = defineEmits<{ verified: [] }>()
const db = useSupabaseClient()
const code = ref('')
const qr = ref('')
const factor = ref('')
const error = ref('')
const busy = ref(false)
const setup = ref(false)
async function prepare() {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    const { data, error: failure } = await db.auth.mfa.listFactors()
    if (failure) throw failure
    const existing = data.totp.find(f => f.status === 'verified')
    if (existing) { factor.value = existing.id; return }
    if (data.all.some(f => f.status === 'verified')) throw new Error('Contact your administrator to recover your authenticator.')
    setup.value = true
  } catch (e:any) { error.value = e.message || 'Unable to check your authenticator.' }
  finally { busy.value = false }
}
onMounted(prepare)
async function enrol() {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    const { data, error: failure } = await db.auth.mfa.enroll({factorType:'totp',issuer:'SportsTracker'})
    if (failure) throw failure
    factor.value = data.id
    qr.value = data.totp.qr_code
  } catch (e:any) { error.value = e.message || 'Unable to set up your authenticator.' }
  finally { busy.value = false }
}
async function verify() {
  if (busy.value || !/^\d{6}$/.test(code.value)) return
  busy.value = true
  error.value = ''
  try {
    const { error: failure } = await db.auth.mfa.challengeAndVerify({factorId:factor.value,code:code.value})
    if (failure) throw failure
    qr.value = ''
    emit('verified')
  } catch { error.value = 'Verification failed. Try the latest six-digit code.' }
  finally { code.value = ''; busy.value = false }
}
</script>
<template>
  <section class="space-y-4">
    <h1 class="text-2xl font-bold">{{setup ? 'Set up your authenticator' : 'Verify your sign-in'}}</h1>
    <p v-if="setup">SportsTracker administrators need an authenticator app. Scan the QR code on your own device and keep it private.</p>
    <img v-if="qr" :src="qr" alt="Authenticator setup QR code" class="mx-auto w-56 bg-white p-2">
    <form v-if="factor" class="space-y-4" @submit.prevent="verify">
      <label class="block">Six-digit authenticator code
        <input v-model.trim="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required class="mt-2 w-full rounded-xl border p-3 text-center text-xl tracking-widest">
      </label>
      <button :disabled="busy" class="w-full rounded-xl bg-blue-700 p-3 font-semibold text-white">Verify and continue</button>
    </form>
    <button v-else-if="setup" :disabled="busy" class="w-full rounded-xl bg-blue-700 p-3 text-white" @click="enrol">Show QR code</button>
    <button v-else-if="error" @click="prepare">Retry</button>
    <p v-if="error" role="alert" class="text-red-700">{{error}}</p>
  </section>
</template>
