import { fail, meta } from '../../../utils/auth-contract'
import { requireIdentity } from '../../../utils/identity'
import { permissionsForRole } from '../../../utils/permissions'
import { createSupabaseServerClient } from '../../../utils/supabase'
import { todayWibDate } from '../../../utils/maintenance'

type CountResult = { count: number | null; error: { message: string } | null }

async function countRows(query: PromiseLike<CountResult>): Promise<number> {
  const { count, error } = await query
  if (error) throw new Error('Dashboard query failed')
  return count ?? 0
}

export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event)
  const permissions = new Set(permissionsForRole(identity.role_name, identity.is_super_admin))
  const supabase = createSupabaseServerClient(event)
  const sections: Record<string, Record<string, number>> = {}
  const tasks: Promise<void>[] = []
  const today = todayWibDate()
  const now = new Date().toISOString()

  // Every aggregate uses the caller's session and Postgres RLS.
  if (permissions.has('equipment.read')) {
    tasks.push((async () => {
      const [total, active, underMaintenance, downtime] = await Promise.all([
        countRows(supabase.from('equipment').select('id', { count: 'exact', head: true })),
        countRows(supabase.from('equipment').select('id', { count: 'exact', head: true }).eq('status', 'ACTIVE')),
        countRows(supabase.from('equipment').select('id', { count: 'exact', head: true }).eq('status', 'UNDER_MAINTENANCE')),
        countRows(supabase.from('equipment').select('id', { count: 'exact', head: true }).eq('status', 'DOWNTIME')),
      ])
      sections.equipment = { total, active, under_maintenance: underMaintenance, downtime }
    })())
  }

  if (permissions.has('pm.read')) {
    tasks.push((async () => {
      const [pending, overdue] = await Promise.all([
        countRows(supabase.from('maintenance_schedules').select('id', { count: 'exact', head: true }).eq('status', 'BELUM_SELESAI')),
        countRows(supabase.from('maintenance_schedules').select('id', { count: 'exact', head: true }).eq('status', 'BELUM_SELESAI').lt('due_date', today)),
      ])
      sections.maintenance = { pending, overdue }
    })())
  }

  if (permissions.has('ticket.read')) {
    tasks.push((async () => {
      const [open, slaBreached] = await Promise.all([
        countRows(supabase.from('fault_tickets').select('id', { count: 'exact', head: true }).in('status', ['PENDING', 'ON_PROGRESS'])),
        countRows(supabase.from('fault_tickets').select('id', { count: 'exact', head: true }).eq('status', 'PENDING').lt('sla_deadline', now)),
      ])
      sections.tickets = { open, sla_breached: slaBreached }
    })())
  }

  if (permissions.has('distribution.read')) {
    tasks.push((async () => {
      const onDelivery = await countRows(
        supabase.from('distributions').select('id', { count: 'exact', head: true }).eq('status', 'ON_DELIVERY'),
      )
      sections.distributions = { on_delivery: onDelivery }
    })())
  }

  if (permissions.has('reference.read')) {
    tasks.push((async () => {
      const active = await countRows(
        supabase.from('facilities').select('id', { count: 'exact', head: true }).eq('is_active', true),
      )
      sections.facilities = { active }
    })())
  }

  if (permissions.has('notification.read')) {
    tasks.push((async () => {
      const unread = await countRows(
        supabase.from('notifications').select('id', { count: 'exact', head: true }).eq('is_read', false),
      )
      sections.notifications = { unread }
    })())
  }

  try {
    await Promise.all(tasks)
  } catch {
    fail(event, 503, 'DEPENDENCY_UNAVAILABLE', 'Ringkasan dashboard tidak dapat dimuat saat ini.')
  }

  setHeader(event, 'Cache-Control', 'private, no-store, max-age=0')
  return {
    success: true,
    data: {
      sections,
      utilization: {
        available: false,
        reason: 'APPROVED_SOURCE_AND_DENOMINATOR_REQUIRED',
      },
    },
    meta: { ...meta(event), generated_at: now, scope: 'caller_rls' },
  }
})
