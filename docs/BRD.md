# **INDONESIA HEALTH SYSTEMS STRENGTHENING (IHSS)**

> **Canonical source for:** business problem, stakeholders, current/future state, business requirements, KPIs, constraints, and risks.

_Equipment Lifecycle & Service Utilization Management_

## Business Requirements Document (BRD)

## Table of Contents

- [**INDONESIA HEALTH SYSTEMS STRENGTHENING**](#indonesia-health-systems-strengthening)
- [**(IHSS)**](#ihss)
  - [Business Requirements Document (BRD)](#business-requirements-document-brd)
- [A. Executive Summary](#a-executive-summary)
  - [A.1 Problem Statement](#a1-problem-statement)
  - [A.2 Strategic Alignment](#a2-strategic-alignment)
  - [A.3 Expected Impact (KPIs)](#a3-expected-impact-kpis)
- [B. Stakeholder Analysis](#b-stakeholder-analysis)
- [C. Current State Analysis (As-Is)](#c-current-state-analysis-as-is)
  - [C.1 Equipment Tracking & Registry](#c1-equipment-tracking-registry)
  - [C.2 Key Pain Points](#c2-key-pain-points)
- [D. Future State Vision (To-Be)](#d-future-state-vision-to-be)
  - [D.1 Centralized Equipment Registry](#d1-centralized-equipment-registry)
  - [D.2 End-to-End Lifecycle Tracking](#d2-end-to-end-lifecycle-tracking)
  - [D.3 Real-Time Monitoring Dashboard](#d3-real-time-monitoring-dashboard)
  - [D.4 Structured Fault Management with SLA](#d4-structured-fault-management-with-sla)
  - [D.5 Compliance & Document Automation](#d5-compliance-document-automation)
- [E. Business Requirements](#e-business-requirements)
  - [E.1 Equipment Lifecycle Management](#e1-equipment-lifecycle-management)
  - [E.2 Distribution & Delivery Requirements](#e2-distribution-delivery-requirements)
  - [E.3 Functional Testing & Training Requirements](#e3-functional-testing-training-requirements)
  - [E.4 Formal Handover Requirements](#e4-formal-handover-requirements)
  - [E.5 Maintenance Requirements](#e5-maintenance-requirements)
  - [E.6 Fault Reporting & Downtime Requirements](#e6-fault-reporting-downtime-requirements)
  - [E.7 Reporting & Compliance Requirements](#e7-reporting-compliance-requirements)
- [F. Success Metrics & KPIs](#f-success-metrics-kpis)
- [G. Constraints & Risk Register](#g-constraints-risk-register)

# A. Executive Summary

## A.1 Problem Statement

Indonesia's public health infrastructure faces a critical dual crisis: significant gaps in functional medical equipment availability at the point of care, and chronic underutilization of public health services. Kementerian Kesehatan reporting is often cited for an estimate that up to 40% of medical devices in Puskesmas and district hospitals (RSUD) are non-functional at any given time due to deferred maintenance, inadequate tracking, and fragmented procurement cycles. That figure is an unverified planning estimate until a source, period, scope, and denominator are recorded (see A.3).

The existing system relies on manual Excel-based inventories, paper work orders, and periodic phone-based reporting — all of which introduce delays, data loss, and an inability to act proactively. The IHSS platform (ihss.example.org), developed by IHSS Contributors, addresses this systemic failure through a centralized, real-time digital lifecycle management platform.

## A.2 Strategic Alignment

| Strategic Framework | IHSS Alignment |
| ------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| RPJMN 2025–2029 | Current national planning framework (RPJMN 2020–2024 is retained only as historical context). Strengthening primary health services and equitable distribution across all 38 provinces. IHSS supports Pilar Transformasi Layanan Primer. |
| SDG Goal 3 (Good Health & Well-being) | Ensure healthy lives and promote well-being for all. IHSS improves service availability (SDG 3.8) and facility functionality. |
| JKN / BPJS Kesehatan | Improved equipment uptime directly increases JKN claim eligibility and facility accreditation (FKTP) scores under BPJS. |
| Transformasi Kesehatan Kemenkes | Pillar 3: Strengthening primary care (Puskesmas); Pillar 5: Health technology transformation and digital health ecosystem. |
| UU No. 17/2023 Kesehatan | Mandates accountability of medical device procurement, distribution, and post-market surveillance — all enabled by IHSS. |
| Perpres No. 18/2020 RPJMN | National KPI alignment on health facility functionality ratios and service coverage benchmarks. |

## A.3 Expected Impact (KPIs)

| KPI | Baseline (Est.) | Target — 12 months | Target — 36 months |
| ------------------------------------- | --------------- | ------------------ | ------------------ |
| Equipment Functional Uptime (%) | ~60% | `≥ 90%` | `≥ 95%` |
| Mean Time to Repair (MTTR) | ~21 days | `≤ 7 days` | `≤ 5 days` |
| Preventive Maintenance Compliance | ~30% | `≥ 80%` | `≥ 90%` |
| Fault Ticket Response Rate (24hr SLA) | <40% | `≥ 95%` | `≥ 99%` |
| Equipment Data Coverage (digital) | ~30% | 100% | 100% |
| Training Completion Rate | ~50% | `≥ 95%` | `≥ 98%` |
| Formal Handover Completion Rate | <60% | 100% | 100% |
| User Adoption (weekly active facilities) | Baseline TBD | `≥ 80%` | `≥ 95%` |
| Patient Visit Growth (Puskesmas) | Baseline TBD | +15% | +35% |

> **Evidence status:** The 40% non-functional baseline and every KPI baseline in this table are planning estimates, not measured IHSS data. Each must be replaced with an authoritative source before it is used for programme accountability. Record at minimum: source document, publication period, geographic scope, population/denominator, and measurement method. Patient-visit growth is a downstream service-utilization indicator; it cannot be attributed to IHSS without a controlled comparison. Do not present these numbers to Kemenkes as measured outcomes until that evidence exists.

# B. Stakeholder Analysis

| Stakeholder | Role / Authority | Primary Needs | Engagement Level |
| ----------------------------------------- | --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- | ---------------------------------- |
| **Kementerian Kesehatan (Pusat)** | Policy owner, funding authority, national oversight body | National KPI dashboards, compliance reporting, ASPAK integration, RPJMN accountability data | High — final program approver |
| **Dinas Kesehatan (Provinsi / Kab/Kota)** | Regional health authority overseeing facilities in their jurisdiction | Regional equipment inventory, downtime summaries, training compliance per Puskesmas/RSUD | High — daily operational oversight |
| **Puskesmas / RSUD Facility Admin** | Data entry, equipment custody, operations coordination | Distribution tracking, functional test recording, fault reporting, document templates | High — primary daily users |
| **Biomedical Engineer / Technician** | Field installation, testing, and maintenance execution | Work order management, maintenance checklists, service history, proof document upload | High — field operations |
| **IHSS Contributors Admin** | Platform developer, distributor, after-sales service provider | Delivery logistics, ticket SLA management, work order assignment, customer support | High — system operator & owner |
| **BPJS / JKN Auditors** | Claims validation, facility accreditation verification | Equipment availability records, service logs, proof of compliance for FKTP recertification | Medium — periodic audit |
| **Patients (indirect beneficiaries)** | Recipients of healthcare services enabled by functional equipment | Access to available, functional, and safe healthcare services at public facilities | Low — not direct system users |

# C. Current State Analysis (As-Is)

## C.1 Equipment Tracking & Registry

Medical equipment tracking across Indonesia's ~10,000 Puskesmas and ~2,800 public hospitals is currently conducted through:

- Manual spreadsheets maintained per-facility with no central aggregation or version control
- ASPAK (Aplikasi Sarana, Prasarana, dan Alat Kesehatan) — Kemenkes inventory system used for static records, updated infrequently and not connected to maintenance or utilization workflows
- Paper-based delivery receipts (BASTO delivery) with no digital audit trail
- WhatsApp and phone-based fault reporting to distributors and Dinas Kesehatan — no ticket tracking, no SLA

## C.2 Key Pain Points

| Problem Area | Current State | Business Impact |
| -------------------------- | ------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| **Equipment Registry** | Manual Excel per facility; no central source of truth; frequent ghost assets and duplicates | Inability to determine national equipment functional status; inaccurate procurement planning |
| **Maintenance Scheduling** | Ad hoc and reactive; no preventive maintenance calendar or system-generated reminders | High MTTR (21+ days); equipment remains non-functional for weeks; patient care disrupted |
| **Downtime Tracking** | Not tracked systematically; no SLA enforcement on repairs; no accountability mechanism | No data for planning interventions; poor visibility for Kemenkes and Dinas Kesehatan |
| **Delivery Verification** | Paper BASTO delivery signed manually; no digitized receipt; disputes on delivery quantity/condition | No real-time logistics visibility; delays in commissioning equipment into service |
| **Training Records** | Manual certificates; training compliance not tracked centrally; no pass/fail system | Devices operated incorrectly; higher breakdown rates; patient safety risk |
| **Fault Reporting** | Verbal or WhatsApp; no ticket system; no SLA; no follow-up tracking | Slow response; high downtime duration; no audit trail for accountability |
| **ASPAK Compliance** | Periodic manual updates by facility staff; often months out of date | Outdated national data; distorted planning by Kemenkes; JKN accreditation risk |

# D. Future State Vision (To-Be)

## D.1 Centralized Equipment Registry

A single, authoritative source of truth for all medical devices distributed under IHSS programs. Each asset carries a unique product code and serial number, is assigned to a specific facility, and transitions through defined lifecycle statuses — all tracked in real time and accessible to authorized stakeholders at facility, regional, and national levels.

## D.2 End-to-End Lifecycle Tracking

```mermaid
flowchart LR
    A[Procurement] --> B[Distribution\nPengiriman]
    B --> C[Delivery Confirmation\nTanda Terima]
    C --> D[Installation & Functional Test\nUji Fungsi]
    D --> E[Operational Training\nPelatihan]
    E --> F[Formal Handover\nSerah Terima]
    F --> G[Active Use\n+ Preventive Maintenance]
    G --> H[Fault Reporting\nLaporan Kendala]
    H --> I[Repair / Resolution]
    I --> G
    G --> J[Decommission]
```

All lifecycle events are timestamped, attributed to specific users, and preserved in an immutable audit log.

## D.3 Real-Time Monitoring Dashboard

Multi-tiered dashboards tailored to each stakeholder level: Facility Admins see their equipment and ticket status; Dinas Kesehatan officers view regional aggregates and compliance rates; Kemenkes policy makers access national KPI heatmaps and program impact indicators. Dashboards update in real time via WebSocket connections.

## D.4 Structured Fault Management with SLA

A formal digital ticketing system replaces WhatsApp-based reporting. Each ticket is auto-numbered, timestamped, and assigned a 24-hour SLA for Admin response. Escalation is automatic: if no response in 24 hours, the system flags the ticket and creates a Downtime record. The resolution requires a digital Berita Acara Penyelesaian Keluhan to close the ticket, ensuring full accountability.

## D.5 Compliance & Document Automation

Official government documents — BASTO, STTB, BA Instalasi, BA Uji Fungsi, BA Pelatihan Operasional, BA Update ASPAK, BA Penyelesaian Keluhan — are generated, stored, and made downloadable directly within the platform. ASPAK-compatible data exports are automated, reducing manual compliance burden by an estimated 70%.

# E. Business Requirements

## E.1 Equipment Lifecycle Management

| BR-ID | Requirement | Priority |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| BR-EQ-01 | The system shall maintain a master registry of all medical devices with unique asset codes, serial numbers, product codes, categories, and current facility assignment. | Must Have |
| BR-EQ-02 | The system shall support multi-unit distributions where a single delivery batch (resi) contains multiple device serial numbers. | Must Have |
| BR-EQ-03 | `System shall track equipment status transitions across the lifecycle (with maintenance/downtime loops): Pending Delivery → On Delivery → Delivered → Installation → Functional Test → Training → Formal Handover → Active, and Active <-> Under Maintenance/Downtime, Active/Downtime -> Decommissioned.` Canonical matrix: see PRD D.4. | Must Have |
| BR-EQ-04 | The system shall generate unique QR codes per asset for field scanning by technicians and facility staff. | Should Have |
| BR-EQ-05 | The system shall record ASPAK update status and generate ASPAK-compatible data exports per facility. | Must Have |
| BR-EQ-06 | The system shall support bulk import of existing asset data via CSV/Excel templates. | Must Have |

## E.2 Distribution & Delivery Requirements

| BR-ID | Requirement | Priority |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------------- | --------- |
| BR-DIST-01 | The system shall track each shipment with resi number, dispatch date, estimated and actual delivery date, and facility receipt confirmation. | Must Have |
| BR-DIST-02 | The system shall capture receiver information (name, jabatan, phone, email) digitally at time of receipt. | Must Have |
| BR-DIST-03 | The system shall generate/store digital handover documents (STTB, BASTO handover, BA ASPAK) and delivery receipts, downloadable by authorized users. | Must Have |
| BR-DIST-04 | The system shall notify the Facility Admin when a shipment is initiated and when it arrives at the facility. | Must Have |
| BR-DIST-05 | The Facility Admin shall be able to confirm receipt and upload signed delivery documents within the system. | Must Have |

## E.3 Functional Testing & Training Requirements

| BR-ID | Requirement | Priority |
| --------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | --------- |
| BR-UFT-01 | System shall create a Uji Fungsi record per serial number post-delivery, capturing installation date, test date, technician, results, and pass/fail status. | Must Have |
| BR-UFT-02 | System shall store the Berita Acara Uji Fungsi (BAUF) document, downloadable by facility and Dinas Kesehatan. | Must Have |
| BR-PLT-01 | System shall manage Pelatihan scheduling per device per facility, capturing trainer name, date, participants, and outcome. | Must Have |
| BR-PLT-02 | `System shall track training status: Menunggu Jadwal → Terjadwal → Lulus / Gagal.` | Must Have |
| BR-PLT-03 | The system shall store training certificates and BA Pelatihan Operasional documents. | Must Have |

## E.4 Formal Handover Requirements

| BR-ID | Requirement | Priority |
| -------- | -------------------------------------------------------------------------------------------------------------------------------------- | --------- |
| BR-ST-01 | The system shall manage the formal Serah Terima (handover) of each device from the provider/platform to the health facility, with required document uploads. | Must Have |
| BR-ST-02 | Handover status shall be visible to Dinas Kesehatan and Kemenkes for compliance monitoring. | Must Have |
| BR-ST-03 | System shall prevent a device from entering Active status without a completed Serah Terima. | Must Have |

## E.5 Maintenance Requirements

| BR-ID | Requirement | Priority |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| BR-MNT-01 | The system shall generate preventive maintenance schedules per device based on manufacturer-defined intervals (e.g., every 6 months for Overhaul). | Must Have |
| BR-MNT-02 | System shall allow authorized users to log maintenance completion with execution date and proof document upload (max 5MB). | Must Have |
| BR-MNT-03 | Upon logging maintenance completion, the system shall automatically create the next maintenance schedule with 'Belum Selesai' status and incremented counter. | Must Have |
| BR-MNT-04 | The system shall track a maintenance counter per device and display due dates prominently. | Must Have |
| BR-MNT-05 | System shall alert the Facility Admin and Platform Admin 14 days before a maintenance due date. | Should Have |

## E.6 Fault Reporting & Downtime Requirements

| BR-ID | Requirement | Priority |
| -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------- |
| BR-LK-01 | The system shall provide a fault reporting module allowing the Facility Admin to submit tickets specifying: device, serial number, fault type (Hardware/Software/Power/Battery), description, admin contact, and evidence upload. | Must Have |
| BR-LK-02 | `System shall track ticket lifecycle: Pending → On Progress → Selesai.` | Must Have |
| BR-LK-03 | The system shall allow bidirectional messaging between the Facility Admin and Platform Admin within each ticket (Histori Tanggapan). | Must Have |
| BR-LK-04 | Platform Admin shall assign a follow-up action (Service / Return / Diskusi) for each ticket before it transitions to On Progress. | Must Have |
| BR-LK-05 | System shall automatically mark a device as Downtime when: (a) a Platform Admin assigns a follow-up action, OR (b) 24 hours pass without any Platform Admin response. | Must Have |
| BR-LK-06 | The system shall require a BA Penyelesaian Keluhan to be uploaded before a ticket can be marked Selesai. | Must Have |
| BR-DT-01 | Monitoring Downtime dashboard shall display: device name, serial, problem type, follow-up action, note, created date, resolve date, resolved hours, and current status. | Must Have |

## E.7 Reporting & Compliance Requirements

| BR-ID | Requirement | Priority |
| --------- | --------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| BR-RPT-01 | The system shall provide role-scoped reporting: facility-level for Facility Admin, regional for Dinas Kesehatan, national for Kemenkes. | Must Have |
| BR-RPT-02 | The system shall export ASPAK-compatible CSV reports per facility on demand. | Must Have |
| BR-RPT-03 | The system shall generate downtime reports by facility, region, device type, and time period. | Must Have |
| BR-RPT-04 | All user actions on critical data shall be logged in an immutable audit trail (user, timestamp, before/after). | Must Have |
| BR-RPT-05 | The system shall generate KPI summary reports: equipment uptime %, MTTR, PM compliance %, fault ticket SLA adherence. | Should Have |

# F. Success Metrics & KPIs

| KPI Category | Metric | Measurement Method | Target (Month 12) |
| ---------------------- | ---------------------------------------------- | ---------------------------------------------------- | ----------------- |
| Equipment Availability | % Functional Uptime per facility | Active / (Active + Downtime) × 100 | `≥ 90%` |
| Equipment Availability | Mean Time to Repair (MTTR) | `Downtime resolve_date − created_at (days)` | `≤ 7 days` |
| Maintenance Compliance | % PM tasks completed on or before due date | Completed on time / Total PM scheduled | `≥ 80%` |
| Fault Response (SLA) | % tickets responded within 24 hours | Responded within 24h / Total tickets created | `≥ 95%` |
| Data Coverage | % assets with complete digital records | Assets in IHSS system / Total devices deployed | `≥ 100%` |
| Training Compliance | % facilities with Lulus training status | Lulus / Total trained | `≥ 95%` |
| Handover Completion | % formal handovers with all documents uploaded | Selesai with BASTO+STTB+BA ASPAK / Total | 100% |
| User Adoption | % facilities logging in at least once per week | Active facility logins / Total registered facilities | `≥ 80%` |
| Service Utilization | Patient visit growth at equipped Puskesmas | Aggregated facility reports/imports; visits post-IHSS vs baseline. No patient-identifiable data. | +15% (planning estimate) |

> **Measurement gate:** Service utilization is measured from facility-level aggregate reports, not from patient records. Phase 2 uses manual/CSV import; Phase 3 may use ASPAK or Kemenkes reporting. The +15% target is an estimate and must be re-baselined once a verified source and measurement period exist.

# G. Constraints & Risk Register

| Risk ID | Risk Description | Likelihood | Impact | Mitigation Strategy |
| ------- | ----------------------------------------------------------------------------------------------------------------- | ---------- | ------ | -------------------------------------------------------------------------------------------------------------------------------- |
| R-01 | Poor internet connectivity in remote/3T (Terdepan, Terluar, Tertinggal) regions — particularly Papua, Maluku, NTT | High | High | Offline-first PWA with local storage queue; background sync on reconnect; Email/push fallback for critical alerts |
| R-02 | Low digital literacy among Puskesmas Facility Admins and clinical staff | High | Medium | In-app video tutorial library (Panduan); WhatsApp helpdesk support; onsite onboarding training by engineers |
| R-03 | Resistance to additional data-entry workload by facility staff | Medium | High | Minimize required fields; auto-populate data from distribution records; mobile-friendly UX; demonstrate time savings |
| R-04 | Budget constraints limiting server infrastructure and support staff | Medium | High | Cloud-native architecture on Cloudflare (pay-as-you-scale); global edge delivery reduces latency; phased rollout manages cost growth |
| R-05 | Data quality issues — incorrect serial numbers, serial mismatches, status entry errors | High | Medium | Input validation rules; barcode/QR scanning to reduce typos; Admin verification layer before status finalization |
| R-06 | ASPAK API integration dependency on Kemenkes internal systems | Medium | Medium | Build export-first approach (CSV download); pursue API integration with Kemenkes in Phase 3 roadmap |
| R-07 | Scope creep from multiple government stakeholder demands during rollout | Medium | High | Formal change control process; documented and signed-off requirements baseline; phased roadmap communicated upfront |
| R-08 | Data privacy and PDP Law compliance (UU No. 27/2022) | Low | High | No patient-identifiable data stored; facility-level data only; Privacy Policy published; DPA-compliant data processing agreement |

End of Business Requirements Document (BRD)
