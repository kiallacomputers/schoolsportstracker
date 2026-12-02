<script setup lang="ts">
definePageMeta({ layout: false })
useHead({ title: 'Request a password reset | School Sports Tracker' })
const email = ref('')
const busy = ref(false)
const submitted = ref(false)
const error = ref('')

async function requestReset() {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    await $fetch('/api/account/request-password-reset', { method: 'POST', body: { email: email.value } })
    submitted.value = true
  } catch {
    error.value = 'Could not request a reset link. Please try again shortly.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <main class="grid min-h-screen place-items-center bg-slate-50 px-4 py-8">
    <section class="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-8 shadow-sm">
      <h1 class="text-3xl font-bold">Reset password</h1>
      <p v-if="submitted" class="mt-4" role="status">If an account matches that address, you’ll receive an email with a reset link. Check your junk folder if it doesn’t arrive.</p>
      <form v-else class="mt-6 space-y-4" @submit.prevent="requestReset">
        <label class="block font-semibold">
          Email address
          <input v-model.trim="email" type="email" autocomplete="email" maxlength="254" required class="mt-2 w-full rounded-xl border border-slate-300 p-3">
        </label>
        <p v-if="error" role="alert" class="text-sm text-red-700">{{ error }}</p>
        <button :disabled="busy" class="w-full rounded-xl bg-blue-700 p-3 font-semibold text-white disabled:opacity-50">{{ busy ? 'Sending…' : 'Send reset link' }}</button>
      </form>
      <NuxtLink to="/login" class="mt-5 inline-block font-semibold text-blue-700 underline">Back to sign in</NuxtLink>
    </section>
  </main>
</template>
