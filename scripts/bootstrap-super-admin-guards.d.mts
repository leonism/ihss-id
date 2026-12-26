export const EXPECTED_PROJECT_REF: string
export const EXPECTED_STAGING_PROJECT_REF: string

export function assertBootstrapTarget(rawUrl: string): {
  isHostedSupabase: boolean
  projectRef: string
  environment: 'staging' | 'production' | 'local'
}

export interface ExistingBootstrapProfile {
  auth_user_id?: string
  email?: string
  username?: string
  full_name?: string
  is_active?: boolean
  is_super_admin?: boolean
  role_name?: string
}

export interface ExpectedBootstrapProfile {
  auth_user_id: string
  email: string
  username: string
  full_name: string
}

export function existingProfileMatches(
  profile: ExistingBootstrapProfile | null | undefined,
  expected: ExpectedBootstrapProfile,
): boolean
