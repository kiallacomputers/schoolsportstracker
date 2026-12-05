<script setup lang="ts">
import { staffHelpByPath } from "~/utils/staffHelp"

const route = useRoute()
const help = computed(() => staffHelpByPath[route.path.replace(/\/$/, '')])
const dialog = ref<HTMLDialogElement | null>(null)
const titleId = useId()

watch(() => route.path, () => dialog.value?.close())
</script>

<template>
  <div v-if="help" class="shrink-0">
    <button
      type="button"
      aria-haspopup="dialog"
      :aria-label="'Help with ' + help.title"
      :title="'Help with ' + help.title"
      class="grid h-11 w-11 place-items-center rounded-full hover:bg-slate-500/15 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-500"
      @click="dialog?.showModal()"
    >
      <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">
        <circle cx="12" cy="12" r="9.25" />
        <path d="M9.45 9.3a2.6 2.6 0 1 1 3.92 2.24c-.94.55-1.37.98-1.37 1.96" />
        <circle cx="12" cy="16.8" r=".85" fill="currentColor" stroke="none" />
      </svg>
    </button>
    <dialog
      ref="dialog"
      :aria-labelledby="titleId"
      class="fixed inset-0 m-auto max-h-[85dvh] w-[calc(100%_-_2rem)] max-w-lg overflow-y-auto rounded-2xl border border-[var(--border,#cbd5e1)] bg-[var(--surface,#fff)] p-5 text-[var(--ink,#0f172a)] shadow-2xl backdrop:bg-slate-950/60 sm:p-6"
    >
      <div class="flex items-start justify-between gap-3">
        <h2 :id="titleId" class="pt-2 text-xl font-bold">{{ help.title }} help</h2>
        <form method="dialog">
          <button
            type="submit"
            autofocus
            class="min-h-11 rounded-lg border border-current px-3 text-sm font-semibold focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-500"
          >Close</button>
        </form>
      </div>
      <ol class="mt-5 list-decimal space-y-3 pl-5 text-sm leading-relaxed">
        <li v-for="step in help.steps" :key="step" class="pl-1">{{ step }}</li>
      </ol>
      <p v-if="help.note" class="mt-5 rounded-lg bg-[var(--panel,#f1f5f9)] p-3 text-sm leading-relaxed">{{ help.note }}</p>
    </dialog>
  </div>
</template>
