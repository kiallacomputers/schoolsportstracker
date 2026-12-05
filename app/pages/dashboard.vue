<script setup lang="ts">
definePageMeta({ layout: 'workspace' })

type Competition = { id: string; name: string; status: string; school_year: number | null }
const db = useSupabaseClient()
const { schoolId } = useSchool()
const { sections } = useNavigation()
const competitionLinks = computed(() => sections.value.find(section => section.label === 'Competitions')?.links.slice(0, 4) ?? [])
const emptyCounts = () => ({ students: 0, houses: 0, staff: 0, competitions: 0 })
const counts = ref(emptyCounts())
const competitions = ref<Competition[]>([])
const error = ref('')
const loading = ref(false)

watch(schoolId, async (id, _, onCleanup) => {
  let active = true
  onCleanup(() => { active = false })
  error.value = ''
  competitions.value = []
  counts.value = emptyCounts()
  loading.value = Boolean(id)
  if (!id) return

  try {
    const [students, houses, staff, recent] = await Promise.all([
      db.from('students').select('id', { count: 'exact', head: true }).eq('school_id', id),
      db.from('school_houses').select('id', { count: 'exact', head: true }).eq('school_id', id),
      db.from('school_memberships').select('user_id', { count: 'exact', head: true }).eq('school_id', id),
      db.from('competitions').select('id,name,status,school_year', { count: 'exact' })
        .eq('organiser_school_id', id).order('school_year', { ascending: false, nullsFirst: false }).order('name').limit(10),
    ])
    if (!active) return
    const failure = [students, houses, staff, recent].find(result => result.error)?.error
    if (failure) throw failure
    counts.value = {
      students: students.count ?? 0,
      houses: houses.count ?? 0,
      staff: staff.count ?? 0,
      competitions: recent.count ?? 0,
    }
    competitions.value = recent.data ?? []
  } catch (failure) {
    if (active) error.value = failure instanceof Error ? failure.message : 'Unable to load dashboard.'
  } finally {
    if (active) loading.value = false
  }
}, { immediate: true })
</script>

<template>
  <div class="space-y-6">
    <UiPageHeader title="Overview" />
    <nav v-if="competitionLinks.length" aria-label="Competition workflow" class="grid grid-cols-2 gap-2 lg:grid-cols-4">
      <NuxtLink
        v-for="link in competitionLinks"
        :key="link.to"
        :to="link.to"
        class="flex min-h-12 items-center justify-between gap-2 rounded-xl border border-[var(--border)] bg-[var(--surface)] px-3 py-2 text-sm font-semibold hover:bg-[var(--panel)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-sky-500 sm:px-4"
      >
        {{ link.label }} <span aria-hidden="true" class="text-[var(--muted)]">&rarr;</span>
      </NuxtLink>
    </nav>

    <p v-if="error" role="alert" class="text-red-600">{{ error }}</p>
    <p v-else-if="loading" role="status" class="text-sm text-[var(--muted)]">Loading school overview…</p>
    <template v-else-if="schoolId">
      <UiPanel>
        <h2 class="mb-2 text-lg font-bold">Competitions by school year</h2>
        <ul v-if="competitions.length" class="divide-y divide-[var(--border)]">
          <li v-for="competition in competitions" :key="competition.id">
            <NuxtLink
              :to="{ path: '/school/competitions', query: { school: schoolId, competition: competition.id } }"
              class="flex min-h-14 items-center justify-between gap-3 rounded-md px-2 py-2 hover:bg-[var(--panel)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-sky-500"
            >
              <span class="min-w-0">
                <span class="block break-words text-sm font-semibold">{{ competition.name }}</span>
                <span v-if="competition.school_year" class="block text-xs text-[var(--muted)]">{{ competition.school_year }}</span>
              </span>
              <span class="shrink-0 rounded-full bg-[var(--panel)] px-2.5 py-1 text-xs capitalize text-[var(--muted)]">{{ competition.status?.replaceAll('_', ' ') }}</span>
            </NuxtLink>
          </li>
        </ul>
        <p v-else class="py-3 text-sm text-[var(--muted)]">No competitions yet.</p>
      </UiPanel>

      <div class="grid grid-cols-2 gap-3 xl:grid-cols-4">
        <UiStatCard title="Students" :value="counts.students" />
        <UiStatCard title="Houses" :value="counts.houses" />
        <UiStatCard title="Staff" :value="counts.staff" />
        <UiStatCard title="Competitions" :value="counts.competitions" />
      </div>
    </template>
  </div>
</template>
