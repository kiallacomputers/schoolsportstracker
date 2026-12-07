<script setup lang="ts">
import { featureCatalogue, featurePlans } from '~/utils/featureCatalogue'

useSeoMeta({
  title: 'Features and proposed plans | School Sports Tracker',
  description: 'Explore School Sports Tracker features for competition planning, event day, results and district meets, and compare proposed school plans.',
})

type Plan = typeof featurePlans[number]['id']
const planRank = new Map(featurePlans.map((plan, index) => [plan.id, index]))

function includesFeature(plan: Plan, firstPlan: Plan) {
  return planRank.get(plan)! >= planRank.get(firstPlan)!
}
</script>

<template>
  <div class="sst min-h-screen bg-white text-[#172b45]">
    <MarketingSiteHeader />
    <main>
      <section class="border-b border-[#e4eaf2] bg-[#f3f7fd]">
        <div class="mx-auto max-w-7xl px-5 py-14 sm:px-8 sm:py-20">
          <h1 class="text-4xl font-black tracking-tight sm:text-6xl">SportsTracker features</h1>
          <p class="mt-5 max-w-2xl text-lg leading-8 text-[#52677f]">Plan a school carnival, run event day, and celebrate results. Explore the toolkit and see where each feature fits in the proposed school plans.</p>
          <div class="mt-7 flex flex-wrap gap-3">
            <a href="#comparison" class="rounded-xl bg-blue-700 px-5 py-3 text-sm font-bold text-white hover:bg-blue-800">Compare all features</a>
            <a href="#plans" class="rounded-xl border border-[#cbd9e9] bg-white px-5 py-3 text-sm font-bold text-blue-700 hover:bg-blue-50">Compare proposed plans</a>

          </div>
        </div>
      </section>

      <section id="plans" aria-labelledby="plans-heading" class="mx-auto max-w-7xl scroll-mt-6 px-5 py-12 sm:px-8 sm:py-16">
        <h2 id="plans-heading" class="text-3xl font-black tracking-tight">Proposed school plans</h2>
        <p class="mt-3 max-w-2xl text-[#52677f]">Plan names, feature inclusions and prices are still being worked out. Subscriptions are coming later.</p>
        <div class="mt-7 grid gap-4 md:grid-cols-3">
          <article v-for="plan in featurePlans" :key="plan.id" class="rounded-2xl border border-[#dbe4ee] p-6">
            <h3 class="text-xl font-extrabold">{{ plan.name }}</h3>
            <p class="mt-2 text-sm font-semibold">{{ plan.audience }}</p>
            <p class="mt-3 text-sm leading-6 text-[#52677f]">{{ plan.scope }}</p>
          </article>
        </div>
      </section>

      <section id="comparison" aria-labelledby="comparison-heading" class="scroll-mt-6 border-t border-[#e4eaf2] bg-[#f7f9fc]">
        <div class="mx-auto max-w-7xl px-5 py-12 sm:px-8 sm:py-16">
          <h2 id="comparison-heading" class="text-3xl font-black tracking-tight">Compare features side by side</h2>
          <p class="mt-3 text-[#52677f]">A tick shows the feature is included in the proposed plan.</p>
          <p id="comparison-scroll" class="mt-2 text-sm text-[#52677f] sm:hidden">Swipe across to see all three plans.</p>
          <div tabindex="0" role="region" aria-labelledby="comparison-heading" aria-describedby="comparison-scroll"
            class="mt-6 overflow-x-auto rounded-xl border border-[#dbe4ee] bg-white focus-visible:outline-2 focus-visible:outline-blue-700">
            <table class="w-full min-w-[640px] table-fixed border-collapse text-left">
              <thead class="bg-[#edf3fb]">
                <tr>
                  <th scope="col" class="sticky left-0 w-[46%] border-r border-[#dbe4ee] bg-[#edf3fb] px-4 py-4 sm:px-5">Feature</th>
                  <th v-for="plan in featurePlans" :key="plan.id" scope="col" class="px-2 py-4 text-center text-sm font-extrabold sm:px-4 sm:text-base">{{ plan.name }}</th>
                </tr>
              </thead>
              <tbody v-for="group in featureCatalogue" :key="group.id">
                <tr class="border-t border-[#dbe4ee] bg-[#f1f5fb]">
                  <th scope="rowgroup" colspan="4" class="px-4 py-2.5 text-sm font-extrabold text-[#314963] sm:px-5">{{ group.name }}</th>
                </tr>
                <tr v-for="feature in group.features" :key="feature.name" class="border-t border-[#e4eaf2]">
                  <th scope="row" class="sticky left-0 border-r border-[#dbe4ee] bg-white px-4 py-3 text-sm font-bold sm:px-5">
                    <span>{{ feature.name }}</span>
                    <span v-if="feature.upcoming" class="ml-2 inline-block rounded-md bg-amber-50 px-2 py-0.5 text-xs font-semibold text-amber-900">Upcoming</span>
                    <p class="mt-1 font-normal leading-5 text-[#52677f]">{{ feature.detail }}</p>
                  </th>
                  <td v-for="plan in featurePlans" :key="plan.id" class="px-2 py-3 text-center">
                    <span v-if="includesFeature(plan.id, feature.plan)" class="inline-flex size-7 items-center justify-center rounded-full bg-blue-50 font-bold text-blue-800">
                      <span aria-hidden="true">&#10003;</span><span class="sr-only">Included</span>
                    </span>
                    <span v-else class="text-slate-400"><span aria-hidden="true">&mdash;</span><span class="sr-only">Unavailable in this tier</span></span>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </section>
    </main>
    <footer class="border-t border-[#e4eaf2]">
      <div class="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4 px-5 py-7 text-sm text-[#52677f] sm:px-8">
        <span>© {{ new Date().getFullYear() }} School Sports Tracker</span>
        <NuxtLink to="/request-school" class="font-bold text-blue-700 hover:underline">Register Your School</NuxtLink>
      </div>
    </footer>
  </div>
</template>
