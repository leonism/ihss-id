# IHSS KPI Dictionary

> **Canonical source for:** metric definitions, formulas, denominators, exclusions, edge cases, and reporting rules.
> **Behaviour:** [`PRD.md`](PRD.md). **Schema:** [`ERD.md`](ERD.md). **Decisions:** [ADR 0007](adr/0007-service-utilization-measurement.md).

## 1. Rules

1. Every KPI has one definition. A dashboard label maps to one row in this document.
2. A KPI is either **measured** from operational rows or **unavailable**. An unavailable KPI renders "Belum tersedia", never a zero.
3. Time is stored in UTC; reporting periods use `Asia/Jakarta` and are converted to UTC boundaries.
4. Percentages are returned to one decimal. Hours are returned to two decimals.
5. A metric that cannot identify its denominator returns "not applicable", not a fake number.
6. Historical reports are reproducible from stored rows; no metric depends on the current date except "as of" labels.

## 2. Time Model

| Term | Definition |
|---|---|
| Reporting period | `[start, end)` in Asia/Jakarta, converted to UTC instants |
| In-service interval | From the `equipment_status_history` row where `to_status = 'ACTIVE'` to the next `DECOMMISSIONED`, or to period end |
| Downtime interval | `downtime_records.created_at` → the instant `status = 'RESOLVED'` (event time, not `resolve_date`) |
| Observation time | Union of in-service intervals for the equipment inside the reporting period |
| Unavailable time | Union of downtime intervals clipped to observation time |
| Available time | Observation time minus unavailable time |

`resolve_date` is date-only and is not used for hour math. It is a reporting label only.

## 3. KPI Catalogue

### KPI-01 Equipment Availability

| Field | Definition |
|---|---|
| Question | What share of expected service time was the device available? |
| Formula | `available_time / observation_time × 100` |
| Numerator | Observation time minus union of downtime intervals |
| Denominator | Observation time (in-service intervals inside the period) |
| Unit | Percent, 1 decimal |
| Source | `equipment_status_history`, `downtime_records` |
| Scope | Equipment, facility, region, national |
| Exclusions | Time before first activation; time after decommissioning; time outside the period |
| Overlaps | Unions intervals before subtraction; double-counting is impossible |
| Missing data | If observation time is 0, return "not applicable" |
| Current status | Measured definition; query not implemented |

Worked example: a device active for the full 30-day month (720 h) with two downtime intervals of 10 h and 5 h that do not overlap has availability `(720 − 15) / 720 × 100 = 97.9%`. Overlapping intervals of 10 h and 5 h where 3 h overlap yield 12 h unavailable, not 15 h.

### KPI-02 Mean Time To Repair (MTTR)

| Field | Definition |
|---|---|
| Question | How long does repair take once work starts? |
| Formula | `sum(resolved_hours) / count(resolved downtime records)` |
| Population | Resolved downtime records in the period by `created_at` |
| Exclusions | Active downtime; records with null `resolved_hours`; cancelled tickets (none in v1) |
| Unit | Hours, 2 decimals |
| Scope | Facility, region, national, equipment category |
| Missing data | No resolved records → "not applicable" |
| Current status | Measured definition; `resolved_hours` is written by the ticket-close trigger |

### KPI-03 Downtime Events

| Field | Definition |
|---|---|
| Question | How many downtime incidents occurred? |
| Formula | `count(*)` of `downtime_records` started in the period |
| Unit | Count |
| Exclusions | None; one active downtime per equipment is guaranteed |
| Scope | Facility, region, national |
| Current status | Measured definition |

### KPI-04 Downtime Hours

| Field | Definition |
|---|---|
| Question | How many device-hours were lost? |
| Formula | Sum of interval lengths, clipped to the period and unioned per equipment |
| Unit | Hours, 2 decimals |
| Exclusions | Time outside the period; pre-activation; post-decommission |
| Overlaps | Union per equipment, then sum across equipment |
| Current status | Measured definition |

### KPI-05 SLA Compliance

| Field | Definition |
|---|---|
| Question | What share of tickets met the response SLA? |
| Formula | `tickets responded within SLA / tickets eligible × 100` |
| Eligible | Tickets created in the period with a non-null `sla_deadline` |
| Met | `responded_at <= sla_deadline` |
| Exclusions | Tickets still `PENDING` past deadline are **not** excluded; they are non-compliant |
| Unit | Percent, 1 decimal |
| Scope | Facility, region, national |
| Missing data | No eligible tickets → "not applicable" |
| Current status | Measured definition; `sla_deadline`, `responded_at` exist |

### KPI-06 Preventive Maintenance Compliance

| Field | Definition |
|---|---|
| Question | What share of due PM cycles were completed on time? |
| Formula | `completed_on_time / due_in_period × 100` |
| Due | `due_date` inside the period, `status` either value |
| On time | `status = 'SELESAI'` and `actual_date <= due_date` |
| Exclusions | Schedules for equipment that was decommissioned before `due_date` |
| Unit | Percent, 1 decimal |
| Scope | Facility, region, national, category |
| Missing data | No due schedules → "not applicable" |
| Current status | Measured definition |

### KPI-07 Overdue PM Count

| Field | Definition |
|---|---|
| Question | How many PM cycles are late right now? |
| Formula | `count(*)` where `status = 'BELUM_SELESAI'` and `due_date < today` |
| Scope | Facility, region, national |
| Current status | Measured definition |

### KPI-08 Open Tickets

| Field | Definition |
|---|---|
| Question | How much unresolved fault work exists? |
| Formula | `count(*)` where `status IN ('PENDING','ON_PROGRESS')` |
| Breakdown | By status, fault type, age bucket (`<1d`, `1–3d`, `4–7d`, `>7d`) |
| Current status | Measured definition |

### KPI-09 Equipment Status Mix

| Field | Definition |
|---|---|
| Question | Where are devices in the lifecycle? |
| Formula | Count per `equipment_status`, scoped |
| Unit | Count and percent of scoped equipment |
| Exclusions | None |
| Current status | Measured definition |

### KPI-10 Handover Completion Rate

| Field | Definition |
|---|---|
| Question | What share of delivered devices reached formal handover? |
| Formula | `equipment with handover SELESAI / equipment delivered in period × 100` |
| Denominator | Equipment whose `DELIVERED` status event falls in the period |
| Exclusions | Equipment decommissioned or returned before handover (none in v1) |
| Unit | Percent, 1 decimal |
| Current status | Measured definition |

### KPI-11 Service Utilization

| Field | Definition |
|---|---|
| Question | How much is a device used in service? |
| Formula | **Undefined.** No approved source exists. |
| Why | Utilization needs exam counts or usage hours from a clinical/asset system. IHSS captures faults and maintenance, not clinical use. |
| Current status | **Unavailable.** Do not display, estimate, or infer from ticket counts. |
| Unblock | OD-04 selects an approved data source and import contract. |

Any existing ADR 0007 expectation of a `service_reports` import table is **not implemented**: no such table exists in the baseline. This is recorded in the reconciliation matrix.

### KPI-12 National Coverage

| Field | Definition |
|---|---|
| Question | How many approved facilities are represented? |
| Formula | `count(distinct facility with at least one equipment) / count(approved facilities) × 100` |
| Denominator source | Approved national facility master (OD-03), not the seeded sample |
| Current status | **Unavailable** until the national dataset is approved |

## 4. Scope Rules

| Role | Scope |
|---|---|
| Facility Admin | `facility_id = own` |
| Field Engineer | Assigned facilities only; dashboards are task-oriented, not population KPIs |
| Dinas Kesehatan | Facilities inside active jurisdictions |
| Platform Admin | National |
| Kemenkes | National, read-only |

A scope filter is applied before aggregation. Aggregates never leak a facility name or count outside scope.

## 5. Exclusions and Edge Cases

| Case | Rule |
|---|---|
| Equipment never activated | Excluded from availability and PM compliance |
| Equipment decommissioned mid-period | Observation ends at the decommission instant |
| Downtime starts before period | Clip the start to period start |
| Downtime ends after period | Clip the end to period end |
| Two downtime rows for one equipment | Not possible while active; sequential rows are unioned |
| Ticket reopened | Not supported in v1; a new ticket is created |
| Missing `created_at` | Impossible (`NOT NULL DEFAULT now()`) |
| Timezone | Period boundaries converted from Asia/Jakarta to UTC |
| Leap day / month length | Use actual elapsed hours, not 24 × days |
| Empty population | "Not applicable", not 0% |
| Partial data source outage | Show the last successful timestamp and a stale banner |

## 6. Presentation

| Element | Rule |
|---|---|
| Label | Indonesian label plus English in the tooltip |
| Value | Locale-formatted, unit visible |
| Delta | Compared with the previous equal-length period, only when both are available |
| Sparkline | Optional; must not replace the number |
| Drill-down | Opens the filtered row list behind the KPI |
| Export | Includes the definition version and the period |
| Unavailable | "Belum tersedia" with the reason; never zero |
| Stale | Timestamp and warning strip |

## 7. Testing

| Test | Expected |
|---|---|
| Full-period availability, no downtime | 100.0% |
| 15 h downtime in 720 h | 97.9% (705/720) |
| Overlapping downtime | Union, not sum |
| Downtime crossing period start | Clipped |
| No in-service time | "Not applicable" |
| No resolved downtime | MTTR "not applicable" |
| Scope leak | 0 rows outside facility |
| Unavailable utilization | Rendered as unavailable, never 0 |
| Timezone boundary | A 00:30 WIB event falls in the correct day |

Check: `(720 − 15) / 720 = 705 / 720 = 97.916…%`, which rounds to **97.9%**.

## 8. Known Gaps

1. No KPI query is implemented.
2. KPI-11 and KPI-12 are unavailable by design.
3. PM interval is per category, not per device model; revisit if the programme requires model-level intervals.
4. `downtime_records.resolve_date` is date-only; all hour math uses event timestamps.
5. No materialized view exists; performance work comes after the first real dataset.
