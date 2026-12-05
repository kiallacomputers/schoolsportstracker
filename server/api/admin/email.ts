import { createError, getHeader, getMethod, readBody, setResponseHeader } from 'h3'
import { emailConfig, sendGraphMail } from '../../utils/graphMail'

export default defineEventHandler(async event => {
 const method = getMethod(event)
 if (method !== 'GET' && method !== 'POST') throw createError({ statusCode: 405, statusMessage: 'Method not allowed' })
 const authorization = getHeader(event, 'authorization') || ''
 if (!/^Bearer\s+\S+$/i.test(authorization)) throw createError({ statusCode: 401, statusMessage: 'Sign in required' })
 const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/, '')
 const key = process.env.NUXT_PUBLIC_SUPABASE_KEY || process.env.SUPABASE_KEY
 if (!url || !key) throw createError({ statusCode: 503, statusMessage: 'Administration service unavailable' })
 const response = await fetch(url + '/rest/v1/rpc/is_platform_admin', {
  method: 'POST', headers: { apikey: key, Authorization: authorization, 'Content-Type': 'application/json' }, body: '{}',
 })
 if (response.status === 401) throw createError({ statusCode: 401, statusMessage: 'Sign in again' })
 if (!response.ok || await response.json() !== true) {
  throw createError({ statusCode: 403, statusMessage: 'Platform Administrator access required' })
 }
 setResponseHeader(event, 'Cache-Control', 'private, no-store')
 if (method === 'GET') {
  const sender = emailConfig()
  const configured = ['MICROSOFT_TENANT_ID', 'MICROSOFT_CLIENT_ID', 'MICROSOFT_CLIENT_SECRET']
   .every(name => Boolean(process.env[name]?.trim()))
  return { ...sender, configured }
 }
 const body = await readBody<{ to?: string }>(event)
 const to = typeof body?.to === 'string' ? body.to.trim() : ''
 if (to.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to)) {
  throw createError({ statusCode: 400, statusMessage: 'Enter a valid email address' })
 }
 await sendGraphMail({
  to, subject: 'School Sports Tracker — Test email',
  text: 'This is a test email from School Sports Tracker.',
 })
 return { message: 'Microsoft Graph accepted the test email. Check the recipient inbox and junk folder.' }
})
