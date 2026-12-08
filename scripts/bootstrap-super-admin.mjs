#!/usr/bin/env node
import { createClient } from '@supabase/supabase-js'

const EXPECTED_PROJECT_REF = 'uitozuuuvypkqdnslsij'

function need(name) {
  const v = process.env[name]
  if (!v) throw new Error(`Missing required env: ${name}`)
  return v
}

const url = need('SUPABASE_URL')
const key = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY
if (!key) throw new Error('Missing required env: SUPABASE_SECRET_KEY or SUPABASE_SERVICE_ROLE_KEY')
const email = need('BOOTSTRAP_EMAIL').toLowerCase()
const password = need('BOOTSTRAP_PASSWORD')
const username = need('BOOTSTRAP_USERNAME')
const fullName = need('BOOTSTRAP_FULL_NAME')
const expectedRef = process.env.BOOTSTRAP_EXPECTED_PROJECT_REF || EXPECTED_PROJECT_REF

const allowProd = process.env.BOOTSTRAP_ALLOW_PRODUCTION === 'true'
const allowSecond = process.env.BOOTSTRAP_ALLOW_SECOND === 'true'
const host = new URL(url).host
const isHostedSupabase = /\.supabase\.co$/i.test(host)
const projectRef = host.split('.')[0] || ''

if (isHostedSupabase) {
  if (projectRef !== expectedRef) throw new Error('Refusing: SUPABASE_URL project ref does not match expected project ref')
  if (!allowProd) throw new Error('Refusing hosted project without BOOTSTRAP_ALLOW_PRODUCTION=true')
} else if (allowProd) {
  // explicit production opt-in is meaningless for local URLs; keep guard simple
  // allow local/CI use
}

const admin = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })

async function findAuthUserByEmail(targetEmail) {
  let page = 1
  for (;;) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 200 })
    if (error) throw error
    const users = data?.users || []
    const found = users.find((u) => (u.email || '').toLowerCase() === targetEmail)
    if (found) return found
    if (users.length < 200) return null
    page += 1
    if (page > 50) throw new Error('User lookup pagination exceeded safety limit')
  }
}

async function main() {
  let authUserId = null
  const existing = await findAuthUserByEmail(email)
  if (existing) {
    authUserId = existing.id
  } else {
    const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true })
    if (error) throw error
    authUserId = data.user.id
  }

  const { data: role, error: roleErr } = await admin.from('roles').select('id,role_name').eq('role_name', 'PLATFORM_ADMIN').single()
  if (roleErr || !role) throw roleErr || new Error('PLATFORM_ADMIN role missing')

  const { data: supers, error: supersErr } = await admin.from('users').select('id,email,is_super_admin,auth_user_id').eq('is_super_admin', true)
  if (supersErr) throw supersErr
  const otherSuper = (supers || []).find((u) => u.auth_user_id !== authUserId)
  if (otherSuper && !allowSecond) throw new Error('Another super-admin exists; set BOOTSTRAP_ALLOW_SECOND=true to proceed')

  const { data: existingProfile, error: profileErr } = await admin
    .from('users')
    .select('id,auth_user_id,email,is_first_login')
    .eq('auth_user_id', authUserId)
    .maybeSingle()
  if (profileErr) throw profileErr

  const payload = {
    auth_user_id: authUserId,
    role_id: role.id,
    username,
    full_name: fullName,
    email,
    is_active: true,
    is_super_admin: true,
  }

  if (existingProfile?.id) {
    if (existingProfile.auth_user_id !== authUserId) throw new Error('Existing profile auth_user_id mismatch')
    // Preserve is_first_login on rerun to avoid resetting an already-completed bootstrap.
    const { error } = await admin.from('users').update(payload).eq('id', existingProfile.id)
    if (error) throw error
  } else {
    const { error } = await admin.from('users').insert({ ...payload, is_first_login: true })
    if (error) throw error
  }

  console.log(JSON.stringify({ ok: true, auth_user_id: authUserId, project_ref: isHostedSupabase ? projectRef : 'local' }))
}

main().catch((e) => { console.error(e.message || 'bootstrap failed'); process.exit(1) })
