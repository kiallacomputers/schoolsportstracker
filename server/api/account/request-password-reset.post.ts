import { createError, readBody } from 'h3'
import { emailPasswordReset } from '../../utils/passwordReset'

export default defineEventHandler(async (event) => {
  const body = await readBody<{ email?: string }>(event)
  const email = typeof body?.email === 'string' ? body.email.trim().toLowerCase() : ''
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw createError({ statusCode: 400, statusMessage: 'Enter a valid email address' })
  }

  const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/, '')
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  const origin = (process.env.APP_PUBLIC_URL || process.env.URL || '').replace(/\/$/, '')
  if (!url || !serviceKey || !/^https:\/\/[^\s/]+$/i.test(origin)) {
    throw createError({ statusCode: 503, statusMessage: 'Password recovery configuration is unavailable' })
  }
  const reserved = await fetch(url + '/rest/v1/rpc/reserve_password_reset', {
    method: 'POST',
    headers: { apikey: serviceKey, Authorization: 'Bearer ' + serviceKey, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_email: email }),
  })
  if (!reserved.ok) throw createError({ statusCode: 503, statusMessage: 'Password recovery is temporarily unavailable' })
  if (await reserved.json() === true) {
    try {
      await emailPasswordReset(email, url, serviceKey, origin)
    } catch {
      // Return the same response for an unknown account and delivery failures.
    }
  }
  return { ok: true }
})
