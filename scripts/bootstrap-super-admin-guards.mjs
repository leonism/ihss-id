export const EXPECTED_PROJECT_REF = 'uitozuuuvypkqdnslsij'

export function assertBootstrapTarget(rawUrl) {
  let target
  try {
    target = new URL(rawUrl)
  } catch {
    throw new Error('Refusing: SUPABASE_URL is not a valid URL')
  }

  const host = target.hostname.toLowerCase()
  const hostedMatch = host.match(/^([a-z0-9-]+)\.supabase\.co$/)
  if (hostedMatch) {
    if (hostedMatch[1] !== EXPECTED_PROJECT_REF) {
      throw new Error('Refusing: SUPABASE_URL project ref does not match the pinned project ref')
    }
    if (target.protocol !== 'https:') {
      throw new Error('Refusing: hosted Supabase URLs must use HTTPS')
    }
    return { isHostedSupabase: true, projectRef: hostedMatch[1] }
  }

  const localHosts = new Set(['localhost', '127.0.0.1'])
  if (localHosts.has(host) && (target.protocol === 'http:' || target.protocol === 'https:')) {
    return { isHostedSupabase: false, projectRef: 'local' }
  }

  throw new Error('Refusing: target must be the pinned Supabase project or a local Supabase instance')
}

export function existingProfileMatches(profile, expected) {
  return Boolean(
    profile
    && profile.auth_user_id === expected.auth_user_id
    && profile.email?.toLowerCase() === expected.email.toLowerCase()
    && profile.username === expected.username
    && profile.full_name === expected.full_name
    && profile.is_active === true
    && profile.is_super_admin === true
    && profile.role_name === 'PLATFORM_ADMIN',
  )
}
