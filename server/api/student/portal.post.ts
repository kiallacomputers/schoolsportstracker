import { createHash, createHmac, randomBytes, randomInt } from 'node:crypto'
import { createError, deleteCookie, getCookie, getHeader, readBody, setCookie, setHeader } from 'h3'
import { sendGraphMail } from '../../utils/graphMail'

const cookieName = 'sst_student_session'
const cookieOptions = { path: '/api/student', httpOnly: true, secure: true, sameSite: 'strict' as const }
const digestSession = (token: string) => createHash('sha256').update(token).digest('hex')

export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  if (!/^application\/json(?:\s*;|$)/i.test(getHeader(event, 'content-type') || '')) {
    throw createError({ statusCode: 415, statusMessage: 'Expected a JSON request' })
  }
  const body = await readBody<{ action?: string; email?: string; code?: string; eventId?: string }>(event)
  const action = body?.action
  const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/, '')
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!url || !key) throw createError({ statusCode: 503, statusMessage: 'Student Login is temporarily unavailable' })

  async function rpc<T>(name: string, params: Record<string, unknown>): Promise<T> {
    const response = await fetch(url + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: { apikey: key!, Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' },
      body: JSON.stringify(params),
    })
    if (!response.ok) throw createError({ statusCode: 503, statusMessage: 'Student Login is temporarily unavailable' })
    return response.json()
  }

  if (action === 'request' || action === 'verify') {
    const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : ''
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw createError({ statusCode: 400, statusMessage: 'Enter a valid school email' })
    }
    const digestCode = (code: string) => createHmac('sha256', key)
      .update('student-portal\n' + email + '\n' + code).digest('hex')
    if (action === 'request') {
      const code = String(randomInt(1_000_000)).padStart(6, '0')
      if (await rpc<boolean>('student_portal_request', { p_email: email, p_digest: digestCode(code) })) {
        try {
          await sendGraphMail({
            to: email, subject: 'Your School Sports Tracker passcode',
            text: 'Your one-time sign-in code is ' + code + '. It expires in 10 minutes. If you did not request it, you can ignore this email.',
          })
        } catch {
          // The response is the same for all email addresses.
        }
      }
      return { ok: true }
    }

    if (typeof body.code !== 'string' || !/^\d{6}$/.test(body.code)) {
      throw createError({ statusCode: 400, statusMessage: 'Enter the six-digit code' })
    }
    const token = randomBytes(32).toString('base64url')
    const verified = await rpc<boolean>('student_portal_verify', {
      p_email: email, p_digest: digestCode(body.code), p_session: digestSession(token),
    })
    if (!verified) throw createError({ statusCode: 401, statusMessage: 'Invalid or expired passcode' })
    setCookie(event, cookieName, token, { ...cookieOptions, maxAge: 8 * 60 * 60 })
    return { ok: true }
  }

  if (action !== 'view' && action !== 'logout' && action !== 'register' && action !== 'withdraw') {
    throw createError({ statusCode: 400, statusMessage: 'Unknown student portal action' })
  }
  const token = getCookie(event, cookieName)
  if (!token || !/^[A-Za-z0-9_-]{43}$/.test(token)) {
    throw createError({ statusCode: 401, statusMessage: 'Sign in to Student Login' })
  }
  const eventId = body.eventId
  if ((action === 'register' || action === 'withdraw')
    && (typeof eventId !== 'string' || !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(eventId))) {
    throw createError({ statusCode: 400, statusMessage: 'Select a valid event' })
  }
  const data = await rpc<{ error?: string } | null>('student_portal_data', {
    p_session: digestSession(token), p_action: action, p_event: action === 'register' || action === 'withdraw' ? eventId : null,
  })
  if (action === 'logout') deleteCookie(event, cookieName, cookieOptions)
  if (!data) throw createError({ statusCode: 401, statusMessage: 'Your student session has expired' })
  if (data.error) throw createError({ statusCode: 409, statusMessage: data.error })
  if (action === 'view') {
    const session = { p_session: digestSession(token) }
    const [records, progress] = await Promise.all([rpc<unknown[]>('student_portal_records', session), rpc<unknown[]>('student_portal_progress', session)])
    return { ...data, records, progress: progress ?? [] }
  }
  return data
})
