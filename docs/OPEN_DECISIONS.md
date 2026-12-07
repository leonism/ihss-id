# Open Decisions

Items here are not closed. Each entry names the decision owner, the blocking impact, and the evidence needed to close it. Do not implement a workaround that silently chooses an answer.

| ID | Decision | Status | Owner | Impact if unresolved | Evidence needed |
|---|---|---|---|---|---|
| OD-01 | Remote `ihss` Supabase project holds a different prototype schema (55 applied migrations, tables such as `distribution_logs` and `products`). Decide: reset it to this baseline, or create a new project and archive the old one. | **Blocked** | Engineering lead | The documented schema and the deployed schema disagree; no safe deployment target. | Written decision, backup/export of any existing data, approved maintenance window. |
| OD-02 | Data residency: `TECH_STACK` claims Indonesian locality controls, but the current project region is `ap-northeast-1` (Tokyo). Choose a compliant region or record an accepted exception. | **Open** | Kemenkes + engineering lead | Potential regulatory non-compliance. | Written residency requirement and approved region. |
| OD-03 | National BPS reference dataset: which official release (38 provinces, kab/kota and kecamatan codes) is imported, and who signs it off? | **Open** | Data owner | Facility onboarding cannot be validated against authoritative geography. | Source file, release date, checksum, sign-off. |
| OD-04 | Service-utilization data source and measurement period (ADR 0007 fixes the method, not the source). | **Open** | Kemenkes programme owner | The +15% target remains unmeasurable. | Named report/feed, period, scope, denominator. |
| OD-05 | Realtime transport: PRD says WebSocket; Supabase Realtime is the stack default. Confirm it satisfies the dashboard/notification requirement. | **Open** | Architecture | Possible rework of live-update paths. | Spike or documented acceptance of Supabase Realtime. |
| OD-06 | Background job ownership: which Cloudflare Queue/Cron deployment owns SLA scan, PM reminders, and notification fan-out, and who operates it? | **Open** | Platform owner | Idempotent jobs exist in schema but have no runtime owner. | Deployed worker/queue names, schedule, alerting owner. |
| OD-07 | First-login password change enforcement: Supabase Auth supports password update, but mandatory interception is application behavior. Confirm the exact UX and bypass rules. | **Open** | Product + security | A user could skip the forced change. | Approved flow and server-side guard. |
| OD-08 | Storage retention: how long are evidence, handover, training, and service-report files retained, and who can purge them? | **Open** | Compliance owner | Unbounded personal/operational data retention. | Retention schedule and purge procedure. |
| OD-09 | Email delivery: validate Supabase built-in email quotas against national notification volume, or select an external provider. | **Open** | Platform owner | Notification delivery may fail at scale. | Quota test or provider decision. |
| OD-10 | UAT scheduling, participant list, and sign-off authority. | **Open** | Kemenkes UAT coordinator | UAT cannot start. | Confirmed dates and named participants. |

Closed decisions are recorded in [`adr/`](adr/README.md). This file must be updated when an item closes; do not leave a stale open item.
