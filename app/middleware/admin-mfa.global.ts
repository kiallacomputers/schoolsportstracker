export default defineNuxtRouteMiddleware(async to => {
  if (import.meta.server || !(to.meta.layout === 'workspace' || /^\/(admin|school|dashboard)(\/|$)/.test(to.path))) return
  const db = useSupabaseClient()
  const {data:{session}} = await db.auth.getSession()
  if (!session) return
  const {data,error} = await db.rpc('sst_admin_mfa_required')
  if (error || data !== false) return navigateTo({path:'/verify-admin',query:{next:to.fullPath}},{replace:true})
})
