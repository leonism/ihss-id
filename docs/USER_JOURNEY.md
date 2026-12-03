# IHSS — Indonesia Health Systems Strengthening

> **Canonical source for:** user journey narratives and architecture interaction context. Defers to `PRD.md` for module requirements and `TECH_STACK.md` for stack.


## Engineering & Architecture Documentation Package

## Table of Contents

- [IHSS — Indonesia Health Systems Strengthening](#ihss-indonesia-health-systems-strengthening)
  - [Executive Summary](#executive-summary)
  - [Equipment Lifecycle Overview](#equipment-lifecycle-overview)
- [1. CORE USER FLOWS (Design & UX Prep)](#1-core-user-flows-design-ux-prep)
  - [Flow 1: Equipment Fault Reporting & Resolution (Facility Admin)](#flow-1-equipment-fault-reporting-resolution-facility-admin)
  - [Flow 2: Distribution Receipt & Handover (Facility Admin)](#flow-2-distribution-receipt-handover-facility-admin)
  - [Flow 3: Preventive Maintenance Execution (Technician / Biomedical Engineer)](#flow-3-preventive-maintenance-execution-technician-biomedical-engineer)
- [Canonical References](#canonical-references)

## Executive Summary

This document serves as the technical bridge between the IHSS Business Requirements (BRD) and active engineering development. It provides the foundational blueprints for User Experience (UX), System Architecture, API Design, and Quality Assurance (QA) to ensure a scalable, national-level rollout of the IHSS platform at **ihss.example.org**.

## Equipment Lifecycle Overview

```mermaid
stateDiagram-v2
    [*] --> PENDING_DELIVERY: Procurement/allocated
    PENDING_DELIVERY --> ON_DELIVERY: Distribution created
    ON_DELIVERY --> DELIVERED: Tanda Terima confirmed
    DELIVERED --> INSTALLATION: Uji Fungsi installation logged
    INSTALLATION --> FUNCTIONAL_TEST: Functional test recorded
    FUNCTIONAL_TEST --> TRAINING: Pelatihan completed
    TRAINING --> HANDOVER: Serah Terima in progress
    HANDOVER --> ACTIVE: Handover completed
    ACTIVE --> DOWNTIME: Fault ticket / SLA breach
    DOWNTIME --> ACTIVE: Ticket resolved + BA Penyelesaian
    ACTIVE --> UNDER_MAINTENANCE: PM/service in progress
    UNDER_MAINTENANCE --> ACTIVE: PM checklist completed
    ACTIVE --> DECOMMISSIONED: End of lifecycle
    DECOMMISSIONED --> [*]
```

# 1. CORE USER FLOWS (Design & UX Prep)

The following user flows map the most critical journeys within the IHSS platform, focusing on the end-to-end lifecycle of medical equipment and fault resolution.

## Flow 1: Equipment Fault Reporting & Resolution (Facility Admin)

_This flow covers the critical path from identifying a device failure to its resolution and return to functional status._

1. **User lands on Dashboard** → Views "Active Equipment" list.
2. **Selects Equipment** → Clicks on a specific device (or scans QR code on the physical device).
3. **Clicks 'Laporan Kendala'** → Opens the fault reporting form.
4. **Fills Fault Details** → Selects fault type (Hardware/Software/Power), adds description, and uploads evidence (photo/video).
5. **Submits Ticket** → System generates a ticket number (e.g., #20260113) and notifies Admin.
6. **System Auto-Transition** → If no response in 24h or follow-up assigned, equipment status moves to **'Downtime'**.
7. **Bidirectional Messaging** → User receives notification of Platform Admin response → Views 'Histori Tanggapan' → Replies to technician.
8. **Resolution Confirmation** → Technician completes repair → User uploads 'BA Penyelesaian Keluhan'.
9. **Ticket Closed** → User clicks 'Selesai' → Equipment status returns to **'Active'**.

## Flow 2: Distribution Receipt & Handover (Facility Admin)

_This flow ensures that newly arrived equipment is properly accounted for and legally handed over to the facility._

1. **User receives Notification** → "Shipment \[Resi Number\] has arrived".
2. **Navigates to 'Distribusi'** → Views pending shipments for their facility.
3. **Clicks 'Konfirmasi Penerimaan'** → Opens receipt form.
4. **Validates Items** → Checks physical serial numbers against the digital list in the batch.
5. **Uploads Signed Receipt** → Takes a photo of the signed delivery receipt/BASTO delivery → Uploads to system.
6. **Triggers Lifecycle Events** → System moves equipment status to **'Delivered'** → Automatically schedules **'Uji Fungsi'** (Functional Test).
7. **Completes Handover** → After successful test and training, user navigates to **'Serah Terima'**.
8. **Completes Serah Terima** → Platform Admin uploads/generates handover documents (STTB, BASTO handover, BA ASPAK) → Facility signs/uploads as required.
9. **Final Activation** → Equipment status moves to **'Active'** → Ready for clinical use.

## Flow 3: Preventive Maintenance Execution (Technician / Biomedical Engineer)

_This flow manages the proactive maintenance cycle to ensure equipment uptime and compliance._

1. **User logs into PWA (mobile)** → Views 'Maintenance Schedule' dashboard.
2. **Filters by 'Due Soon'** → Identifies equipment requiring maintenance within the next 14 days.
3. **Arrives at Facility** → Scans Equipment QR Code to verify asset identity.
4. **Opens PM Checklist** → Views specific maintenance steps (e.g., Overhaul, Calibration).
5. **Logs Completion** → Enters actual maintenance date and technician notes.
6. **Uploads Proof** → Attaches photo of the service sticker or maintenance certificate.
7. **Submits Record** → System marks current schedule as **'Selesai'**.
8. **Auto-Generation** → System immediately creates the **Next Maintenance Schedule** (e.g., +6 months) with status 'Belum Selesai'.
9. **Dashboard Update** → Facility uptime KPI is updated in real-time.

# Canonical References

This document is narrative-only for user journeys. For canonical specifications, use:

- **Product requirements & flows:** [`PRD.md`](PRD.md)
- **Tech stack & architecture:** [`TECH_STACK.md`](TECH_STACK.md)
- **API behavior/contracts:** [`PRD.md`](PRD.md) (API section) and backend API specs when implemented
- **Data model/RLS:** [`ERD.md`](ERD.md)
- **UAT/QA:** [`UAT.md`](UAT.md)
- **Migrations/ops:** [`MIGRATION.md`](MIGRATION.md)
