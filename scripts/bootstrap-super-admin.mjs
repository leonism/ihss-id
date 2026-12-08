#!/usr/bin/env node
import { createClient } from '@supabase/supabase-js'
import { assertBootstrapTarget, existingProfileMatches } from './bootstrap-super-admin-guards.mjs'

function need(name) {
  const value = process.env[name]
  if (!value) throw new Error(`Missing required env: ${name}`)
  return value
}

const url = need('SUPABASE_URL')
const key = process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY
if (!key) throw new Error('Missing required env: SUPABASE_SECRET_KEY or SUPABASE_SERVICE_ROLE_KEY')

const email = need('BOOTSTRAP_EMAIL').trim().toLowerCase()
const password = need('BOOTSTRAP_PASSWORD')
const username = need('BOOTSTRAP_USERNAME').trim()
const fullName = need('BOOTSTRAP_FULL_NAME').trim()
const allowProduction = process.env.BOOTSTRAP_ALLOW_PRODUCTION === 'true'
const allowSecond = process.env.BOOTSTRAP_ALLOW_SECOND === 'true'
const target = assertBootstrapTarget(url)

if (target.isHostedSupabase && !allowProduction) {
  throw new Error('Refusing hosted project without BOOTSTRAP_ALLOW_PRODUCTION=true')
}

const admin = createClient(url, key, {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
})

async function findAuthUserByEmail(targetEmail) {
  for (let page = 1; page <= 50; page += 1) {
    const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 200 })
    if (error) throw error
    const users = data?.users || []
    const found = users.find(user => (user.email || '').toLowerCase() === targetEmail)
    if (found) return found
    if (users.length < 200) return null
  }
  throw new Error('User lookup pagination exceeded safety limit')
}

async function findProfile(column, value) {
  const { data, error } = await admin
    .from('users')
    .select('id,auth_user_id,email,username,full_name,is_active,is_first_login,is_super_admin,roles!inner(role_name)')
    .eq(column, value)
    .maybeSingle()

  if (error) throw error
  if (!data) return null
  return { ...data, role_name: data.roles?.role_name }
}

async function main() {
  // Resolve all database preconditions before creating an Auth account.
  const { data: role, error: roleError } = await admin
    .from('roles')
    .select('id,role_name')
    .eq('role_name', 'PLATFORM_ADMIN')
    .single()
  if (roleError || !role) throw roleError || new Error('PLATFORM_ADMIN role missing')

  const existingAuthUser = await findAuthUserByEmail(email)
  const authUserId = existingAuthUser?.id || null
  const existingByEmail = await findProfile('email', email)
  const existingByUsername = await findProfile('username', username)
  const existingProfile = authUserId ? await findProfile('auth_user_id', authUserId) : null

  for (const profile of [existingByEmail, existingByUsername]) {
    if (profile && profile.auth_user_id !== authUserId) {
      throw new Error('Refusing: email or username is already assigned to another application user')
    }
  }

  if (existingProfile) {
    const expected = {
      auth_user_id: authUserId,
      email,
      username,
      full_name: fullName,
    }
    if (!existingProfileMatches(existingProfile, expected)) {
      throw new Error('Refusing: existing application profile differs from the requested bootstrap identity; no fields were changed')
    }

    console.log(JSON.stringify({ ok: true, action: 'already_configured', auth_user_id: authUserId, project_ref: target.projectRef }))
    return
  }

  const { data: superAdmins, error: superAdminError } = await admin
    .from('users')
    .select('id,auth_user_id')
    .eq('is_super_admin', true)
  if (superAdminError) throw superAdminError

  const otherSuperAdmin = (superAdmins || []).find(user => user.auth_user_id !== authUserId)
  if (otherSuperAdmin && !allowSecond) {
    throw new Error('Another super-admin exists; set BOOTSTRAP_ALLOW_SECOND=true to provision an additional account')
  }

  let createdAuthUserId = authUserId
  let createdAuthUserHere = false

  if (!createdAuthUserId) {
    const { data, error } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
    })
    if (error || !data.user) throw error || new Error('Auth user creation returned no user')
    createdAuthUserId = data.user.id
    createdAuthUserHere = true
  }

  const { error: insertError } = await admin.from('users').insert({
    auth_user_id: createdAuthUserId,
    role_id: role.id,
    username,
    full_name: fullName,
    email,
    is_active: true,
    is_super_admin: true,
    is_first_login: true,
  })

  if (insertError) {
    if (createdAuthUserHere) {
      const { error: rollbackError } = await admin.auth.admin.deleteUser(createdAuthUserId)
      if (rollbackError) {
        throw new Error('Profile creation failed and the newly created Auth user could not be rolled back; inspect this local/approved target before retrying')
      }
    }
    throw insertError
  }

  // The users INSERT already emits the canonical row-trigger audit record.
  // Do not create a duplicate manual role/super-admin audit row here.
  console.log(JSON.stringify({ ok: true, action: 'created', auth_user_id: createdAuthUserId, project_ref: target.projectRef }))
}

main().catch(error => {
  console.error(error?.message || 'bootstrap failed')
  process.exit(1)
})
