# Performance and Resilience Validation Plan

**Status:** Test plan only. No production performance target, availability SLO, concurrency target or capacity figure is assumed.

## 1. Objectives

Prove that the application remains correct and responsive under representative business load, concurrency, partial dependency failure and recovery. Performance tests must evaluate business workflows, not only static health endpoints.

## 2. Targets that require approval

The following values must be agreed by the service owner, product owner and platform owner before load acceptance:

| Measure | Required approved value |
|---|---|
| Availability objective and measurement window | **OPEN** |
| API p50 / p95 / p99 latency by workflow | **OPEN** |
| Throughput by workflow and peak period | **OPEN** |
| Concurrent active users / request mix | **OPEN** |
| Error-rate budget and retry budget | **OPEN** |
| Database CPU/connection/IO thresholds | **OPEN** |
| Worker CPU/subrequest/memory assumptions | **OPEN** |
| Rate-limit capacity and acceptable false-positive rate | **OPEN** |
| Recovery behavior and degradation expectations | **OPEN** |
| RPO/RTO | OD-16 |

Do not claim a numeric performance target, national-scale capacity, or any performance result without a source-approved target and reproducible measurement.

## 3. Test environments and data

- Run baseline tests in an isolated staging/UAT environment or disposable infrastructure that matches the intended production topology.
- Use synthetic users, facilities, equipment, tickets, documents and event histories.
- Use representative data volume and indexes only after the data owner approves the fixture.
- Never point a load generator at the live hosted Supabase project without a separately approved exercise.
- Record app commit, Worker version, PostgreSQL version, schema migration version, environment region, dataset size, test tool version, test profile and timestamp.

## 4. Workload profiles

| Profile | Scenario | Purpose |
|---|---|---|
| Baseline | Normal read/write mix for user, equipment, ticket and reporting workflows | Establish latency/error baseline |
| Ramp | Gradually increase concurrent sessions and request rate | Identify saturation and queue buildup |
| Peak | Business-approved peak mix, including concurrent list/detail and mutation operations | Confirm approved peak requirements |
| Burst | Short spike in login, notification or equipment reads | Verify rate limiting and graceful degradation |
| Soak | Sustained normal workload over an approved interval | Detect memory, connection and queue leaks |
| Contention | Concurrent updates, idempotency duplicate claims and scope changes | Verify serialization and conflict behavior |
| Failure injection | Simulate Supabase, rate-limiter, Storage and email/job dependency outages in staging | Verify fail-closed, retries and recovery |
| Recovery | Restore dependency connectivity and reconcile queued/uncertain operations | Verify no duplicates or lost work |

## 5. Correctness under load

Performance acceptance is invalid unless data correctness also passes:

- same idempotency key and payload returns the saved result;
- same key with a different payload returns conflict;
- concurrent duplicate requests do not execute a mutation twice;
- expired/unknown external side effects are reconciled, not blindly retried;
- RLS remains enforced at all concurrency levels;
- role or scope revocation takes effect on subsequent requests;
- audit entries remain accurate and are not duplicated by replay;
- background jobs do not duplicate SLA, downtime, PM or notification records;
- exports are bounded and isolated by caller scope;
- rate limiter fails closed where configured as mandatory.

## 6. Resilience and degradation

Document and test expected behavior separately for:
- Supabase DB unavailable;
- Supabase Auth unavailable;
- Storage unavailable;
- Cloudflare rate-limiter binding missing or failing;
- notification/email provider unavailable;
- scheduled worker or queue delayed;
- network interruption during client mutation;
- timeout after unknown external side effect;
- expired session, revoked role or deactivated account.

Do not introduce fallback paths that bypass RLS, MFA, audit or rate limits. Prefer a clear dependency-unavailable response and a safe retry/reconciliation path.

## 7. Evidence report template

| Field | Recorded value |
|---|---|
| Test ID and profile | **OPEN** |
| Approved target/SLO | **OPEN** |
| Environment and region | **OPEN** |
| Application commit / Worker version | **OPEN** |
| Database version / migration version | **OPEN** |
| Dataset shape / volume | **OPEN** |
| Test tool/version | **OPEN** |
| Concurrent users and request mix | **OPEN** |
| Duration / warm-up / ramp | **OPEN** |
| p50 / p95 / p99 latency | **OPEN** |
| Throughput | **OPEN** |
| Error rate and error distribution | **OPEN** |
| Database and Worker telemetry | **OPEN** |
| Correctness regression results | **OPEN** |
| Bottlenecks and remediation | **OPEN** |
| Retest result / reviewer | **OPEN** |

## 8. Exit criteria

5F is accepted only when the approved workload profiles meet agreed targets, no security/data-correctness regression occurs, dependency failure behavior is demonstrated, bottlenecks have owners, and the platform owner signs the capacity assumptions. Health/readiness endpoint latency alone is not application performance acceptance.
