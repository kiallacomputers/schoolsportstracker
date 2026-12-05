<script setup lang="ts">
const db = useSupabaseClient()
const { schoolId, schoolOptions, platformAdmin } = useSchool()
const school = computed(() => schoolOptions.value.find(option => option.id === schoolId.value))
const logoPath = computed(() => school.value?.logo_path)
const image = ref('')
const busy = ref(false)
const error = ref('')

watch([schoolId, logoPath], async ([, path], _, onCleanup) => {
  let active = true
  onCleanup(() => { active = false })
  image.value = ''
  if (!path) return
  const { data } = await db.storage.from('school-logos').createSignedUrl(path, 3600)
  if (active) image.value = data?.signedUrl || ''
}, { immediate: true })

watch(schoolId, () => { error.value = '' })

async function upload(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  const target = school.value
  if (!file || !target || !platformAdmin.value || busy.value) return
  error.value = ''
  if (!['image/png', 'image/jpeg'].includes(file.type) || file.size > 500 * 1024) {
    error.value = 'Choose a PNG or JPEG under 500 KB.'
    return
  }
  busy.value = true
  try {
    const extension = file.type === 'image/png' ? 'png' : 'jpg'
    const path = target.id + '/' + crypto.randomUUID() + '.' + extension
    const bucket = db.storage.from('school-logos')
    const { error: uploadError } = await bucket.upload(path, file)
    if (uploadError) throw uploadError
    const { data, error: saveError } = await db.from('schools')
      .update({ logo_path: path }).eq('id', target.id).select('id').single()
    if (saveError || !data) throw saveError || new Error('School no longer exists.')
    target.logo_path = path
  } catch {
    if (schoolId.value === target.id) error.value = 'Unable to save this school logo.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div v-if="school" class="space-y-2">
    <img
      :src="image || '/logo-sidebar.png'"
      :alt="image ? school.name + ' logo' : 'School Sports Tracker'"
      class="h-16 max-w-48 object-contain object-left"
      @error="image = ''"
    >
    <label v-if="platformAdmin" class="block text-sm font-semibold">
      {{ busy ? 'Uploading…' : 'Upload school logo' }}
      <input type="file" accept="image/png,image/jpeg" :disabled="busy" class="block text-sm" @change="upload">
    </label>
    <p v-if="error" role="alert" class="text-sm text-red-600">{{ error }}</p>
  </div>
</template>
