// SHA-1 is required by the Pwned Passwords range protocol. Never store the digest.
export async function passwordProblem(value: string): Promise<string> {
  if (value.length < 12 || value.length > 128) return 'Use between 12 and 128 characters.'
  try {
    const digest = await crypto.subtle.digest('SHA-1',new TextEncoder().encode(value))
    const hash = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2,'0')).join('').toUpperCase()
    const response = await fetch('https://api.pwnedpasswords.com/range/' + hash.slice(0,5), {
      headers:{'Add-Padding':'true'}, credentials:'omit', referrerPolicy:'no-referrer',
      redirect:'error', cache:'no-store', signal:AbortSignal.timeout(8000)
    })
    if (!response.ok) throw new Error()
    const lines = (await response.text()).trim().split(/\r?\n/)
    if (!lines.every(line => /^[0-9A-F]{35}:\d+$/i.test(line))) throw new Error()
    if (lines.some(line => line.slice(0,35).toUpperCase() === hash.slice(5) && Number(line.slice(36)) > 0))
      return 'This password has appeared in a data breach. Choose a different password.'
    return ''
  } catch { return 'Password safety check unavailable. Please try again shortly.' }
}
