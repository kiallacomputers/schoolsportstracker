import { createError } from 'h3'
import { sendGraphMail } from './graphMail'

export async function emailPasswordReset(email: string, url: string, serviceKey: string, origin: string) {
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
}
