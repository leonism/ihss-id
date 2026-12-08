#!/usr/bin/env node
import { createClient } from '@supabase/supabase-js'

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

const allowProd = process.env.BOOTSTRAP_ALLOW_PRODUCTION === 'true'
const allowSecond = process.env.BOOTSTRAP_ALLOW_SECOND === 'true'
if (!allowProd && /supabase\.co$/i.test(new URL(url).host) && !/localhost|127\.0\.0\.1/i.test(url)) {
  // heuristic: hosted project requires explicit opt-in
  console.error('Refusing hosted project without BOOTSTRAP_ALLOW_PRODUCTION=true')
  process.exit(2)
}

const admin = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })

async function main() {
  // resolve or create auth user
  let authUserId = null
  const { data: list } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 })
  const existing = list?.users?.find((u) => (u.email || '').toLowerCase() === email)
  if (existing) {
    authUserId = existing.id
  } else {
    const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true })
    if (error) throw error
    authUserId = data.user.id
  }

  // find role
  const { data: role, error: roleErr } = await admin.from('roles').select('id,role_name').eq('role_name', 'PLATFORM_ADMIN').single()
  if (roleErr || !role) throw roleErr || new Error('PLATFORM_ADMIN role missing')

  // check existing super-admins
  const { data: supers } = await admin.from('users').select('id,email,is_super_admin').eq('is_super_admin', true)
  const otherSuper = (supers || []).find((u) => u.email?.toLowerCase() !== email)
  if (otherSuper && !allowSecond) throw new Error('Another super-admin exists; set BOOTSTRAP_ALLOW_SECOND=true to proceed')

  const { data: existingProfile } = await admin.from('users').select('id').eq('auth_user_id', authUserId).maybeSingle()
  const payload = {
    auth_user_id: authUserId,
    role_id: role.id,
    username,
    full_name: fullName,
    email,
    is_active: true,
    is_first_login: true,
    is_super_admin: true,
  }

  if (existingProfile?.id) {
    const { error } = await admin.from('users').update(payload).eq('id', existingProfile.id)
    if (error) throw error
  } else {
    const { error } = await admin.from('users').insert(payload)
    if (error) throw error
  }

  console.log(JSON.stringify({ ok: true, auth_user_id: authUserId, email }))
}

main().catch((e) => { console.error(e.message || 'bootstrap failed'); process.exit(1) })
