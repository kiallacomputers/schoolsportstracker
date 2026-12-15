export default defineEventHandler(async event => {
  if (!getRequestURL(event).pathname.startsWith('/api/')) return
  const authorization = getHeader(event,'authorization')
  if (!authorization || !/^Bearer\s+/i.test(authorization)) return
  const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/,'')
  const key = process.env.NUXT_PUBLIC_SUPABASE_KEY || process.env.SUPABASE_KEY
  if (!url || !key) throw createError({statusCode:503,statusMessage:'Session verification unavailable'})
  const result = await fetch(url+'/rest/v1/rpc/sst_admin_mfa_required',{
    method:'POST',headers:{apikey:key,Authorization:authorization,'Content-Type':'application/json'},
    body:'{}',redirect:'error',signal:AbortSignal.timeout(8000)
  })
  if (!result.ok || await result.json() !== false)
    throw createError({statusCode:403,statusMessage:'Verify your SportsTracker sign-in'})
})
