import { createError, getHeader, readBody } from 'h3'
import { sendGraphMail } from '../../utils/graphMail'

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

  const response = await fetch(url + '/auth/v1/admin/generate_link', {
    method: 'POST',
    headers: { apikey: serviceKey, Authorization: 'Bearer ' + serviceKey, 'Content-Type': 'application/json' },
    body: JSON.stringify({ type: 'recovery', email }),
  })
  if (response.status === 404) {
    throw createError({ statusCode: 404, statusMessage: 'No account matches that email address' })
  }
  if (!response.ok) {
    throw createError({ statusCode: 502, statusMessage: 'Could not generate a password reset link' })
  }

  const { hashed_token: token } = await response.json() as { hashed_token?: string }
  if (!token) throw createError({ statusCode: 502, statusMessage: 'No reset token was returned' })
  const fragment = new URLSearchParams({ type: 'recovery', token_hash: token })
  const link = origin + '/reset-password#' + fragment.toString()

  await sendGraphMail({
    to: email,
    subject: 'Reset your School Sports Tracker password',
    text: 'Use this link to set a new password for School Sports Tracker:\n\n' + link
      + '\n\nIf you did not expect a password reset, you can ignore this email.',
  })
  return { message: 'Microsoft Graph accepted the reset email for sending.' }
})
