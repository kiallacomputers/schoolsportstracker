<script setup lang="ts">
defineProps<{ title: string; description?: string }>()
</script>

<template>
  <header class="competition-banner flex min-h-40 flex-wrap items-center justify-between gap-4 rounded-xl border-b-4 border-lime-400 px-5 py-6 text-white sm:px-8">
    <div class="min-w-0 max-w-md">
      <h1 class="text-2xl font-bold tracking-tight">{{ title }}</h1>
      <p v-if="description" class="mt-1 text-sm text-slate-200">{{ description }}</p>
    </div>
    <slot name="actions" />
  </header>
</template>

<style scoped>
.competition-banner {
 background-color: #061a37;
 background-image: linear-gradient(90deg, #061a37 5%, rgba(6, 26, 55, .88) 32%, rgba(6, 26, 55, 0) 68%), url('/images/competitions-track-and-pool.jpg');
 background-position: center, right center;
 background-repeat: no-repeat;
 background-size: 100% 100%, clamp(36rem, 100%, 78rem) auto;
}
@media (max-width: 639px) {
 .competition-banner {
  background-image: linear-gradient(90deg, #061a37 8%, rgba(6, 26, 55, .91) 45%, rgba(6, 26, 55, .38)), url('/images/competitions-track-and-pool.jpg');
  background-size: 100% 100%, clamp(25rem, 100%, 36rem) auto;
 }
}
</style>
