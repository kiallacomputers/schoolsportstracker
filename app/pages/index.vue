<script setup lang="ts">
useSeoMeta({
  title: 'School Sports Tracker | School carnival management',
  description: 'Manage school athletics, swimming and cross-country carnivals, from student registrations and event schedules to scoring and published results.',
})

const menuOpen = ref(false)
const navigation = [
  { href: '#discover', label: 'Carnivals' },
  { href: '#features', label: 'How it works' },
  { href: '#plans', label: 'School plans' },
]
const sports = [
  { title: 'Athletics', description: 'Track and field events, heats, lane allocations and school records.' },
  { title: 'Swimming', description: 'Manage carnival entries, race times, finals and house points.' },
  { title: 'Cross-country', description: 'Manage start lists, record finishing times and publish placings.' },
]
const workflow = [
  { title: 'Plan the carnival', description: 'Set up events, import students, manage registrations and build the running order.' },
  { title: 'Run Event Day', description: 'Assign staff, check in competitors with QR bibs and prepare Score Entry for venues with limited reception.' },
  { title: 'Publish the results', description: 'Review placings and house points, share a live scoreboard and keep school records up to date.' },
]
</script>

<template>
  <div class="sst public-site min-h-screen bg-white text-slate-900">
    <a href="#main-content" class="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-50 focus:rounded-md focus:bg-white focus:px-4 focus:py-2">Skip to content</a>
    <header class="relative z-10 border-b border-slate-200 bg-white">
      <div class="mx-auto flex min-h-[76px] max-w-7xl items-center justify-between gap-5 px-5 sm:px-8">
        <NuxtLink to="/" aria-label="School Sports Tracker home" class="flex shrink-0 items-center gap-3">
          <span aria-hidden="true" class="brand-mark">ST</span>
          <span class="text-[15px] font-bold tracking-tight text-slate-900">School Sports Tracker</span>
        </NuxtLink>
        <nav class="hidden items-center gap-6 xl:flex" aria-label="Main navigation">
          <a v-for="link in navigation" :key="link.href" :href="link.href" class="nav-link">{{ link.label }}</a>
        </nav>
        <div class="hidden items-center gap-4 lg:flex">
          <NuxtLink to="/login" class="nav-link">School login</NuxtLink>
          <NuxtLink to="/student-login" class="nav-link">Student login</NuxtLink>
          <NuxtLink to="/request-school" class="public-button public-button-primary">Register your school</NuxtLink>
        </div>
        <div class="lg:hidden">
          <button type="button" class="public-button public-button-outline" :aria-expanded="menuOpen" aria-controls="mobile-navigation" @click="menuOpen = !menuOpen" @keydown.esc="menuOpen = false">
            {{ menuOpen ? 'Close menu' : 'Menu' }}
          </button>
        </div>
      </div>
      <nav v-show="menuOpen" id="mobile-navigation" class="border-t border-slate-200 px-5 py-4 lg:hidden" aria-label="Mobile navigation" @keydown.esc="menuOpen = false">
        <div class="mx-auto grid max-w-7xl gap-1">
          <a v-for="link in navigation" :key="link.href" :href="link.href" class="rounded-md px-3 py-2.5 text-sm font-semibold hover:bg-slate-100" @click="menuOpen = false">{{ link.label }}</a>
          <NuxtLink to="/login" class="rounded-md px-3 py-2.5 text-sm font-semibold hover:bg-slate-100">School login</NuxtLink>
          <NuxtLink to="/student-login" class="rounded-md px-3 py-2.5 text-sm font-semibold hover:bg-slate-100">Student login</NuxtLink>
          <NuxtLink to="/request-school" class="public-button public-button-primary mt-2 w-fit">Register your school</NuxtLink>
        </div>
      </nav>
    </header>

    <main id="main-content">
      <section class="bg-[#101f30] text-white">
        <div class="mx-auto grid max-w-7xl items-center gap-9 px-5 py-12 sm:px-8 sm:py-16 lg:grid-cols-[1.05fr_.95fr] lg:gap-14 lg:py-20">
          <div class="min-w-0">
            <h1 class="max-w-[14ch] text-[clamp(2.25rem,5.2vw,4.65rem)] font-semibold leading-[1.04] tracking-[-.045em]">
              School carnivals, from registration to results
            </h1>
            <p class="mt-6 max-w-lg text-base leading-7 text-slate-300 sm:text-lg sm:leading-8">
              Manage athletics, swimming and cross-country in one workspace built for school sport coordinators and staff.
            </p>
            <div class="mt-8 flex flex-wrap gap-3">
              <NuxtLink to="/request-school" class="public-button public-button-light">Register your school <span aria-hidden="true">&rarr;</span></NuxtLink>
              <a href="#features" class="public-button public-button-dark-outline">See how it works</a>
            </div>
          </div>
          <figure class="min-w-0 overflow-hidden rounded-lg bg-slate-800">
            <img
              src="https://images.unsplash.com/photo-1461896836934-ffe607ba8211?auto=format&amp;fit=crop&amp;w=1200&amp;q=85"
              alt="A relay runner at the starting blocks"
              class="aspect-[4/3] w-full object-cover sm:aspect-[16/10] lg:aspect-[5/4]"
              width="1200"
              height="960"
              fetchpriority="high"
              decoding="async"
            >
          </figure>
        </div>
      </section>

      <section id="discover" class="border-b border-slate-200 bg-white">
        <div class="mx-auto grid max-w-7xl gap-6 px-5 py-9 sm:px-8 md:grid-cols-3 md:gap-0">
          <div v-for="(sport, index) in sports" :key="sport.title" class="border-slate-200" :class="index ? 'border-t pt-5 md:border-l md:border-t-0 md:pl-6 md:pr-3 md:pt-0' : 'md:pr-6'">
            <h2 class="text-lg font-semibold tracking-tight">{{ sport.title }}</h2>
            <p class="mt-1.5 text-sm leading-6 text-slate-600">{{ sport.description }}</p>
          </div>
        </div>
      </section>

      <section id="features" class="bg-[#f5f8fa]">
        <div class="mx-auto max-w-7xl px-5 py-14 sm:px-8 sm:py-20">
          <div class="grid gap-8 lg:grid-cols-[.7fr_1.3fr] lg:gap-16">
            <h2 class="max-w-xs text-3xl font-semibold leading-tight tracking-[-.035em] sm:text-4xl">How SportsTracker works</h2>
            <div class="divide-y divide-slate-200 border-y border-slate-200">
              <article v-for="step in workflow" :key="step.title" class="grid gap-2 py-5 sm:grid-cols-[.66fr_1.34fr] sm:gap-6">
                <h3 class="text-base font-semibold tracking-tight">{{ step.title }}</h3>
                <p class="text-sm leading-6 text-slate-600">{{ step.description }}</p>
              </article>
            </div>
          </div>
        </div>
      </section>

      <section id="plans" class="border-y border-slate-200 bg-white">
        <div class="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-6 px-5 py-12 sm:px-8 sm:py-16">
          <div class="max-w-2xl">
            <h2 class="text-2xl font-semibold tracking-tight sm:text-3xl">Get SportsTracker for your school</h2>
            <p class="mt-3 text-sm leading-6 text-slate-600">Request school access to get started. Online subscription purchasing is coming soon.</p>
          </div>
          <NuxtLink to="/request-school" class="public-button public-button-primary">Register your school <span aria-hidden="true">&rarr;</span></NuxtLink>
        </div>
      </section>
    </main>

    <footer class="mx-auto flex max-w-7xl flex-wrap justify-between gap-4 px-5 py-7 text-sm text-slate-600 sm:px-8">
      <span>&copy; {{ new Date().getFullYear() }} School Sports Tracker</span>
      <div class="flex gap-5">
        <NuxtLink to="/login" class="nav-link">School login</NuxtLink>
        <NuxtLink to="/student-login" class="nav-link">Student login</NuxtLink>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.brand-mark {
  display: grid;
  width: 2.35rem;
  height: 2.35rem;
  place-items: center;
  border-radius: 0.45rem;
  background: #101f30;
  color: white;
  font-size: 0.8rem;
  font-weight: 750;
  letter-spacing: -0.05em;
}
.nav-link {
  color: #334155;
  font-size: 0.875rem;
  font-weight: 600;
}
.nav-link:hover { color: #07564f; text-decoration: underline; text-underline-offset: 0.25em; }
.public-button {
  display: inline-flex;
  min-height: 2.75rem;
  align-items: center;
  justify-content: center;
  gap: 0.6rem;
  padding: 0.55rem 0.95rem;
  border: 1px solid transparent;
  border-radius: 0.4rem;
  font-size: 0.875rem;
  font-weight: 650;
}
.public-button-primary { background: #0f5f58; color: white; }
.public-button-primary:hover { background: #0a4a45; }
.public-button-light { background: #d5f4e9; color: #123c37; }
.public-button-light:hover { background: #b9e8da; }
.public-button-outline { border-color: #cbd5e1; color: #172b45; }
.public-button-outline:hover { background: #f1f5f9; }
.public-button-dark-outline { border-color: #6d8196; color: white; }
.public-button-dark-outline:hover { background: #23364c; }
.public-site a:focus-visible, .public-site button:focus-visible {
  outline: 2px solid #159c8a;
  outline-offset: 4px;
}
</style>
