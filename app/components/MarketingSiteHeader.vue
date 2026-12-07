<script setup lang="ts">
const menuOpen = ref(false)
</script>

<template>
  <header class="relative z-20 border-b border-[#e4eaf2] bg-white">
    <div class="mx-auto flex max-w-7xl items-center justify-between gap-4 px-5 py-3 sm:px-8">
      <NuxtLink to="/" aria-label="School Sports Tracker homepage" class="shrink-0"><img src="/logo.png" alt="School Sports Tracker" class="h-20 w-auto max-w-[215px] object-contain sm:h-24" /></NuxtLink>
      <nav class="hidden items-center gap-7 lg:flex" aria-label="Main navigation">
        <NuxtLink to="/#discover" class="text-sm font-semibold text-[#52677f] transition hover:text-blue-700">Discover</NuxtLink>
        <NuxtLink to="/features" exact-active-class="!text-blue-700" class="text-sm font-semibold text-[#52677f] transition hover:text-blue-700">Features</NuxtLink>
        <NuxtLink to="/features#plans" class="text-sm font-semibold text-[#52677f] transition hover:text-blue-700">Plans & Pricing</NuxtLink>
        <NuxtLink to="/login" class="rounded-xl border border-[#d6e2f1] px-5 py-3 text-sm font-bold text-[#172b45] transition hover:bg-blue-50">School Login</NuxtLink><NuxtLink to="/student-login" class="rounded-xl border border-[#d6e2f1] px-5 py-3 text-sm font-bold text-[#172b45] transition hover:bg-blue-50">Student Login</NuxtLink>
        <NuxtLink to="/request-school" class="rounded-xl bg-blue-600 px-5 py-3 text-sm font-bold text-white shadow-md shadow-blue-200 transition hover:bg-blue-700">Register Your School</NuxtLink>
      </nav>
      <button type="button" class="rounded-xl border border-[#dbe4ee] p-3 text-[#172b45] lg:hidden" :aria-expanded="menuOpen" aria-controls="marketing-mobile-navigation" aria-label="Toggle navigation" @click="menuOpen=!menuOpen"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path v-if="menuOpen" d="M18 6 6 18M6 6l12 12"/><path v-else d="M4 7h16M4 12h16M4 17h16"/></svg></button>
    </div>
    <nav v-if="menuOpen" id="marketing-mobile-navigation" class="flex flex-col gap-2 border-t border-[#e4eaf2] bg-white px-5 py-5 lg:hidden" aria-label="Mobile navigation"><NuxtLink to="/#discover" class="rounded-lg px-3 py-3 font-semibold" @click="menuOpen=false">Discover</NuxtLink><NuxtLink to="/features" class="rounded-lg px-3 py-3 font-semibold" @click="menuOpen=false">Features</NuxtLink><NuxtLink to="/features#plans" class="rounded-lg px-3 py-3 font-semibold" @click="menuOpen=false">Plans & Pricing</NuxtLink><NuxtLink to="/login" class="rounded-lg border border-[#dbe4ee] px-3 py-3 font-semibold">School Login</NuxtLink><NuxtLink to="/student-login" class="rounded-lg border border-[#dbe4ee] px-3 py-3 font-semibold">Student Login</NuxtLink><NuxtLink to="/request-school" class="rounded-lg bg-blue-600 px-3 py-3 text-center font-semibold text-white">Register Your School</NuxtLink></nav>
  </header>
</template>
