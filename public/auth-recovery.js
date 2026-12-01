(() => {
  const url = new URL(window.location.href)
  const fragment = new URLSearchParams(url.hash.slice(1))
  if (fragment.get('type') !== 'recovery' &&
      !(url.pathname === '/' && fragment.get('error_code') === 'otp_expired')) return

  const access = fragment.get('access_token')
  const refresh = fragment.get('refresh_token')
  const tokenHash = fragment.get('token_hash')
  if (url.pathname !== '/reset-password') {
    window.location.replace('/reset-password' + url.hash)
    return
  }

  if ((tokenHash || (access && refresh)) && !fragment.has('error')) {
    window.takeSportsTrackerRecovery = () => {
      delete window.takeSportsTrackerRecovery
      return tokenHash ? { token_hash: tokenHash } : { access_token: access, refresh_token: refresh }
    }
  }
  window.history.replaceState(window.history.state, '', '/reset-password')
})()
