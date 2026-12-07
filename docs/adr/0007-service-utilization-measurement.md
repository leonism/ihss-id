# ADR 0007: Service Utilization Measurement

- **Status:** Accepted
- **Date:** 2026-12-07

## Context

The BRD links IHSS to patient-visit growth at equipped Puskesmas. That indicator cannot be measured from IHSS operational data, and it must not require patient-identifiable records.

## Decision

- IHSS measures service utilization from **facility-level aggregate reports**, not patient records.
- Phase 2: manual or CSV import of aggregate visit counts per facility per period.
- Phase 3: evaluate ASPAK or Kemenkes reporting feeds.
- No patient identifiers are stored in IHSS.
- The +15% target in the BRD is a planning estimate. It is not presented as a measured outcome until a source, period, scope, denominator, and measurement method are recorded.

## Consequences

- Service utilization is not derived from ticket, equipment, or downtime tables.
- Dashboards label the metric as imported/aggregate, with its reporting period.
- Any causal claim about IHSS causing visit growth requires a controlled comparison and is out of scope for the product UI.
