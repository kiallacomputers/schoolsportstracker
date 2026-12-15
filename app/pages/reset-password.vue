<script setup lang="ts">
definePageMeta({ layout: false })
useHead({ title: 'Reset password | School Sports Tracker' })
const db = useSupabaseClient()
const password = ref('')
const confirmation = ref('')
const error = ref('')
const state = ref<'checking' | 'factor' | 'ready' | 'invalid' | 'done'>('checking')
const saving = ref(false)
let recoveryUser = ''

onMounted(async () => {
  try {
    const browser = window as Window & {
      takeSportsTrackerRecovery?: () => { token_hash: string } | { access_token: string; refresh_token: string }
    }
    const tokens = browser.takeSportsTrackerRecovery?.()
    if (!tokens) { state.value = 'invalid'; return }
    const { data, error: failure } = 'token_hash' in tokens
      ? await db.auth.verifyOtp({ type: 'recovery', token_hash: tokens.token_hash })
      : await db.auth.setSession(tokens)
    if (failure || !data.user) { state.value = 'invalid'; return }
    recoveryUser = data.user.id
    const factors = await db.auth.mfa.getAuthenticatorAssuranceLevel()
    if (factors.error) throw factors.error
    state.value = factors.data.nextLevel === 'aal2' && factors.data.currentLevel !== 'aal2' ? 'factor' : 'ready'
  } catch {
    state.value = 'invalid'
  }
})

async function updatePassword() {
  if (saving.value || state.value !== 'ready') return
  error.value = ''
  if (password.value.length < 12 || password.value !== confirmation.value) {
    error.value = 'Enter matching passwords with at least 12 characters.'
    return
  }
  saving.value = true
  try {
    const candidate = password.value
    if (import.meta.server) return
    const { passwordProblem } = await import('#shared/utils/passwordScreen')
    const problem = await passwordProblem(candidate)
    if (problem) { error.value = problem; return }
    if (candidate !== password.value || candidate !== confirmation.value) return
    const { data } = await db.auth.getUser()
    if (data.user?.id !== recoveryUser) { state.value = 'invalid'; return }
    const { error: failure } = await db.auth.updateUser({ password: candidate })
    if (failure) { error.value = failure.message; return }
    password.value = ''
    confirmation.value = ''
    state.value = 'done'
    await db.auth.signOut({ scope: 'local' })
  } catch {
    if (state.value === 'ready') error.value = 'Could not update your password. Please try again.'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <main class="grid min-h-screen place-items-center bg-slate-50 px-4 py-8">
    <section class="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-8 shadow-sm">
      <h1 class="text-3xl font-bold">Reset password</h1>
      <AdminMfa v-if="state === 'factor'" @verified="state='ready'"/>
      <p v-else-if="state === 'checking'" class="mt-4" role="status">Checking your reset link…</p>
      <p v-else-if="state === 'invalid'" class="mt-4" role="alert">This reset link is missing, invalid or expired. Ask your administrator for a new link.</p>
      <p v-else-if="state === 'done'" class="mt-4" role="status">Your password has been updated.</p>
      <form v-else class="mt-6 space-y-4" @submit.prevent="updatePassword">
        <label class="block font-semibold">
          New password
          <input v-model="password" type="password" autocomplete="new-password" minlength="12" maxlength="128" required class="mt-2 w-full rounded-xl border border-slate-300 p-3">
        </label>
        <label class="block font-semibold">
          Confirm new password
          <input v-model="confirmation" type="password" autocomplete="new-password" minlength="12" maxlength="128" required class="mt-2 w-full rounded-xl border border-slate-300 p-3">
        </label>
        <p v-if="error" role="alert" class="text-sm text-red-700">{{ error }}</p>
        <button :disabled="saving" class="w-full rounded-xl bg-blue-700 p-3 font-semibold text-white disabled:opacity-50">{{ saving ? 'Saving…' : 'Set new password' }}</button>
      </form>
      <NuxtLink v-if="state === 'invalid' || state === 'done'" to="/login" class="mt-5 inline-block font-semibold text-blue-700 underline">Back to sign in</NuxtLink>
    </section>
  </main>
</template>
