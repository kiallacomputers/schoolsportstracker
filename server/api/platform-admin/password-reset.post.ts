import { createError, getHeader, readBody } from 'h3'
import { emailPasswordReset } from '../../utils/passwordReset'

export default defineEventHandler(async (event) => {
  const authorization = getHeader(event, 'authorization') || ''
  if (!/^Bearer\s+\S+$/i.test(authorization)) {
    throw createError({ statusCode: 401, statusMessage: 'Sign in required' })
  }

  const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/, '')
  const publicKey = process.env.NUXT_PUBLIC_SUPABASE_KEY || process.env.SUPABASE_KEY
  const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY
  const origin = (process.env.APP_PUBLIC_URL || process.env.URL || '').replace(/\/$/, '')
  if (!url || !publicKey || !serviceKey || !/^https:\/\/[^\s/]+$/i.test(origin)) {
    throw createError({ statusCode: 503, statusMessage: 'Password recovery configuration is unavailable' })
  }

  const permission = await fetch(url + '/rest/v1/rpc/is_platform_admin', {
    method: 'POST',
    headers: { apikey: publicKey, Authorization: authorization, 'Content-Type': 'application/json' },
    body: '{}',
  })
  if (!permission.ok || await permission.json() !== true) {
    throw createError({ statusCode: 403, statusMessage: 'Platform Administrator access required' })
  }

  const body = await readBody<{ email?: string }>(event)
  const email = typeof body?.email === 'string' ? body.email.trim().toLowerCase() : ''
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw createError({ statusCode: 400, statusMessage: 'Enter a valid email address' })
  }

  await emailPasswordReset(email, url, serviceKey, origin)
  return { message: 'Microsoft Graph accepted the reset email for sending.' }
})
