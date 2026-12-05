<script setup lang="ts">
definePageMeta({ layout: 'workspace' })

const db = useSupabaseClient()
const { schoolId, schoolRole } = useSchool()
const title = ref('')
const description = ref('')
const category = ref<'fault' | 'improvement'>('fault')
const busy = ref(false)
const error = ref('')
const notice = ref('')

watch(schoolId, () => {
  title.value = ''
  description.value = ''
  category.value = 'fault'
  notice.value = ''
  error.value = ''
})

async function submit() {
  const targetSchool = schoolId.value
  if (!targetSchool || schoolRole.value !== 'school_admin' || busy.value) return
  if (title.value.trim().length < 3 || description.value.trim().length < 10) {
    error.value = 'Enter a title and describe the issue or suggestion.'
    return
  }
  busy.value = true
  error.value = ''
  notice.value = ''
  try {
    const { data: { user } } = await db.auth.getUser()
    if (!user) throw new Error('Please sign in again.')
    if (schoolId.value !== targetSchool) return
    const { error: failure } = await db.from('management_issues').insert({
      school_id: targetSchool,
      title: title.value.trim(),
      description: description.value.trim(),
      category: category.value,
      priority: 'medium',
      status: 'new',
      area: 'School submission',
      assigned_to: '',
      resolution: '',
      created_by: user.id,
      updated_by: user.id,
    })
    if (failure) throw failure
    if (schoolId.value !== targetSchool) return
    title.value = ''
    description.value = ''
    notice.value = 'Sent to the platform administrators.'
  } catch (failure) {
    if (schoolId.value === targetSchool) {
      error.value = failure instanceof Error ? failure.message : 'Unable to send your submission. Please try again.'
    }
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="max-w-2xl space-y-5">
    <UiPageHeader title="Report an issue" description="Send a fault report or suggestion to the platform administrators." />
    <UiPanel v-if="schoolRole !== 'school_admin'">
      School administrator access is required.
    </UiPanel>
    <UiPanel v-else>
      <form class="space-y-4" @submit.prevent="submit">
        <fieldset :disabled="busy" class="space-y-4">
          <label class="block">Type
            <select v-model="category" class="mt-1 block w-full rounded-lg border bg-[var(--surface)] p-2">
              <option value="fault">Fault</option>
              <option value="improvement">Suggestion</option>
            </select>
          </label>
          <label class="block">Title
            <input v-model="title" required minlength="3" maxlength="120" class="mt-1 block w-full rounded-lg border bg-[var(--surface)] p-2">
          </label>
          <label class="block">Description
            <textarea v-model="description" required minlength="10" maxlength="4000" rows="5" class="mt-1 block w-full rounded-lg border bg-[var(--surface)] p-2" />
          </label>
          <button type="submit" class="rounded-lg bg-blue-700 px-4 py-2 font-semibold text-white disabled:opacity-50">
            {{ busy ? 'Sending…' : 'Send to platform administrators' }}
          </button>
        </fieldset>
        <p v-if="error" role="alert" class="text-red-600">{{ error }}</p>
        <p v-if="notice" role="status">{{ notice }}</p>
      </form>
    </UiPanel>
  </div>
</template>
