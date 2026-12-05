export default defineNuxtPlugin(() => {
  const db = useSupabaseClient()
  db.auth.onAuthStateChange(event => {
    if (event === 'SIGNED_OUT') sessionStorage.removeItem('sst-offline-score-session')
  })
})
