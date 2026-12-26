# Phase 4E-02: Operational Dashboard Foundation

**Status:** Repository implementation slice. The dashboard exposes scoped operational record counts only; it does not calculate service-utilization percentages, performance rankings, or national indicators.

## Delivered scope

- GET /api/v1/dashboard/summary returns record counts for equipment, preventive maintenance, fault tickets, distributions, active facilities and unread notifications where the caller's role has the corresponding read permission.
- Every aggregate query uses the caller's Supabase session and Postgres RLS. No service-role reads, caller-supplied facility/region IDs, or cross-scope aggregation are used.
- Sections are omitted when the caller's role lacks the corresponding read permission.
- Counts are raw records in the caller's RLS-visible scope. The response identifies scope=caller_rls and is not cached.
- The bilingual dashboard includes loading, empty, error, stale-data and forbidden states.
- Service-utilization KPI remains explicitly unavailable until its approved source, period, numerator, denominator and missing-data rule are supplied under OD-04.

## Count definitions

| Display | Definition |
|---|---|
| Total equipment | All RLS-visible equipment rows |
| Active equipment | equipment.status = ACTIVE |
| Under maintenance | equipment.status = UNDER_MAINTENANCE |
| Downtime | equipment.status = DOWNTIME |
| Pending PM | maintenance_schedules.status = BELUM_SELESAI |
| Overdue PM | Pending PM with due_date before today's WIB date |
| Open tickets | fault_tickets.status IN (PENDING, ON_PROGRESS) |
| SLA breached | Pending ticket with sla_deadline before current UTC timestamp |
| In delivery | distributions.status = ON_DELIVERY |
| Active facilities | RLS-visible facilities.is_active = true |
| Unread notifications | Own notification rows with is_read = false |

These are operational counts, not utilization or quality KPIs. No percentages or trend comparisons are inferred.

## Explicitly deferred

- Service-utilization KPI and any +15% target: OD-04.
- Scheduled SLA/PM reminders: OD-06.
- Email delivery: OD-09.
- CSV/PDF exports, asynchronous export jobs and durable export state: OD-11.
- National/regional geography reporting: OD-03 and approval of the authoritative BPS release.
- Realtime push updates: OD-05 proof required.
- UAT acceptance: OD-10.

## Verification

- Vitest asserts role-specific section availability.
- Clean-room database CI continues to validate canonical RLS policies and schema contracts.
- Staging deployment and smoke tests are required before merge.
