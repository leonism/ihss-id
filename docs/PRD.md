# **INDONESIA HEALTH SYSTEMS STRENGTHENING (IHSS)**

> **Canonical source for:** product vision, personas, modules, functional/non-functional requirements, RBAC, audit log, roadmap, and API behavior.

_Equipment Lifecycle & Service Utilization Management_

## Product Requirements Document (PRD) ##

## Table of Contents

- [A. Product Vision](#a-product-vision)
- [B. User Personas](#b-user-personas)
- [C. Core Features](#c-core-features)
  - [C.1 Authentication & User Management](#c1-authentication-user-management)
  - [C.2 Panduan — Guidance & Documentation Hub](#c2-panduan-guidance-documentation-hub)
  - [C.3 Distribusi — Distribution & Delivery Tracking](#c3-distribusi-distribution-delivery-tracking)
  - [C.4 Uji Fungsi — Functional Testing](#c4-uji-fungsi-functional-testing)
  - [C.5 Pelatihan — Operational Training](#c5-pelatihan-operational-training)
  - [C.6 Serah Terima — Formal Handover](#c6-serah-terima-formal-handover)
  - [C.7 Laporan Kendala — Fault Reporting & Ticket Management](#c7-laporan-kendala-fault-reporting-ticket-management)
  - [C.8 Monitoring Downtime](#c8-monitoring-downtime)
  - [C.9 Preventive Maintenance](#c9-preventive-maintenance)
  - [C.10 Audit Log & Activity Trail](#c10-audit-log-activity-trail)
- [D. User Flows](#d-user-flows)
  - [D.1 Equipment Onboarding & Commissioning Flow](#d1-equipment-onboarding-commissioning-flow)
  - [D.2 Fault Reporting & Resolution Flow](#d2-fault-reporting-resolution-flow)
  - [D.3 Preventive Maintenance Flow](#d3-preventive-maintenance-flow)
- [E. Functional Requirements](#e-functional-requirements)
- [F. Non-Functional Requirements](#f-non-functional-requirements)
- [G. Recommended Technology Stack](#g-recommended-technology-stack)
- [H. Role-Based Access Control (RBAC)](#h-role-based-access-control-rbac)
- [I. Audit Log & Activity Trail](#i-audit-log-activity-trail)
  - [I.1 Audit Log Requirements](#i1-audit-log-requirements)
- [J. Product Roadmap (Phased)](#j-product-roadmap-phased)
- [K. API Design — REST Endpoints](#k-api-design-rest-endpoints)
- [L. Sample JSON Payload](#l-sample-json-payload)
  - [L.1 Create Fault Ticket — Request](#l1-create-fault-ticket-request)
  - [L.2 Create Fault Ticket — Response](#l2-create-fault-ticket-response)
  - [L.3 Complete Preventive Maintenance — Request & Response](#l3-complete-preventive-maintenance-request-response)
- [M. AI & Predictive Analytics Use Cases](#m-ai-predictive-analytics-use-cases)
- [N. Module Catalogue](#n-module-catalogue)
- [O. End-to-End Workflows](#o-end-to-end-workflows)
- [P. Permission Catalogue](#p-permission-catalogue)

# A. Product Vision

IHSS (Indonesia Health Systems Strengthening) is a cloud-enabled, multi-tenant SaaS platform that provides end-to-end visibility and lifecycle management of medical equipment across Indonesia's public health facilities. Operated at ihss.example.org by IHSS Contributors, it serves as the operational backbone for tracking distribution, installation, training, formal handover, preventive maintenance, and fault resolution of government-procured medical devices.

Vision: _"No medical device in Indonesia's public health system goes untracked, unmaintained, or unrepaired."_

| Dimension | Description |
| -------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| **Target Users** | Facility Admins (Puskesmas/RSUD), Biomedical Engineers, Platform Admins, Dinas Kesehatan (DinKes) Officers, Kemenkes Policy Makers. |
| **Geographic Scope** | National — all 38 provinces (current official count; verify against BPS/Kemendagri reference data before seeding), prioritizing 3T regions under the RPJMN (Rencana Pembangunan Jangka Menengah Nasional) mandate. Province count is reference data, not a code constant. |
| **Deployment Model** | Cloud-hosted SaaS (Cloudflare global network); PWA with offline-first capability for remote areas |
| **Integration Targets** | ASPAK (Kemenkes), BPJS Kesehatan, IoT device feeds (Phase 3), FHIR R4 (Phase 4) |
| **Core Value Proposition** | Single platform replacing WhatsApp, Excel, paper BAST (Berita Acara Serah Terima) — from delivery tracking to downtime resolution |

# B. User Personas

| Persona | Role & Context | Primary Goals | Key Pain Points | Core Features Used |
| --------------------------------------- | --------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| **Facility Admin(Puskesmas / RSUD)** | Operations coordinator at facility level; often the only digital touchpoint for the Puskesmas | Track incoming equipment; report faults quickly; access document templates; confirm delivery receipt | Too many manual forms; unclear what's pending; no feedback on reported faults; limited time | Distribusi, Laporan Kendala, Serah Terima, Panduan, Preventive Maintenance |
| **Biomedical Engineer (Field Technician)** | field technician performing installation, testing, and maintenance across multiple facilities | Execute work orders efficiently; log maintenance with proof; view all assigned tasks in one place | Unclear scope per facility visit; paper checklists get lost; no digital record of completed work | Uji Fungsi, Pelatihan, Preventive Maintenance, Monitoring Downtime |
| **Platform Admin (System Admin)** | Platform Admin staff managing the platform, responding to tickets, coordinating logistics | Respond to fault tickets within 24hr SLA; track all deliveries; assign work orders; monitor KPIs | Fragmented channels (WhatsApp/email/phone); no SLA enforcement; manual follow-up tracking | All modules (admin view), Laporan Kendala, Distribusi, Downtime alerts, Reports |
| **Dinas Kesehatan Officer(Regional)** | Regional health authority overseeing 10–100+ facilities in a province or kab/kota | Monitor equipment status across facilities; verify training/handover completion; flag non-compliant facilities | No regional dashboard; must call each facility; no auto-generated compliance report | Regional Dashboard, Serah Terima status, Reports & Exports |
| **Kemenkes Policy Maker(National)** | National health policy decision-maker; monitors RPJMN program impact and funding accountability | View national KPIs; ensure RPJMN targets are met; access audit trail for funding justification | ASPAK (Aplikasi Sarana, Prasarana, Alat Kesehatan) data stale; no real-time national view; no predictive analytics for planning | National Dashboard, KPI Reports, ASPAK (Aplikasi Sarana, Prasarana, dan Alat Kesehatan) Export, Program Impact Analytics |

# C. Core Features

## C.1 Authentication & User Management

Role-based authentication with facility code or username login. First-time users are required to change default passwords. Sessions are JWT-based with configurable automatic expiry on inactivity.

| Feature | Details |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Login Screen** | Username/facility code (e.g., PSKMS-BDG-001) + password; show/hide password toggle; 'Tampilkan Petunjuk Login' collapsible guide; QR code access via ihss.example.org |
| **First-Login Password Change** | `Mandatory prompt on first login; form validation; success → redirect to dashboard; profile menu accessible anytime for subsequent changes` |
| **Session Management** | JWT token with role payload; auto-logout on inactivity (configurable per role); refresh token rotation |
| **Multi-Tenancy** | Each facility is an isolated data tenant; cross-facility data accessible only to Platform Admin, Dinas Kesehatan (regional scope), and Kemenkes (national scope) |
| **Auth Identity Mapping (Accepted — ADR 0004)** | Login accepts facility code or username. The server resolves `users.username` to the provisioned email identity, then calls Supabase Auth. No custom password store, no client-side identity lookup. First-login password change uses Supabase Auth's password update flow. See [`adr/0004-auth-identity-mapping.md`](adr/0004-auth-identity-mapping.md). |

## C.2 Panduan — Guidance & Documentation Hub

A self-service knowledge center with four tabs, accessible from the main navigation:

| Tab | Contents | Actions Available |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------- |
| **Dokumen Tutorial** | Searchable document library with thumbnails. Includes: 'Panduan Penggunaan Aplikasi' (full system walkthrough), 'Panduan Produk Laryngoscope', and product-specific guides. | Search by keyword; view/download PDF, DOC, etc.; inline preview for supported formats. |
| **Video Tutorial** | Short operational videos (app walkthrough, device handling, maintenance). | Search by keyword; stream/play inline; download when available. |
| **Petunjuk Penggunaan** | Step-by-step user guide documents for each module (PDF/image format). | View online; Download PDF |
| **Template Dokumen** | Official downloadable document templates: STTB, BA Instalasi, BA Uji Fungsi, BA Pelatihan Operasional, BA Update ASPAK, BASTO Dinkes Kab/Kota, BAST Pemindahtanganan BMN, BA Penyelesaian Keluhan. | View; Download (per template card) |

## C.3 Distribusi — Distribution & Delivery Tracking

Tracks every shipment from central warehouse to health facilities with full lifecycle visibility across four steps (tabs within Detail Distribusi).

| Screen / Tab | Key Fields & Behavior |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Daftar Pengiriman (List) | Paginated table: No, Product name + product code, Lokasi (province), Resi number, Pengiriman date, Status badge (On Delivery / Selesai). Filter by status/location; Refresh button. |
| `Detail → Informasi Pengiriman` | Shipment details: product, serial, origin location, dispatch date, resi number, carrier |
| `Detail → Informasi Penerima` | Receiver: name, jabatan, phone, email, Tanggal Pengiriman, Tanggal Terima, Catatan. Editable by Facility Admin. |
| `Detail → Tracking` | Logistics timeline with status milestones and timestamps |
| `Detail → Tanda Terima` | Digital receipt confirmation: receipt date, recipient name, position, phone, email, notes, signed delivery receipt/BASTO delivery file upload (drag & drop). 'Selesai' button to finalize. |

## C.4 Uji Fungsi — Functional Testing

Manages post-delivery device commissioning through a 4-step wizard (tabs within Detail Uji Fungsi).

| Screen / Tab | Key Fields & Behavior |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Informasi Uji Fungsi | Read-only: Nama Alat, Serial Number, Fasilitas Kesehatan, Kode Fasilitas, Alamat Fasilitas, Target Tanggal Instalasi, Target Tanggal Uji Fungsi, Catatan. Reference code shown (e.g., IHSS-MP-001234). |
| Hasil Instalasi | Editable: Tanggal Instalasi Aktual, Hasil (Lulus/Gagal radio), BA Instalasi document upload. Saved by Field Engineer. |
| Hasil Uji Fungsi | Editable: Tanggal Uji Fungsi Aktual (e.g., 05 Jan 2026), Status badge (Lulus — green, Gagal — red), BA Uji Fungsi download link (auto-named: PSKMS-BDG-001_20260106_uji-fungsi-hasil-berita-acara.doc), Catatan. |
| Verifikasi | Platform Admin final verification checkbox; locks record once verified |

## C.5 Pelatihan — Operational Training

Manages training scheduling and outcome recording per device per facility.

| Screen / Tab | Key Fields & Behavior |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Daftar Pelatihan (List) | Summary KPI cards: Total Pelatihan, Terjadwal, Lulus Pelatihan, Gagal Pelatihan. Table: Alat + serial, Fasilitas + Lokasi (Kab, Provinsi), Jadwal Pelatihan, Trainer, Status badge. |
| `Detail → Informasi Pelatihan` | Device name, serial, facility, kab/kota, scheduled training date, trainer assigned, reference code |
| `Detail → Hasil` | Tanggal Pelatihan Aktual (or 'Belum ada data pelatihan aktual'), Dokumen Pelatihan upload, Status (Belum dilaksanakan / Lulus / Gagal) |
| `Detail → Verifikasi` | Admin verification; final status commit; system updates device training status |

## C.6 Serah Terima — Formal Handover

Manages the official transfer of device custody from central warehouse to the health facility.

| Screen / Tab | Key Fields & Behavior |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Status Serah Terima | Nama Alat, Serial Number, Kode Fasilitas (e.g., PSKMS-DEV-004), Fasilitas Kesehatan, Alamat, Status badge (Selesai — green). Documents: STTB, BASTO handover, BA ASPAK (system-generated or uploaded; downloadable when available). |
| Verifikasi | Final admin verification step; system transitions device to Active status; ASPAK export job triggered |

## C.7 Laporan Kendala — Fault Reporting & Ticket Management

Structured helpdesk ticketing system replacing informal WhatsApp-based fault reporting, with full SLA enforcement.

| Features | Details |
| ---------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Dashboard KPI Cards | Total Tiket (all), Pending (yellow badge), On Progress (orange badge), Closed/Selesai (green badge) — live counts updating via WebSocket |
| Daftar Laporan Kendala | `Table: No, Product + code, Serial Number, Nomor Tiket (#YYYYMMNN), Jenis Kendala, Deskripsi, Terakhir Maintenance, Tindak Lanjut badge, Status badge, Aksi (⋮ menu → Detail)` |
| Buat Laporan (Create Ticket) | `Modal form: Nama Alat (dropdown from facility's equipment), Jenis Kendala (Kerusakan Hardware / Software / Masalah Power\|Battery), Deskripsi Masalah (textarea), Nama Admin, Nomor Telepon Admin, Upload Bukti Masalah (drag & drop, max 5MB). Submit → 'Selesai' button.` |
| Detail Tiket — Informasi Kerusakan | Full info: Nomor Tiket, Deskripsi, Product Name, Status, Product Code, Tindak Lanjut, Serial Number, Terakhir Maintenance, Jenis Kendala, Nama Admin, Nomor Telepon Admin, Files (download link). Buttons: 'Lihat Histori Tanggapan' (messaging), 'Selesai'. |
| Histori Tanggapan (Messaging) | Threaded chat between Facility Admin and Platform Admin within each ticket. Each message: sender, timestamp, text, optional file attachment. |
| Platform Admin Actions | `Assign follow-up: Service (on-site repair) / Return (device replacement) / Diskusi (further discussion). This triggers: ticket → On Progress, Downtime record auto-created.` |
| Ticket Closure | BA Penyelesaian Keluhan must be uploaded by Platform Admin before the 'Selesai' button is enabled. Both parties can initiate the BA process. |
| SLA Enforcement | 24-hour countdown starts at ticket creation. If no Platform Admin response: auto-escalate, auto-create Downtime record, flag ticket in admin view. |

## C.8 Monitoring Downtime

Provides real-time visibility into all devices currently in a downtime state, triggered either by fault ticket follow-up assignment or SLA breach.

| Field | Description |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Record Code** | Auto-generated sequential code (e.g., 2026010001) |
| **Status Badge** | On Progress (orange) / Resolved (green) |
| **Informasi Monitoring Downtime** | Product Code, Serial Number, Created At timestamp (e.g., 23 January 2026, 17:51), Follow Up action, Follow Up Note (e.g., 'Alat perlu untuk diservice') |
| **Detail Masalah** | Problem type (e.g., Kerusakan Hardware), full description copied from ticket |
| **Resolve Date / Resolved Time** | Date and total hours of downtime (calculated on ticket close) |
| **Trigger Logic** | MANUAL: Platform Admin assigns follow-up action on a ticket (implemented). AUTO_SLA: 24 hours pass without response (target; no job exists yet). |

## C.9 Preventive Maintenance

Scheduled preventive maintenance module with automatic recurring cycle management.

| Feature | Details |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Maintenance List** | Table of all PM schedules: serial number, product name, due date, maintenance type (e.g., Overhaul), facility, status badge. Filter by facility/status/due date. Overdue items (`due_date < today` and Belum Selesai) are visually highlighted. |
| **Detail Maintenance — Informasi** | Nama Produk, Kode Produk, Serial Number, Jenis Maintenance, Fasilitas Kesehatan, Kode Fasilitas, Alamat Fasilitas, Tanggal Dibuat, Due Date (e.g., 2026-03-13), Tanggal Aktual, Counter (e.g., 2), Status (Belum Selesai / Selesai), Provinsi, Kota, Kecamatan. |
| **Checklist Button (Complete PM)** | `Opens modal: Tanggal Pelaksanaan (date picker, e.g., January 15th 2026), Dokumen Bukti (file upload, max 5MB). On 'Simpan': document uploaded → toast 'Unggahan Berhasil: [filename] berhasil diunggah'. Maintenance status → Selesai. Toast: 'Checklist berhasil diselesaikan. Preventive maintenance telah ditandai sebagai selesai.'` |
| **Recurring Cycle** | On completion: system auto-creates next PM record with status 'Belum Selesai', counter incremented, new due date = completion date + maintenance_interval_days for the device category. |
| **Dokumen Bukti Display** | Completed PM shows uploaded proof document with download icon (e.g., 6c894fd1-551c-4ad8-8a58-3e83ee98c61c.pdf) |

## C.10 Audit Log & Activity Trail

See [I. Audit Log & Activity Trail](#i-audit-log-activity-trail) for the canonical audit log requirements, access control, and retention.

# D. User Flows

## D.1 Equipment Onboarding & Commissioning Flow

```mermaid
flowchart TD
    A[Platform Admin creates distribution\nserials, resi, facility] --> B[Facility Admin notified]
    B --> C[Facility confirms receipt\nuploads signed BASTO]
    C --> D[Field Engineer logs installation\nUji Fungsi - Hasil Instalasi]
    D --> E[Functional test logged\nLulus/Gagal + BAUF]
    E --> F[Training scheduled & conducted\nPelatihan result logged]
    F --> G[Platform Admin completes Serah Terima\nSTTB, BASTO handover, BA ASPAK]
    G --> H[Equipment ACTIVE\nPM schedule auto-created]
```

1. Platform Admin creates a distribution record: selects product, assigns serial numbers, sets resi number, target facility, and dispatch date. Status → On Delivery.
2. System sends in-app notification to Facility Admin: new shipment incoming.
3. Facility Admin receives equipment physically; opens Distribusi → Detail → Tanda Terima tab. Fills receiver info, uploads signed delivery receipt/BASTO delivery, clicks 'Selesai'. Status → Selesai.
4. Biomedical Engineer navigates to Uji Fungsi → selects devices. Fills 'Hasil Instalasi' (installation date, result, BA Instalasi upload).
5. Engineer conducts functional test; fills 'Hasil Uji Fungsi' (test date, Lulus/Gagal, BA Uji Fungsi upload). Platform Admin verifies → Verifikasi tab.
6. Platform Admin or Engineer schedules Pelatihan: assigns trainer, date. System notifies Facility Admin.
7. Training conducted at facility; trainer logs 'Hasil' (actual date, document upload, Lulus/Gagal). Platform Admin verifies.
8. Platform Admin completes Serah Terima: uploads/generates final handover documents (STTB, BASTO handover, BA ASPAK). Status → Selesai. Device status transitions to ACTIVE.
9. System auto-generates first Preventive Maintenance schedule with counter = 1, due date = activation date + maintenance interval.

## D.2 Fault Reporting & Resolution Flow

```mermaid
flowchart TD
    A[Facility Admin creates fault ticket\nevidence + details] --> B[Ticket Pending\nSLA 24h starts]
    B --> C{Platform Admin responds\nwithin 24h?}
    C -->|Yes| D[Assign follow-up\nService/Return/Diskusi]
    C -->|No| E[SLA breach / auto-escalation]
    E --> D
    D --> F[Ticket On Progress\nDowntime record created]
    F --> G[Histori Tanggapan messaging\nresolution coordination]
    G --> H[BA Penyelesaian uploaded\nTicket Selesai]
    H --> I[Downtime closed\nEquipment ACTIVE]
```

10. Facility Admin notices equipment malfunction. Opens Laporan Kendala → 'Buat Laporan'.
11. Fills modal: selects device, chooses fault type, writes description, enters admin name and phone, uploads photo/video evidence. Click 'Selesai'.
12. System creates ticket #YYYYMMNN with status Pending. SLA 24hr countdown starts. Platform Admin receives in-app notification.
13. Platform Admin opens a ticket within 24 hours (or SLA breach auto-escalates). Reviews evidence. Assigns follow-up action: Service / Return / Diskusi. Adds note.
14. Ticket status → On Progress. System auto-creates Downtime records for the device. Facility Admin notified.
15. Platform Admin and Facility Admin communicate via 'Histori Tanggapan' messaging thread (with optional attachments).
16. Issue resolved (service completed, device replaced, etc.). Both parties agree on a resolution.
17. BA Penyelesaian Keluhan document created and uploaded by Platform Admin into ticket.
18. Ticket marked 'Selesai'. Downtime record closed; resolved_hours calculated. Facility Admin notified. Device returns to ACTIVE status.

## D.3 Preventive Maintenance Flow

```mermaid
flowchart TD
    A[PM schedule due\nBelum Selesai] --> B[Alert 14 days before due date]
    B --> C[Engineer/Admin performs maintenance]
    C --> D[Open PM record\nclick Checklist]
    D --> E[Enter execution date\nupload proof document]
    E --> F[Status Selesai\naudit log recorded]
    F --> G[System auto-creates next PM\ncounter + 1, new due date]
```

19. System displays PM schedule: due date approaching, counter = N, status 'Belum Selesai'.
20. Alert sent 14 days before due date to Facility Admin and assigned Field Engineer (in-app; Supabase Email transactional notification when configured; SMS/external campaigns Phase 3 optional).
21. Field Engineer visits the facility and performs maintenance activities per device type protocol.
22. Admin or Engineer opens Preventive Maintenance → Detail → clicks 'Checklist' button.
23. Fills modal: enters Tanggal Pelaksanaan, uploads Dokumen Bukti (PDF/image). Clicks 'Simpan'.
24. Toast: 'Checklist berhasil diselesaikan'. Status → Selesai. Proof document stored. equipment.last_maintenance_at updated.
25. The system auto-generates the next PM record: counter + 1, due_date = today + maintenance_interval_days, status = 'Belum Selesai'.

## D.4 Equipment Lifecycle Transition Matrix (Canonical)

| From | To | Trigger | Actor/System | Preconditions |
|---|---|---|---|---|
| `PENDING_DELIVERY` | `ON_DELIVERY` | Distribution created/dispatched | Platform Admin | Distribution batch/item exists |
| `ON_DELIVERY` | `DELIVERED` | Tanda Terima confirmed | Facility Admin | Receipt info + signed delivery receipt uploaded |
| `DELIVERED` | `INSTALLATION` | Installation logged | Field Engineer/Platform Admin | Uji Fungsi installation record |
| `INSTALLATION` | `FUNCTIONAL_TEST` | Functional test recorded | Field Engineer/Platform Admin | Test result + BAUF/evidence as required |
| `FUNCTIONAL_TEST` | `TRAINING` | Training completed/recorded | Field Engineer/Platform Admin | Training record per policy |
| `TRAINING` | `HANDOVER` | Serah Terima in progress | Platform Admin | Handover initiated |
| `HANDOVER` | `ACTIVE` | Handover completed | Platform Admin | STTB/BASTO handover/BA ASPAK complete per FR-ST-01 |
| `ACTIVE` | `UNDER_MAINTENANCE` | PM/service started | Platform Admin (or FE if policy allows) | Reason/audit logged |
| `UNDER_MAINTENANCE` | `ACTIVE` | PM/service completed | Facility Admin/Field Engineer | PM checklist/proof complete |
| `ACTIVE` | `DOWNTIME` | Fault follow-up assigned or SLA breach | Platform Admin/System | Ticket linked; no duplicate active downtime |
| `DOWNTIME` | `ACTIVE` | Ticket resolved | Platform Admin | BA Penyelesaian uploaded, ticket Selesai |
| `ACTIVE`/`DOWNTIME` | `DECOMMISSIONED` | End-of-life/decommission | Platform Admin | Reason/audit logged; terminal state |

> Any transition not listed is invalid unless approved by ADR and implemented in DB/app validation.

## D.5 Downtime Trigger & Resolution Rules (Canonical)

| Rule | Behavior |
|---|---|
| Trigger A | Platform Admin assigns follow-up action (`SERVICE/RETURN/DISKUSI`) on a PENDING ticket -> ticket becomes `ON_PROGRESS`, downtime record created (if no active downtime for equipment). |
| Trigger B (target) | SLA job finds PENDING ticket past `sla_deadline` -> create/flag downtime (`AUTO_SLA`), escalate notification; do not create duplicate active downtime record. Not implemented; `AUTO_SLA` is an unused enum value until the job ships. |
| Resolution | Ticket can be marked `SELESAI` only with BA Penyelesaian. On resolve: downtime `RESOLVED`, `resolved_hours` calculated, equipment returns `ACTIVE` unless separately decommissioned/under maintenance by explicit action. |
| Idempotency | Background jobs must be idempotent; repeated SLA scans must not duplicate downtime records/notifications. |

# E. Functional Requirements

| Module | FR-ID | Input | Process | Output |
| ------------------- | ---------- | ---------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| **Auth** | FR-AUTH-01 | Username/facility code, password | Validate credentials; check active status; generate JWT with role payload | JWT token; redirect to role-specific dashboard |
| **Auth** | FR-AUTH-02 | New password (first login or change) | Validate complexity (min 8 chars, 1 upper, 1 number); update via Supabase Auth; set `is_first_login=false` in app profile | Password updated; is_first_login = false; success toast |
| **Distribusi** | FR-DIST-01 | Product ID, serial numbers\[\], facility_id, resi, dispatch_date | Create distribution record; link serials as distribution_items; set status ON_DELIVERY | Distribution record created; facility notified |
| **Distribusi** | FR-DIST-02 | Receiver info fields, receipt file upload | Update receiver fields on distribution; timestamp actual_delivery_date | `Distribution status → SELESAI; equipment status → DELIVERED` |
| **Uji Fungsi** | FR-UFT-01 | Installation date, result, BA Instalasi file | Validate; store file to Supabase Storage; update functional_test record | `Hasil Instalasi saved; equipment status → INSTALLATION` |
| **Uji Fungsi** | FR-UFT-02 | Test date, result (LULUS/GAGAL), BAUF file | `Store file; update test_result; if LULUS → equipment status → FUNCTIONAL_TEST` | Hasil Uji Fungsi saved; document link generated |
| **Pelatihan** | FR-PLT-01 | Actual training date, document, result | Store training record; update device training status | Training record updated; status badge updated |
| **Serah Terima** | FR-ST-01 | STTB, BASTO handover, BA ASPAK files | `Store all required documents; update handover status SELESAI; equipment status → ACTIVE` | Handover complete; ASPAK export job queued; documents downloadable |
| **Laporan Kendala** | FR-LK-01 | Fault type, description, admin info, evidence file | Validate; generate ticket_number (#YYYYMMNN); create ticket; set sla_deadline = now + 24h | Ticket PENDING created; Platform Admin notified; SLA timer started |
| **Laporan Kendala** | FR-LK-02 | Follow-up action (SERVICE/RETURN/DISKUSI), note | `Update ticket status → ON_PROGRESS; set responded_at; trigger downtime event` | Ticket ON_PROGRESS; Downtime record created; Facility Admin notified |
| **Laporan Kendala** | FR-LK-03 | BA Penyelesaian Keluhan file | `Validate file uploaded; update ticket status → SELESAI; set resolved_at` | `Ticket closed; downtime record resolved_hours calculated; equipment → ACTIVE` |
| **SLA Job** | FR-SLA-01 | Scheduled: every 15 minutes | Scan fault_tickets WHERE status=PENDING AND sla_deadline < now(); for each: create downtime, flag ticket, notify | Auto-downtime records; escalation notifications |
| **PM** | FR-PM-01 | Execution date, proof document | Store completion; update PM status SELESAI; equipment.last_maintenance_at updated | Current PM done; next PM auto-created with incremented counter |
| **PM Job** | FR-PM-02 | Scheduled: daily 06:00 WIB (23:00 UTC previous day, Cloudflare Cron) | Scan maintenance_schedules WHERE due_date = today + 14 AND status=BELUM_SELESAI | PM due-soon notifications dispatched |
| **Dashboards** | FR-DASH-01 | Authenticated user opens role-scoped dashboard | Display KPI cards/charts scoped by role (Facility Admin: own facility; Field Engineer: assigned; Platform Admin: all; Dinas: regional; Kemenkes: national). Minimum KPIs: equipment uptime %, ticket SLA adherence, PM overdue count, downtime hours/count, distribution pipeline. | Dashboard renders role-scoped KPIs with source/report links; no cross-scope data leakage |
| **Notifications** | FR-NOT-01 | Event triggers from any module | Route event to affected users based on role and facility scope; persist to notifications table | In-app bell count updated; realtime push via WebSocket |
| **File Upload** | FR-FILE-01 | File binary (PDF/image/doc), max 5MB | Validate type/size; upload to Supabase Storage private bucket; return signed URL; enforce role/facility bucket policy | Stored file URL returned; toast 'Unggahan Berhasil' |
| **Asset Import** | FR-EQ-01 | CSV/Excel file with equipment rows | Validate schema, dedupe serial numbers, preview errors, import in batches | Imported assets created/updated with error report |
| **QR Code** | FR-EQ-02 | Equipment record | Generate QR containing equipment ID/URL; allow scan to open equipment detail | QR PNG/SVG stored in Supabase Storage; scan resolves to equipment detail |
| **Equipment Status** | FR-EQ-03 | Admin action (decommission/maintenance) | Transition `ACTIVE <-> UNDER_MAINTENANCE`, `ACTIVE/DOWNTIME -> DECOMMISSIONED` with reason/audit | Equipment status updated; audit log entry created |

## E.1 Acceptance Criteria (by FR)

| FR ID | Acceptance Criteria (summary) | UAT Ref |
|---|---|---|
| FR-AUTH-01 | Valid credentials create authenticated session; invalid credentials show localized error; inactive account denied; login rate-limited/audited. | TC-AUTH-01/02/03 |
| FR-AUTH-02 | First-login flag forces password change; new password policy enforced; success redirects to dashboard; session remains valid. | TC-AUTH-04 |
| FR-DIST-01 | Platform Admin can create distribution with facility, resi, ETA, serials; status ON_DELIVERY; Facility Admin notified. | TC-DIST-01/02 |
| FR-DIST-02 | Facility Admin can confirm receipt, upload signed receipt, save receiver info; status becomes SELESAI/DELIVERED flow per matrix; audit logged. | TC-DIST-03 |
| FR-UFT-01 | Engineer can log installation/test with required fields/docs; LULUS/GAGAL/PENDING saved; invalid file rejected. | TC-UFT-01/02 |
| FR-UFT-02 | Platform Admin can verify record; status becomes VERIFIED; audit entry created. | TC-UFT-03 |
| FR-PLT-01 | Training scheduled with required fields; status TERJADWAL; notifications sent; outcome/doc updates status. | TC-PLT-01/02 |
| FR-ST-01 | Handover cannot complete before required docs/steps; completing sets SELESAI and equipment ACTIVE; audit logged. | TC-ST-01 |
| FR-LK-01 | Facility Admin creates ticket with required fields/evidence; ticket gets number, PENDING status, SLA deadline; notification sent. | TC-LK-01/02 |
| FR-LK-02 | Follow-up action sets ON_PROGRESS, responded_at, creates downtime if none active, notifies Facility Admin. | TC-LK-03 |
| FR-LK-03 | Resolve requires BA Penyelesaian; sets SELESAI, resolved_at, closes downtime, returns equipment ACTIVE; audit logged. | TC-LK-04 |
| FR-SLA-01 | Cron scans overdue PENDING tickets; creates/flags downtime once (idempotent); escalates notification; audited as SYSTEM. | TC-DT-01/02 |
| FR-PM-01 | Completing PM stores proof/date, sets SELESAI, updates last_maintenance_at, creates next BELUM_SELESAI schedule with incremented counter. | TC-PM-01/02 |
| FR-PM-02 | Daily 06:00 WIB job finds due-in-14-days PM; sends notifications once per schedule/window (idempotent). | TC-PM-03 |
| FR-DASH-01 | Dashboard shows role-scoped KPIs only; filters/scope cannot access out-of-scope data; KPI sources documented. | TC-RPT-01 |
| FR-NOT-01 | Events create notifications for correct recipients/scope; bell count updates; realtime delivery works; read state persists. | TC-NOT-01 |
| FR-FILE-01 | Only allowed types/sizes accepted; file stored in private bucket; signed URL returned; access policy enforced. | TC-FILE-01 |
| FR-EQ-01 | CSV/Excel import validates schema, dedupes serials, previews errors, imports valid rows; report returned. | TC-EQ-01 |
| FR-EQ-02 | QR generated for equipment ID/URL; scan resolves to authorized detail view; QR asset stored in private bucket. | TC-EQ-02 |
| FR-EQ-03 | Status transitions follow PRD D.4; invalid transitions rejected; reason required for decommission/maintenance; audit logged. | TC-EQ-03 |

# F. Non-Functional Requirements

| Category | Requirement | Specification |
| ---------------------- | --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Scalability** | National-scale data volume | Support 10,000+ facilities, 100,000+ assets, 1M+ event records. Horizontal auto-scaling via Cloudflare Workers. Database connection pooling (Supabase connection pooling (PgBouncer)). |
| **Availability** | System uptime SLA | 99.9% uptime target (< 8.7 hrs downtime/year). Cloudflare global edge deployment. Health checks with auto-restart. Graceful degradation in partial outages. |
| **Performance** | Response time targets | Page load < 2 seconds on 4G connection (Jakarta baseline). API P95 response < 500ms. Dashboard queries < 1 second using materialized views. |
| **Offline Capability** | Remote area usability | PWA (Progressive Web App) with Workbox service workers. Critical forms (fault report, PM checklist) cacheable and submittable offline. Background sync queue flushes on reconnect. |
| **Security** | Data protection | HTTPS/TLS 1.3 enforced. Supabase Auth manages password hashing and session/JWT lifecycle. Supabase RLS provides defense-in-depth; identity/role/facility/region context must be derived from verified Supabase JWT/auth.uid() mapping (ADR 0005), not client-controlled SQL session vars. OWASP Top 10 mitigations. |
| **Privacy** | PDP Law compliance | No patient-identifiable data stored. Compliant with UU No. 27/2022 Perlindungan Data Pribadi. Data Processing Agreement (DPA) with all facility operators. Privacy Policy published at login screen. |
| **Interoperability** | External system integration | RESTful API with OpenAPI 3.0 specification published. ASPAK CSV export from Phase 1. FHIR R4 compatibility planned for Phase 4. Webhook support for event-driven integrations. |
| **Auditability** | Full audit trail | Every data mutation logged: user_id, timestamp, entity, before/after values in immutable audit_log table. Log retention: 7 years per government compliance. |
| **File Storage** | Document management | Supabase Storage with signed URLs (1-hour expiry for security). Max 5MB per upload. Supported formats: PDF, JPG, PNG, DOC, DOCX. Bucket policies and retention lifecycle rules. |
| **Accessibility** | Device compatibility | Responsive web design, mobile-first (min 375px viewport). Tested on Android Chrome (primary device in Indonesia). Minimum font size 14px. High-contrast status badges for accessibility. |
| **Localization** | Language & format | Bilingual UI: **Bahasa Indonesia (default)** and **English**, with user-selectable language toggle and persisted preference. Locale-aware date/number formatting (id: DD MMM YYYY; en: MMM DD, YYYY). Phone validation for Indonesian formats (+62 or 08xx). Province/kab/kecamatan dropdowns from BPS Wilayah data. |
| **Theming** | Dark mode / light mode | Light default; optional dark mode. Respect `prefers-color-scheme` on first load, allow user toggle, persist preference. WCAG AA contrast in both themes. |
| **API Errors** | Error envelope | `{ success:false, error:{ code, message, details?, request_id } }`; validation errors return field-level details; messages localizable. | 
| **Offline Sync Conflicts** | Conflict handling | Offline queued mutations carry client timestamp/idempotency key. If server state changed (e.g. ticket closed), show conflict UI; default: do not overwrite newer server state, offer "reload & reapply". |
| **File Retention** | Storage lifecycle | Evidence/docs retained per policy (default 7 years unless legal hold/deletion request applies). Signed URLs short-lived; deletion/access requests follow UU PDP process. |
| **Rate Limiting / Auth** | Abuse protection | Rate-limit login and sensitive endpoints; lockout/backoff after repeated failed logins; audit login failures. |
| **Notifications** | Fan-out rules | Event-to-role/facility fan-out matrix defined per event type; in-app first, Supabase Email transactional notifications baseline, SMS/external campaigns Phase 3 optional. |
| **i18n Process** | Translation ownership | `id` and `en` keys required; copy reviewed by product/locale owner; CI checks for missing keys in CI. |

## F.1 Notification Fan-out Matrix (Baseline)

| Event | Recipients | Channels |
|---|---|---|
| `ticket.created` | Platform Admin (all/national ops), Facility Admin (own ticket) | In-app; email optional |
| `ticket.responded` | Facility Admin (ticket facility), assigned Field Engineer if any | In-app |
| `sla.breached` | Platform Admin, escalation contacts | In-app; email optional |
| `ticket.resolved` | Facility Admin, Platform Admin watchers | In-app |
| `pm.due_soon` | Facility Admin, assigned Field Engineer | In-app; email optional |
| `pm.completed` | Facility Admin, Platform Admin (optional digest) | In-app |
| `delivery.arrived` | Facility Admin, Platform Admin logistics | In-app |
| `handover.completed` | Facility Admin, Dinas Kesehatan (regional), Platform Admin | In-app; email optional |

## F.2 Offline Sync Conflict Contract (Baseline)

| Case | Rule |
|---|---|
| Queued mutation target unchanged | Replay with idempotency key; server accepts. |
| Target changed/newer server state | Server returns `409 CONFLICT` with current state summary; client shows conflict UI: "Reload latest" (default) or "Reapply as new note/update" where safe. |
| Ticket closed/resolved | Do not reopen by offline replay; show read-only resolution and allow new follow-up message only if policy allows. |
| Duplicate submit | Idempotency key returns original result; no duplicate record. |
| Attachment upload | Upload after connectivity restored; bind to record only after server confirms upload. |

# G. Recommended Technology Stack

See [`TECH_STACK.md`](TECH_STACK.md) for the canonical stack, architecture defaults, and implementation decisions (Nuxt.js, Supabase backend/Auth/Email/Storage, Cloudflare edge, RBAC, Audit Log, i18n, dark mode).

# H. Role-Based Access Control (RBAC)

RBAC is enforced at two layers: (1) Supabase (PostgreSQL) Row-Level Security (RLS) policies filtering data by facility_id/region, and (2) application middleware blocking unauthorized route access. Permission grants follow the principle of least privilege.

| Module / Feature | Facility Admin | Field Engineer | Platform Admin | Dinas Kesehatan | Kemenkes |
| ------------------------------------------- | -------------------- | ---------------------- | ------------------ | --------------- | -------------- |
| **Login & Profile Management** | Yes - Own profile | Yes - Own profile | Yes - All users | Yes - Own profile | Yes - Own profile |
| **Panduan — View Tutorials & Templates** | Yes - View + Download | Yes - View + Download | Yes - Manage + Upload | Yes - View | Yes - View |
| **Distribusi — View List** | Yes - Own facility only | Yes - Assigned facilities | Yes - All facilities | Yes - Regional | Yes - National |
| **Distribusi — Confirm Tanda Terima** | Yes - Own facility | No - | Yes - All | No - | No - |
| **Distribusi — Create Shipment** | No - | No - | Yes - | No - | No - |
| **Uji Fungsi — View** | Yes - Own facility | Yes - Assigned | Yes - All | Yes - Regional | Yes - National |
| **Uji Fungsi — Log Results** | No - | Yes - Assigned | Yes - All | No - | No - |
| **Pelatihan — View** | Yes - Own facility | Yes - Assigned | Yes - All | Yes - Regional | Yes - National |
| **Pelatihan — Log Training Results** | No - | Yes - Assigned | Yes - All | No - | No - |
| **Serah Terima — View** | Yes - Own facility | Yes - Assigned | Yes - All | Yes - Regional | Yes - National |
| **Serah Terima — Complete Handover** | No - | No - | Yes - | No - | No - |
| **Laporan Kendala — Create Ticket** | Yes - | No - | Yes - | No - | No - |
| **Laporan Kendala — View Tickets** | Yes - Own facility | No - | Yes - All | Yes - Regional | Yes - National |
| **Laporan Kendala — Assign Follow-up** | No - | No - | Yes - | No - | No - |
| **Laporan Kendala — Message (Tanggapan)** | Yes - Own tickets | No - | Yes - All tickets | No - | No - |
| **Monitoring Downtime — View** | Yes - Own facility | Yes - Assigned | Yes - All | Yes - Regional | Yes - National |
| **Preventive Maintenance — View** | Yes - Own facility | Yes - Assigned | Yes - All | Yes - Regional | Yes - National |
| **Preventive Maintenance — Log Completion** | Yes - Own facility | Yes - Assigned | Yes - All | No - | No - |
| **Reports & ASPAK Export** | Yes - Own facility | No - | Yes - All | Yes - Regional | Yes - National |
| **Audit Log (Log Audit)** | No - (own activity timeline only) | No - (own activity timeline only) | Yes - View/Search/Export | No - (no direct access by default) | Yes - National read-only |
| **User Management** | No - | No - | Yes - Full | No - | No - |
| **System Configuration** | No - | No - | Yes - Full | No - | No - |

## H.1 Authorization dimensions

A decision is the combination of:

| Dimension | Source | Example |
|---|---|---|
| Role | `roles.role_name` resolved from `users.role_id` | `FACILITY_ADMIN` |
| Permission | `resource.action` catalogue (section P) | `ticket.create` |
| Facility scope | `users.facility_id`, `engineer_facility_assignments` | Own Puskesmas |
| Regional scope | `user_jurisdictions` (province or city) | Province `32` |
| National scope | Role | `PLATFORM_ADMIN`, `KEMENKES` |
| Record ownership | Row columns | `reported_by`, `created_by`, `uploader_id` |
| Lifecycle state | Current row status | Ticket `SELESAI` is not editable |
| Privileged flag | `users.is_super_admin` (ADR 0009) | Role assignment |

Permission keys use `resource.action` in lowercase snake_case. The five roles are fixed. A permission is granted to a role only through the matrix in section P; `roles.permissions` is a documentation mirror and is never the authorization source.

## H.2 Enforcement points

| Layer | What it enforces | Failure behaviour |
|---|---|---|
| Navigation | Hides modules the role cannot use | Item absent |
| Route middleware | Blocks a page without the permission | Redirect to login or `/403` |
| API service | Permission + resource scope + lifecycle | `403 FORBIDDEN` or `422` |
| RLS | Row visibility and mutation | 0 rows or SQLSTATE `42501` |
| Storage policy | Object path and entity scope | `403` |
| Job | System actor with a declared bypass | Job fails and records the reason |

Frontend hiding is UX only. A request that bypasses the UI must still fail at the service and at RLS.

## H.3 Administrative safeguards

1. Only a super-admin (`PLATFORM_ADMIN` + `is_super_admin`) may create, deactivate, or change the role of a `PLATFORM_ADMIN` or another super-admin.
2. A user cannot change their own role or grant themselves `is_super_admin`.
3. The last active super-admin cannot be deactivated or demoted.
4. Role changes require a reason and are audited as `ROLE_ASSIGNED` / `ROLE_REVOKED`.
5. Admin actions on a user are visible on that user's activity timeline to the user.
6. Impersonation is not supported in v1.

## H.4 Authorization tests

Every table and endpoint requires both directions:

| Test | Expected |
|---|---|
| Facility Admin reads own-facility equipment | Visible |
| Facility Admin reads another facility's equipment | 0 rows |
| Field Engineer reads an unassigned facility | 0 rows |
| Dinas reads inside jurisdiction | Visible |
| Dinas reads outside jurisdiction | 0 rows |
| Kemenkes attempts a write | `403` |
| Platform Admin non-super attempts role grant | `403` |
| Super-admin attempts self-demotion as last super-admin | Rejected |
| Facility Admin attempts ticket status change | RLS rejects / `403` |
| Anonymous request | `401` |

# I. Audit Log & Activity Trail

The platform provides an immutable audit log for accountability, compliance, and incident investigation.

## I.1 Audit Log Requirements

| Requirement | Detail |
| --- | --- |
| **Immutable records** | Insert-only `audit_log`; no UPDATE/DELETE for application roles. Enforcement: explicit `REVOKE UPDATE, DELETE` on `audit_log` from app role; verify with `\dp audit_log`. |
| **Captured fields** | `user_id` (nullable for system/cron actors), `actor_type` (`USER`/`SYSTEM`), role/context, timestamp, action (`CREATE/UPDATE/DELETE/STATUS_CHANGE/LOGIN/FILE_UPLOAD`), `table_name`, `record_id`, `before_data`, `after_data`. |
| **Covered entities** | Critical tables including equipment, distributions, functional tests, trainings, handovers, fault tickets, downtime records, maintenance schedules (extensible). |
| **Access control** | Platform Admin and Kemenkes have read access per policy; other roles see only relevant in-module activity timelines. |
| **Retention** | Minimum 7 years; exportable for audits/investigations. |
| **UI** | Audit Log Viewer with filters (date/user/role/facility/entity/action/record) and CSV/PDF export. |

# J. Product Roadmap (Phased)

| Phase | Timeline | Deliverables | Exit Criteria |
| ----------------------------------- | ----------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| **Phase 1 MVP** | Month 1–3 | • Facility login, RBAC, profile management• Equipment master registry• Distribution tracking (Distribusi) with Tanda Terima• Basic facility-level dashboard• Panduan module (videos + templates)• Laporan Kendala (basic ticketing + messaging)• Preventive Maintenance scheduling• In-app notifications (bell) | 100% pilot facilities onboarded; distribution tracking live; fault tickets operational; PM schedules generated |
| **Phase 2 Core Operations** | Month 4–6 | • Uji Fungsi full workflow (4-step wizard)• Pelatihan scheduling & outcome tracking• Serah Terima with document upload/generation support (STTB, BASTO handover, BA ASPAK)• Monitoring Downtime (full SLA auto-logic)• Regional dashboard (Dinas Kesehatan view)• Offline PWA capability (Service Worker + IndexedDB)• Mobile-optimized UX testing | All lifecycle stages tracked digitally; 24hr SLA enforced; 80% facilities actively reporting; offline forms working in 3T pilot |
| **Phase 3 Analytics & Integration** | Month 7–9 | • National KPI dashboard (Kemenkes view)• Equipment gap heatmaps by region• ASPAK export automation• Predictive maintenance alerts (rule-based: age + maintenance_counter + downtime frequency)• Supabase Email transactional notifications (baseline) and optional SMS/external campaign provider• OpenAPI 3.0 specification published• Anomaly detection for unusual downtime patterns | National dashboard live; ASPAK exports automated weekly; predictive alerts reducing PM overdue by 30%; Transactional email delivery working reliably |
| **Phase 4 AI & National Scale** | Month 10–18 | • ML-based predictive maintenance (Random Forest on failure history)• Spare parts demand forecasting (Prophet time-series)• IoT device feed integration (connected devices)• FHIR R4 interoperability layer• Bahasa Indonesia AI chatbot for Panduan (RAG)• Full national rollout (all 38 provinces)• SLA reporting dashboard for Kemenkes accountability | AI alerts operational; full national scale achieved; RPJMN KPI reporting fully automated; Kemenkes formal acceptance |

# K. API Design — REST Endpoints

Base URL: <https://ihss.example.org/api/v1>. All endpoints require Authorization: Bearer &lt;jwt&gt; unless marked Public. Standard response envelope: { success: bool, data: any, error?: string }.

| Method | Endpoint | Description | Access Scope |
| --------- | ------------------------------------- | ------------------------------------------------------------ | ------------------------ |
| **POST** | /auth/login | Authenticate; return JWT + role | Public |
| **POST** | /auth/change-password | Change user password | Authenticated |
| **GET** | /facilities/:id | Get facility profile | Platform Admin, Dinas Kesehatan, Kemenkes, Facility Admin (own facility) |
| **GET** | /equipment | List equipment (filters: facility, status, category, search) | Role-scoped (see RBAC) |
| **POST** | /equipment | Register new equipment asset | Platform Admin |
| **GET** | /distributions | List distribution batches (paginated) | Role-scoped (see RBAC) |
| **POST** | /distributions | Create new distribution batch with serial items | Platform Admin |
| **PATCH** | /distributions/:id/receipt | Confirm delivery receipt (Tanda Terima) | Facility Admin |
| **GET** | /uji-fungsi | List functional test records | Role-scoped (see RBAC) |
| **PATCH** | /uji-fungsi/:id/instalasi | Log installation result + document | Field Engineer, Platform Admin |
| **PATCH** | /uji-fungsi/:id/hasil | Log functional test result + document | Field Engineer, Platform Admin |
| **PATCH** | /uji-fungsi/:id/verifikasi | Admin verification of test record | Platform Admin |
| **GET** | /pelatihan | List training records | Role-scoped (see RBAC) |
| **PATCH** | /pelatihan/:id/hasil | Log training outcome + document | Field Engineer, Platform Admin |
| **GET** | /serah-terima | List handover records | Role-scoped (see RBAC) |
| **PATCH** | /serah-terima/:id/complete | Complete handover; upload/generate STTB, BASTO handover, BA ASPAK | Platform Admin |
| **GET** | /laporan-kendala | List fault tickets (paginated, filtered) | Role-scoped (see RBAC) |
| **POST** | /laporan-kendala | Create new fault ticket | Facility Admin, Platform Admin |
| **PATCH** | /laporan-kendala/:id/followup | Assign follow-up action; trigger downtime | Platform Admin |
| **POST** | /laporan-kendala/:id/messages | Post message to ticket thread | Facility Admin, Platform Admin |
| **PATCH** | /laporan-kendala/:id/resolve | Mark ticket Selesai (requires BA doc) | Platform Admin |
| **GET** | /downtime | List downtime records | Role-scoped (see RBAC) |
| **GET** | /preventive-maintenance | List PM schedules (filters: due, facility, status) | Role-scoped (see RBAC) |
| **POST** | /preventive-maintenance/:id/checklist | Complete PM; upload proof; auto-create next schedule | Facility Admin, Field Engineer |
| **GET** | /notifications | List notifications for current user | Authenticated |
| **POST** | /uploads | Upload file to Supabase Storage; return signed URL | Authenticated (role-scoped bucket policies enforced) |
| **GET** | /reports/equipment-status | KPI summary: uptime %, MTTR, downtime count | Platform Admin, Dinas Kesehatan, Kemenkes |
| **GET** | /reports/aspak-export | Generate ASPAK-compatible CSV for facility/region | Facility Admin (own facility), Platform Admin, Dinas Kesehatan, Kemenkes |
| **POST** | /equipment/import | Bulk import equipment from CSV/Excel | Platform Admin |
| **GET** | /equipment/:id/qr | Generate/download equipment QR code | Platform Admin, Field Engineer |
| **PATCH** | /equipment/:id/status | Transition equipment status (maintenance/decommission) with reason | Platform Admin (all); Field Engineer (maintenance only, if policy allows) |

# L. Sample JSON Payload

## L.1 Create Fault Ticket — Request

POST /api/v1/laporan-kendalaAuthorization: Bearer &lt;jwt&gt;{ "equipment_id": "eq_IHSS-MP-001234", "serial_number": "TESTING-123456", "facility_id": "fac_PSKMS-BDG-001", "fault_type": "HARDWARE", "description": "Hardware rusak. Layar tidak menyala saat dihidupkan.", "admin_name": "Santi", "admin_phone": "08123456789", "evidence_object_path": "<https://<project-ref>.supabase.co/storage/v1/object/sign/evidence/6c894fd1.pdf?token=<signed-token>"}>

## L.2 Create Fault Ticket — Response

{ "success": true, "data": { "ticket_id": "tk_20260113_001", "ticket_number": "#20260113", "status": "PENDING", "sla_deadline": "2026-01-14T09:30:00Z", "equipment": { "product_name": "Neonatal Straight Blade Laryngoscopes", "product_code": "IHSS-MP-001234", "serial_number": "TESTING-123456" }, "facility": { "name": "Puskesmas 1", "code": "PSKMS-BDG-001" }, "created_at": "2026-01-13T09:30:00Z" }}

## L.3 Complete Preventive Maintenance — Request & Response

// RequestPOST /api/v1/preventive-maintenance/pm_001/checklist{ "execution_date": "2026-01-15", "proof_document_url": "https://<project-ref>.supabase.co/storage/v1/object/sign/pm/6c894fd1-pm.pdf?token=<signed-token>", "notes": "Maintenance Overhaul selesai. Kondisi alat baik."}// Response{ "success": true, "message": "Checklist berhasil diselesaikan. Preventive maintenance telah ditandai sebagai selesai.", "data": { "completed_pm": { "id": "pm_001", "status": "SELESAI", "counter": 2 }, "next_schedule": { "pm_id": "pm_002", "due_date": "2026-07-15", "counter": 3, "status": "BELUM_SELESAI", "maintenance_type": "Overhaul" } }}

# N. Module Catalogue

Each module below specifies its screens, operations, validation, permissions, notifications, audit events, error behaviour, and acceptance criteria. Error codes refer to [`Implementation.md` §4.4](Implementation.md#44-error-codes). Permission keys refer to section P. Where a rule is enforced by a database trigger, the trigger name is named so the reader can find it in the migration.

## N.1 Authentication and Session

| Aspect | Specification |
|---|---|
| Purpose | Establish identity through Supabase Auth and maintain a server-verified session |
| Screens | Login, forgot-password (request only), reset-password, forced password change, MFA enrolment, MFA challenge, session-expired |
| Operations | Login by username or facility code; logout; refresh; change password; enrol/verify MFA |
| Validation | Identifier required and ≤100 chars; password required; generic failure message; rate limit 5 failures per identifier per 15 minutes and 20 per IP per 15 minutes |
| Rules | Identifier resolved to the provisioned email server-side; no password is stored in the app schema; inactive or missing profile denies access; first login forces password change; super-admin requires MFA (ADR 0009) |
| Permissions | Public (login, forgot-password), `auth.session` (authenticated) |
| Notifications | `LOGIN_FAILURE` security notice after 3 consecutive failures (if email is known); password changed confirmation |
| Audit | `LOGIN`, `LOGOUT`, `LOGIN_FAILURE`, `PASSWORD_CHANGE`, `MFA_ENROLLED` |
| Errors | `UNAUTHENTICATED`, `SESSION_EXPIRED`, `RATE_LIMITED`, `VALIDATION_ERROR` |
| Acceptance | Correct credentials create a session; wrong credentials return one generic message; a deactivated user cannot log in; an expired token is refreshed or returns `SESSION_EXPIRED`; no token appears in a URL or log |

## N.2 User and Access Administration

| Aspect | Specification |
|---|---|
| Purpose | Provision users, assign roles and scopes, deactivate leavers |
| Screens | User list, user detail, invite/create, edit role and scope, deactivate/reactivate, jurisdiction editor, engineer assignment editor, role-change confirmation |
| Operations | Create user (Auth + profile), edit profile, assign role, assign facility/region/jurisdiction/assignments, deactivate, resend invite |
| Validation | Unique username and email; email format; role must be one of the five; `FACILITY_ADMIN` requires `facility_id`; `DINAS_KESEHATAN` requires at least one jurisdiction; `FIELD_ENGINEER` requires at least one active assignment or none with a warning; reason required for role change and deactivation |
| Rules | Only Platform Admin; only super-admin may touch `PLATFORM_ADMIN`; no self-role change; last super-admin protected; deactivation revokes sessions |
| Permissions | `user.read`, `user.create`, `user.update`, `user.deactivate`, `user.role.assign`, `user.scope.assign` |
| Notifications | Account created (invite), role changed, account deactivated |
| Audit | `USER_CREATED`, `USER_UPDATED`, `USER_DEACTIVATED`, `ROLE_ASSIGNED`, `ROLE_REVOKED`, `SCOPE_CHANGED`, `SUPER_ADMIN_GRANTED` |
| Errors | `DUPLICATE_RECORD`, `FORBIDDEN`, `BUSINESS_RULE_VIOLATION` (last super-admin, missing scope) |
| Acceptance | Created user receives an invite and can log in; role change takes effect on the next request; deactivated user's next request returns `401`; every change appears in the audit log once |

## N.3 Guidance Hub (Panduan)

| Aspect | Specification |
|---|---|
| Purpose | Publish standard operating guidance, templates, and videos |
| Screens | Guidance list, category filter, detail, search, admin upload/edit form |
| Operations | Browse, search, download, upload, publish, unpublish, replace version |
| Validation | Title and category required; file type PDF/MP4/JPG/PNG/DOCX; ≤50 MB for video, ≤5 MB for documents; malware scan result required before publish |
| Rules | Only Platform Admin publishes; unpublished items are hidden from non-admins; old versions remain downloadable while referenced; downloads use signed URLs with 1-hour TTL |
| Permissions | `guidance.read`, `guidance.manage` |
| Notifications | None on browse; publish notice to Facility Admins and Field Engineers (in-app, opt-out by user preference) |
| Audit | `GUIDANCE_PUBLISHED`, `GUIDANCE_UNPUBLISHED`, `FILE_UPLOAD`, `FILE_DOWNLOAD` (aggregate, not per click) |
| Errors | `UNSUPPORTED_MEDIA_TYPE`, `PAYLOAD_TOO_LARGE`, `FORBIDDEN` |
| Acceptance | A Facility Admin sees only published items; an unpublished item returns `404`; a 6 MB document is rejected before upload; a signed URL expires after one hour |

## N.4 Dashboard and Reports

| Aspect | Specification |
|---|---|
| Purpose | Give each role a scoped operational picture and export capability |
| Screens | Facility dashboard, regional dashboard, national dashboard, equipment status report, downtime report, PM compliance report, export dialog |
| Operations | View KPI cards, filter by period/facility/category/status, drill down, export CSV/PDF |
| Validation | Date range required and ≤366 days; end ≥ start; facility/region filter must be inside the caller's scope; export format in `csv,pdf` |
| Rules | KPIs follow [`KPI.md`](KPI.md) exactly; no utilization number is shown when the underlying report is absent; exports are generated asynchronously above 5,000 rows |
| Permissions | `dashboard.read`, `report.read`, `report.export` |
| Notifications | Export ready (in-app + email link) |
| Audit | `EXPORT_REQUESTED`, `EXPORT_COMPLETED`, `EXPORT_FAILED` |
| Errors | `VALIDATION_ERROR`, `FORBIDDEN`, `DEPENDENCY_UNAVAILABLE` |
| Acceptance | A Facility Admin sees only own-facility data; Dinas sees only jurisdiction; national roles see national; an empty dataset shows an empty state, not zero-filled charts; an export above the threshold is queued and does not block the request |

## N.5 Distribution and Delivery Receipt (Distribusi)

| Aspect | Specification |
|---|---|
| Purpose | Track a batch of equipment from central dispatch to facility receipt |
| Screens | Distribution list, batch detail, create batch, add items, receipt form, evidence upload, receipt confirmation |
| Operations | Create batch, attach equipment items, edit before dispatch, mark dispatched, confirm receipt with receiver data and evidence, view history |
| Validation | Batch code unique; resi required; dispatch date required; actual delivery ≥ dispatch date; items must exist and be unassigned to another open batch; receiver name/role/phone required; receipt document required; equipment must belong to the batch facility |
| Rules | Only Platform Admin creates; only the destination Facility Admin confirms; one equipment item in one open distribution; confirmation is one-way (`ON_DELIVERY → SELESAI`); receipt sets equipment `DELIVERED`; a rejected receipt keeps `ON_DELIVERY` |
| Permissions | `distribution.read`, `distribution.create`, `distribution.update`, `distribution.receipt.confirm` |
| Notifications | Dispatch notice to facility; delivery-arrived reminder; receipt confirmation to Platform Admin |
| Audit | `DISTRIBUTION_CREATED`, `DISTRIBUTION_DISPATCHED`, `DISTRIBUTION_RECEIPT_CONFIRMED`, `FILE_UPLOAD` |
| Errors | `DUPLICATE_RECORD`, `INVALID_TRANSITION`, `BUSINESS_RULE_VIOLATION` |
| Acceptance | A Facility Admin cannot create a batch; a receipt without evidence is rejected; confirming twice returns `409`; equipment status becomes `DELIVERED` exactly once |

## N.6 Functional Testing (Uji Fungsi)

| Aspect | Specification |
|---|---|
| Purpose | Record installation and functional-test attempts with evidence and verification |
| Screens | Test queue, test detail, installation step, test-result step, verification step, attempt history |
| Operations | Start installation, record installation result and document, record functional result (`LULUS`/`GAGAL`), attach evidence, verify result |
| Validation | One active attempt per equipment at a time; installation document required before a result; result required; failed result requires a note; verification requires Platform Admin; verified attempt is immutable; a new attempt is created after a failure |
| Rules | Field Engineer must be assigned to the facility; lifecycle `INSTALLATION → FUNCTIONAL_TEST` requires a `LULUS` attempt; `FUNCTIONAL_TEST → TRAINING` requires a verified `LULUS`; failed attempts are kept, never overwritten; verification stamps `verified_at` and `verified_by` |
| Permissions | `test.read`, `test.record`, `test.verify` |
| Notifications | Test failed (facility + Platform Admin); test verified (facility); retry required reminder after 3 days |
| Audit | `FUNCTIONAL_TEST_CREATED`, `FUNCTIONAL_TEST_RESULT_RECORDED`, `FUNCTIONAL_TEST_VERIFIED`, `FILE_UPLOAD` |
| Errors | `INVALID_TRANSITION`, `BUSINESS_RULE_VIOLATION`, `FORBIDDEN`, `CONFLICT` |
| Acceptance | A Field Engineer cannot test an unassigned facility; a failed test blocks training; retry creates a new row; a verified test cannot be edited; attempt history shows every try |

## N.7 Training (Pelatihan)

| Aspect | Specification |
|---|---|
| Purpose | Schedule and record operator training, including retraining |
| Screens | Training list, schedule form, outcome form, evidence upload, history |
| Operations | Schedule, reschedule, record attendance and outcome (`LULUS`/`GAGAL`/`BELUM_DILAKSANAKAN`), attach attendance evidence, verify |
| Validation | Schedule date required and not in the past for new schedules; participants ≥1; outcome required to complete; failed outcome requires a note; retraining creates a new record |
| Rules | Only an assigned Field Engineer or Platform Admin records; training can only be recorded after a verified functional test; `LULUS` is required before handover; a failed training does not advance lifecycle |
| Permissions | `training.read`, `training.schedule`, `training.record`, `training.verify` |
| Notifications | Training scheduled; training failed and retraining required; training passed |
| Audit | `TRAINING_SCHEDULED`, `TRAINING_OUTCOME_RECORDED`, `TRAINING_VERIFIED`, `FILE_UPLOAD` |
| Errors | `VALIDATION_ERROR`, `INVALID_TRANSITION`, `BUSINESS_RULE_VIOLATION` |
| Acceptance | Training before a verified test is impossible; a failed training keeps the equipment out of handover; retraining preserves the failed record |

## N.8 Handover (Serah Terima)

| Aspect | Specification |
|---|---|
| Purpose | Formalise transfer of a working device to the facility |
| Screens | Handover queue, handover detail, document upload (STTB, BASTO, BA ASPAK), completion confirmation, activation |
| Operations | Prepare handover, upload three required documents, record signatories and date, complete handover, activate equipment |
| Validation | All three documents required; signatory names and roles required; handover date required; equipment must be in `HANDOVER`; documents must be PDF or image ≤5 MB; one handover per equipment |
| Rules | Only Platform Admin completes; completion is `PENDING → SELESAI`; activation requires `SELESAI` plus all three object paths; equipment `HANDOVER → ACTIVE` is gated by the same condition |
| Permissions | `handover.read`, `handover.manage`, `handover.complete` |
| Notifications | Handover completed to facility and Dinas; activation confirmation |
| Audit | `HANDOVER_CREATED`, `HANDOVER_DOCUMENT_UPLOADED`, `HANDOVER_COMPLETED`, `EQUIPMENT_ACTIVATED` |
| Errors | `BUSINESS_RULE_VIOLATION`, `INVALID_TRANSITION`, `DUPLICATE_RECORD` |
| Acceptance | Completion without one of the three documents is rejected by service and trigger; a second handover for the same equipment is rejected; activation appears once in status history |

## N.9 Fault Tickets (Laporan Kendala)

| Aspect | Specification |
|---|---|
| Purpose | Report a fault, coordinate a response, and close with evidence |
| Screens | Ticket list, create ticket, ticket detail, message thread, follow-up form, resolution form, evidence upload |
| Operations | Create ticket, attach evidence, assign follow-up action, post message, progress, resolve with BA Penyelesaian |
| Validation | Equipment and facility must match; fault type in enum; description 10–2,000 chars; at least one evidence file recommended (required for `OTHER`); follow-up action required to progress; BA document required to close |
| Rules | Facility Admin creates for own facility; Platform Admin for any; ticket starts `PENDING`; `PENDING → ON_PROGRESS` requires `follow_up_action`; `ON_PROGRESS → SELESAI` requires BA; no reopen in v1; progress opens downtime and sets equipment `DOWNTIME`; resolution closes downtime only when no other open ticket exists |
| Permissions | `ticket.read`, `ticket.create`, `ticket.message`, `ticket.progress`, `ticket.resolve` |
| Notifications | Ticket created (Platform Admin), follow-up assigned (facility), new message (counterparty), resolved (facility + Dinas) |
| Audit | `TICKET_CREATED`, `TICKET_FOLLOWUP_ASSIGNED`, `TICKET_MESSAGE_POSTED`, `TICKET_RESOLVED`, `FILE_UPLOAD` |
| Errors | `VALIDATION_ERROR`, `INVALID_TRANSITION`, `BUSINESS_RULE_VIOLATION`, `FORBIDDEN` |
| Acceptance | A ticket for another facility's equipment is rejected; progress without a follow-up action is rejected; resolution without BA is rejected; the thread is chronological and immutable; equipment returns to `ACTIVE` only when no open ticket or downtime remains |

## N.10 Downtime Monitoring

| Aspect | Specification |
|---|---|
| Purpose | Measure unavailability from fault response to resolution |
| Screens | Downtime list, downtime detail, active downtime banner, duration report |
| Operations | View active and historical downtime; no manual create/edit by application roles |
| Validation | One active downtime per equipment; resolution requires a resolved ticket; duration is computed server-side |
| Rules | Downtime starts when a ticket moves to `ON_PROGRESS` (trigger `open_ticket_downtime`); it ends when the ticket is `SELESAI` (trigger `close_ticket_downtime`); overlapping tickets do not create a second row; `resolved_hours` is authoritative |
| Permissions | `downtime.read` |
| Notifications | Downtime opened to Dinas; downtime resolved to facility and Dinas; long-downtime alert at 72 hours |
| Audit | `DOWNTIME_OPENED`, `DOWNTIME_RESOLVED` (system-generated, with ticket reference) |
| Errors | `CONFLICT` on duplicate active downtime (suppressed, not surfaced to users) |
| Acceptance | Two tickets for the same equipment produce one active downtime; resolution after the first ticket does not close downtime while a second remains; duration equals resolved minus started, rounded to 2 decimals |

## N.11 Preventive Maintenance (PM)

| Aspect | Specification |
|---|---|
| Purpose | Schedule and prove periodic maintenance |
| Screens | PM calendar/list, PM detail, checklist form, proof upload, completion confirmation, history |
| Operations | View due and overdue, complete checklist, upload proof, record actual date and notes, generate next cycle |
| Validation | Checklist required; actual date required and not before the previous completion; proof required; notes required for any flagged item; reason required to defer |
| Rules | Completion is `BELUM_SELESAI → SELESAI` once; completion increments `maintenance_counter`, stamps `last_maintenance_at`, and creates the next schedule with `counter + 1`; interval comes from the category (default 180 days); duplicate successor generation is suppressed by unique `(equipment_id, counter)`; equipment must be `ACTIVE` or `UNDER_MAINTENANCE` |
| Permissions | `pm.read`, `pm.complete` |
| Notifications | Due in 14 days, due today, overdue 7 days; completion confirmation |
| Audit | `PM_COMPLETED`, `PM_SCHEDULE_GENERATED`, `PM_OVERDUE`, `FILE_UPLOAD` |
| Errors | `INVALID_TRANSITION`, `BUSINESS_RULE_VIOLATION`, `DUPLICATE_RECORD` |
| Acceptance | Completing twice does not create two successors; counter increases by one; next due date equals actual date plus category interval; an incomplete checklist cannot complete; overdue appears in the dashboard |

## N.12 Notifications

| Aspect | Specification |
|---|---|
| Purpose | Inform the right user about an event without duplicating messages |
| Screens | Bell menu, notification list, notification detail, preferences |
| Operations | View, mark read, mark all read, follow deep link, change channel preference |
| Validation | Only own rows; `is_read` transition is one-way |
| Rules | In-app always; email per event matrix; no email for low-priority events; fan-out key `notify:{event_id}:{user_id}` guarantees one delivery attempt per user per event |
| Permissions | `notification.read`, `notification.update` (own) |
| Notifications | All domain events in section N.1–N.11 and [F.1](#f1-notification-fan-out-matrix-baseline) |
| Audit | `NOTIFICATION_SENT`, `NOTIFICATION_FAILED` (system actor) |
| Errors | `FORBIDDEN` for another user's notification |
| Acceptance | An event produces one row per recipient; a retried job does not duplicate; unread count matches rows; email failure does not roll back the domain transaction |

## N.13 Audit Log Viewer

| Aspect | Specification |
|---|---|
| Purpose | Let authorised users investigate who changed what, when, and from where |
| Screens | Audit list, audit detail with before/after diff, filters, export |
| Operations | Search by date, actor, role, facility, table, record, action, request id; export CSV |
| Validation | Date range ≤366 days; export ≤50,000 rows; filters validated |
| Rules | Append-only rows; Platform Admin sees all, Kemenkes read-only national, super-admin same as Platform Admin; no other role reaches the viewer; before/after shown as a redacted diff; passwords and tokens are never stored |
| Permissions | `audit.read`, `audit.export` |
| Notifications | Export ready |
| Audit | `AUDIT_EXPORTED` |
| Errors | `FORBIDDEN`, `VALIDATION_ERROR` |
| Acceptance | A Facility Admin cannot open the viewer; a Kemenkes user cannot mutate; an UPDATE or DELETE on `audit_log` is rejected by the database; export row count matches the filter; each mutation appears once |

## N.14 Reference Data and System Configuration

| Aspect | Specification |
|---|---|
| Purpose | Maintain regions, facilities, equipment categories, and operational settings |
| Screens | Region list, facility list/detail, category list, settings |
| Operations | View reference data; Platform Admin creates or edits facilities and categories; regions are imported, not hand-edited in normal operation |
| Validation | Facility code unique; region required; facility type in enum; category interval >0; name unique per level; deactivation requires no active dependency or explicit reassignment |
| Rules | Reference writes are Platform Admin only; deleting a referenced row is blocked (`ON DELETE RESTRICT`); regions come from the approved BPS snapshot (OD-03); no seed claims a complete national dataset until the snapshot is approved |
| Permissions | `reference.read`, `facility.manage`, `category.manage`, `config.manage` |
| Notifications | None |
| Audit | `FACILITY_CREATED`, `FACILITY_UPDATED`, `CATEGORY_CREATED`, `CATEGORY_UPDATED`, `CONFIG_CHANGED` |
| Errors | `DUPLICATE_RECORD`, `BUSINESS_RULE_VIOLATION`, `FORBIDDEN` |
| Acceptance | A user cannot delete a facility with equipment; a duplicate facility code is rejected; a category interval of 0 is rejected; every change is audited |

# O. End-to-End Workflows

Each workflow names its trigger, preconditions, actors, inputs, processing, transitions, notifications, audit events, success and failure outcomes, and recovery path.

## O.1 W1 — First Login and Password Change

| Field | Detail |
|---|---|
| Trigger | An invited user opens the login page for the first time |
| Preconditions | Auth user exists; `users` row active; `is_first_login = true` |
| Actors | Invited user, Supabase Auth, server |
| Inputs | Identifier, temporary password, new password twice |
| Processing | Resolve identifier → Auth sign-in → load profile → detect first login → force password change → revoke other sessions → set `is_first_login = false` |
| Transitions | Session `none → authenticated`; profile `first_login → active` |
| Notifications | Password changed confirmation |
| Audit | `LOGIN`, `PASSWORD_CHANGE` |
| Success | User reaches the role dashboard |
| Failure | Wrong password → generic error and rate limit; inactive profile → deny and sign out; weak password → field errors |
| Recovery | Retry within the rate limit; contact Platform Admin for re-invite |

## O.2 W2 — User Provisioning and Role Change

| Field | Detail |
|---|---|
| Trigger | Platform Admin creates a user or changes a role |
| Preconditions | Actor is Platform Admin; for `PLATFORM_ADMIN` targets, actor is super-admin; scope prerequisites met |
| Actors | Platform Admin, super-admin, Supabase Auth, server |
| Inputs | Email, username, full name, role, facility/region/jurisdiction/assignments, reason |
| Processing | Validate → create Auth user → insert profile → assignment rows → audit → send invite |
| Transitions | User `absent → invited → active`; role `old → new` |
| Notifications | Invite; role changed; scope changed |
| Audit | `USER_CREATED`, `ROLE_ASSIGNED`, `ROLE_REVOKED`, `SCOPE_CHANGED` |
| Success | Invite delivered; new permissions apply on the next request |
| Failure | Duplicate email/username → `DUPLICATE_RECORD`; missing required scope → `VALIDATION_ERROR`; non-super tries to change an admin → `FORBIDDEN` |
| Recovery | Correct the payload; if Auth user was created but the profile insert failed, the service deletes the orphan Auth user or reports it for reconciliation |

## O.3 W3 — Distribution Dispatch and Receipt

| Field | Detail |
|---|---|
| Trigger | Platform Admin creates a shipment; facility confirms arrival |
| Preconditions | Equipment exists and is `PENDING_DELIVERY`; facility exists and is active |
| Actors | Platform Admin, Facility Admin |
| Inputs | Batch code, resi, carrier, facility, dispatch date, equipment items; receipt: receiver data, date, evidence |
| Processing | Create batch → attach items → dispatch → facility uploads evidence → confirm receipt in one transaction |
| Transitions | Distribution `ON_DELIVERY → SELESAI`; equipment `PENDING_DELIVERY → ON_DELIVERY → DELIVERED` |
| Notifications | Dispatch, arrival reminder, receipt confirmation |
| Audit | `DISTRIBUTION_CREATED`, `DISTRIBUTION_DISPATCHED`, `DISTRIBUTION_RECEIPT_CONFIRMED`, `FILE_UPLOAD` |
| Success | Receipt recorded; equipment available for installation |
| Failure | Wrong facility → `403`; missing evidence → `422`; already received → `409`; item in another open batch → `BUSINESS_RULE_VIOLATION` |
| Recovery | Reload batch and resolve the conflict; a mis-assigned item is removed by Platform Admin before dispatch |

## O.4 W4 — Installation and Functional Test, Including Retry

| Field | Detail |
|---|---|
| Trigger | Delivered equipment reaches the facility and the engineer starts installation |
| Preconditions | Equipment `DELIVERED`; engineer assigned; facility active |
| Actors | Field Engineer, Platform Admin (verify) |
| Inputs | Installation date and document; test result; evidence; failure note |
| Processing | Start installation → equipment `INSTALLATION`; record installation → `FUNCTIONAL_TEST` only after a `LULUS` row exists; verify result; on failure create a new attempt |
| Transitions | `DELIVERED → INSTALLATION → FUNCTIONAL_TEST`; pause on failure |
| Notifications | Failure to facility and Platform Admin; verification to facility; retry reminder |
| Audit | `FUNCTIONAL_TEST_CREATED`, `FUNCTIONAL_TEST_RESULT_RECORDED`, `FUNCTIONAL_TEST_VERIFIED`, `FILE_UPLOAD` |
| Success | Verified `LULUS`; equipment ready for training |
| Failure | `GAGAL` keeps the equipment in `FUNCTIONAL_TEST`; a retry is a new row; the old row is untouched |
| Recovery | Fix, create a new attempt, attach new evidence, verify |

## O.5 W5 — Training, Including Failure and Retraining

| Field | Detail |
|---|---|
| Trigger | Verified functional test; training is scheduled |
| Preconditions | Equipment `FUNCTIONAL_TEST` with verified `LULUS`; trainer assigned |
| Actors | Field Engineer, Platform Admin (verify) |
| Inputs | Schedule date, participants, outcome, attendance evidence, note |
| Processing | Schedule → record outcome → verify → on `LULUS` allow `TRAINING`; on `GAGAL` create a retraining record |
| Transitions | Equipment `FUNCTIONAL_TEST → TRAINING`; training `MENUNGGU_JADWAL → TERJADWAL → LULUS/GAGAL` |
| Notifications | Scheduled, failed, passed |
| Audit | `TRAINING_SCHEDULED`, `TRAINING_OUTCOME_RECORDED`, `TRAINING_VERIFIED` |
| Success | `LULUS` unlocks handover |
| Failure | `GAGAL` blocks handover; no lifecycle change |
| Recovery | Schedule retraining; history remains visible |

## O.6 W6 — Handover and Activation

| Field | Detail |
|---|---|
| Trigger | Training passed; Platform Admin prepares handover |
| Preconditions | Equipment `TRAINING`; successful training exists |
| Actors | Platform Admin, facility signatory |
| Inputs | STTB, BASTO, BA ASPAK, signatories, date |
| Processing | Create handover → upload three documents → record signatories → complete → equipment `HANDOVER` → activate |
| Transitions | Handover `PENDING → SELESAI`; equipment `TRAINING → HANDOVER → ACTIVE` |
| Notifications | Completed to facility and Dinas; activation confirmation |
| Audit | `HANDOVER_CREATED`, `HANDOVER_DOCUMENT_UPLOADED`, `HANDOVER_COMPLETED`, `EQUIPMENT_ACTIVATED` |
| Success | Equipment `ACTIVE`; documents available to authorised roles |
| Failure | Missing document → `422`; second handover → `DUPLICATE_RECORD`; activation before `SELESAI` → trigger gate |
| Recovery | Upload the missing document and retry; never bypass the trigger |

## O.7 W7 — Fault Report to Resolution

| Field | Detail |
|---|---|
| Trigger | Facility Admin reports a fault, online or offline |
| Preconditions | Equipment belongs to the caller's facility; equipment `ACTIVE` |
| Actors | Facility Admin, Platform Admin, system |
| Inputs | Equipment, fault type, description, evidence; follow-up action; messages; BA Penyelesaian |
| Processing | Create `PENDING` → Platform Admin assigns follow-up → `ON_PROGRESS` + downtime opens + equipment `DOWNTIME` → message/repair → upload BA → `SELESAI` + downtime closes → equipment `ACTIVE` when clear |
| Transitions | Ticket `PENDING → ON_PROGRESS → SELESAI`; equipment `ACTIVE → DOWNTIME → ACTIVE` |
| Notifications | Created, responded, message, resolved, SLA |
| Audit | `TICKET_CREATED`, `TICKET_FOLLOWUP_ASSIGNED`, `TICKET_MESSAGE_POSTED`, `TICKET_RESOLVED`, `FILE_UPLOAD` |
| Success | Closed with evidence; equipment active |
| Failure | Equipment/facility mismatch → `400`; progress without action → `422`; close without BA → `422`; stale update → `409` |
| Recovery | Reload the ticket, apply the missing step; never overwrite the thread |

## O.8 W8 — SLA Breach and Downtime Handling

| Field | Detail |
|---|---|
| Trigger | Cron every 15 minutes; or a ticket moves to `ON_PROGRESS` |
| Preconditions | Ticket `PENDING` or `ON_PROGRESS`; downtime active or absent |
| Actors | System, Platform Admin, Dinas (observer) |
| Inputs | `sla_deadline`, current time, ticket state |
| Processing | Scan → classify breach → notify once → ensure one downtime row → on resolution compute hours → close only when no open ticket remains |
| Transitions | Downtime `ON_PROGRESS → RESOLVED`; equipment `DOWNTIME → ACTIVE` |
| Notifications | `SLA_BREACH` to Platform Admin and Dinas; long-downtime alert |
| Audit | `SLA_BREACH_DETECTED`, `DOWNTIME_OPENED`, `DOWNTIME_RESOLVED` (system) |
| Success | One notification per breach; one downtime row per incident |
| Failure | Job retry duplicates → idempotency key prevents; two open tickets → downtime stays open |
| Recovery | Job retries with backoff; duplicate suppression by key; manual verification through the audit trail |

## O.9 W9 — Preventive Maintenance Cycle

| Field | Detail |
|---|---|
| Trigger | Cron daily creates reminders; user opens a due schedule |
| Preconditions | Equipment `ACTIVE` or `UNDER_MAINTENANCE`; schedule `BELUM_SELESAI` |
| Actors | Facility Admin, Field Engineer, Platform Admin |
| Inputs | Checklist, actual date, proof, notes |
| Processing | Validate checklist and proof → complete → increment counter → stamp equipment → generate successor |
| Transitions | PM `BELUM_SELESAI → SELESAI`; equipment unchanged except `last_maintenance_at` and counter |
| Notifications | Due in 14 days, today, overdue; completion |
| Audit | `PM_COMPLETED`, `PM_SCHEDULE_GENERATED`, `PM_OVERDUE` |
| Success | Next schedule exists with counter + 1 |
| Failure | Missing proof → `422`; duplicate complete → `409`; retry job → unique constraint suppresses duplicate |
| Recovery | Attach proof and retry; never edit a completed cycle |

## O.10 W10 — Guidance Publish and Download

| Field | Detail |
|---|---|
| Trigger | Platform Admin uploads a document or video |
| Preconditions | Platform Admin; file passes type and size rules |
| Actors | Platform Admin, authenticated readers |
| Inputs | Title, category, description, file |
| Processing | Request signed upload → validate → upload → register metadata → scan → publish |
| Transitions | Guidance `draft → published → unpublished` |
| Notifications | Publish notice |
| Audit | `FILE_UPLOAD`, `GUIDANCE_PUBLISHED`, `GUIDANCE_UNPUBLISHED` |
| Success | Item visible to authorised roles; download link valid for one hour |
| Failure | Wrong type/size → `415`/`413`; scan failure → item stays draft; publish by non-admin → `403` |
| Recovery | Replace the file and republish; old version remains while referenced |

## O.11 W11 — Dashboard Review and Export

| Field | Detail |
|---|---|
| Trigger | User opens a dashboard or requests an export |
| Preconditions | Authenticated; scope covers the requested data |
| Actors | All roles (read), Platform Admin/Dinas/Kemenkes (export) |
| Inputs | Period, filters, format |
| Processing | Authorise scope → run aggregate query → render KPI → queue large export → notify |
| Transitions | Export `requested → processing → ready/failed` |
| Notifications | Export ready with a short-lived link |
| Audit | `EXPORT_REQUESTED`, `EXPORT_COMPLETED`, `EXPORT_FAILED` |
| Success | Numbers match [`KPI.md`](KPI.md); export downloads |
| Failure | Out-of-scope filter → `403`; empty range → empty state, not an error |
| Recovery | Narrow the range; retry a failed export; the failure is visible in the audit log |

## O.12 W12 — Offline Fault Capture and Synchronisation

| Field | Detail |
|---|---|
| Trigger | Facility Admin submits a fault report with no connectivity |
| Preconditions | Valid local session; equipment data cached; IndexedDB available |
| Actors | Facility Admin, service worker, server |
| Inputs | Same as W7 plus a client-generated idempotency key and client timestamp |
| Processing | Validate locally → store payload and blobs → mark queued → on reconnect replay with the key → server authenticates, authorises, validates, deduplicates |
| Transitions | Queue `queued → syncing → synced/conflict/failed` |
| Notifications | Queued, synced, conflict |
| Audit | `TICKET_CREATED` only when the server accepts; queued items are not audited |
| Success | Ticket exists once; local queue clears |
| Failure | `409` conflict → show server state; `403` → discard and explain; expired session → queue blocked until re-login |
| Recovery | User resolves the conflict and reapplies; queue expires after 7 days; logout purges queued data |

# P. Permission Catalogue

Permission keys are the contract between the UI, the service, and the tests. A key is granted only when the role's scope permits the resource; scope is evaluated separately.

| Permission | Facility Admin | Field Engineer | Platform Admin | Dinas Kesehatan | Kemenkes |
|---|---|---|---|---|---|
| `auth.session` | yes | yes | yes | yes | yes |
| `profile.update` | own | own | own | own | own |
| `guidance.read` | yes | yes | yes | yes | yes |
| `guidance.manage` | no | no | yes | no | no |
| `dashboard.read` | own facility | assigned | national | jurisdiction | national |
| `report.read` | own facility | assigned | national | jurisdiction | national |
| `report.export` | own facility | no | national | jurisdiction | national |
| `distribution.read` | own facility | assigned | national | jurisdiction | national |
| `distribution.create` | no | no | yes | no | no |
| `distribution.update` | no | no | yes | no | no |
| `distribution.receipt.confirm` | own facility | no | yes | no | no |
| `test.read` | own facility | assigned | national | jurisdiction | national |
| `test.record` | no | assigned | yes | no | no |
| `test.verify` | no | no | yes | no | no |
| `training.read` | own facility | assigned | national | jurisdiction | national |
| `training.schedule` | no | assigned | yes | no | no |
| `training.record` | no | assigned | yes | no | no |
| `training.verify` | no | no | yes | no | no |
| `handover.read` | own facility | assigned | national | jurisdiction | national |
| `handover.manage` | no | no | yes | no | no |
| `handover.complete` | no | no | yes | no | no |
| `ticket.read` | own facility | no | national | jurisdiction | national |
| `ticket.create` | own facility | no | yes | no | no |
| `ticket.message` | own tickets | no | all | no | no |
| `ticket.progress` | no | no | yes | no | no |
| `ticket.resolve` | no | no | yes | no | no |
| `downtime.read` | own facility | assigned | national | jurisdiction | national |
| `pm.read` | own facility | assigned | national | jurisdiction | national |
| `pm.complete` | own facility | assigned | yes | no | no |
| `notification.read` | own | own | own | own | own |
| `notification.update` | own | own | own | own | own |
| `audit.read` | no | no | yes | no | yes (read-only) |
| `audit.export` | no | no | yes | no | no |
| `user.read` | no | no | yes | no | no |
| `user.create` | no | no | yes | no | no |
| `user.update` | no | no | yes | no | no |
| `user.deactivate` | no | no | yes | no | no |
| `user.role.assign` | no | no | super-admin only | no | no |
| `user.scope.assign` | no | no | yes | no | no |
| `reference.read` | yes | yes | yes | yes | yes |
| `facility.manage` | no | no | yes | no | no |
| `category.manage` | no | no | yes | no | no |
| `config.manage` | no | no | yes | no | no |
| `equipment.read` | own facility | assigned | national | jurisdiction | national |
| `equipment.create` | no | no | yes | no | no |
| `equipment.update` | no | no | yes | no | no |
| `equipment.status.transition` | no | maintenance only, if policy allows (v1: no) | yes | no | no |

# M. AI & Predictive Analytics Use Cases

| Use Case | ML Approach | Input Features | Output | Roadmap Phase |
| ------------------------------------------------- | ---------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- | ------------- |
| **Predictive Maintenance — Failure Risk Scoring** | Supervised classification (Random Forest / XGBoost) trained on historical breakdown data | Device age, maintenance_counter, days since last PM, downtime frequency, fault_type history, device category | Risk score 0–100 per device per week; alert if > 70% failure probability in next 30 days | Phase 4 |
| **Spare Parts Demand Forecasting** | Time-series forecasting (Facebook Prophet / LSTM) | Historical repair logs, fault types by device category, device counts per region, seasonal patterns | Monthly spare parts demand forecast per product per province; reorder triggers | Phase 4 |
| **Downtime Anomaly Detection** | Unsupervised clustering (Isolation Forest) | Downtime frequency, duration, facility, device type, geographic cluster | Flag facilities with statistically abnormal downtime patterns for Dinas Kesehatan intervention | Phase 3 |
| **ASPAK Compliance Prediction** | `Rule-based scoring → gradient boosted classifier` | Handover status, days since last ASPAK update, training completion, facility responsiveness score | Predict non-compliant facilities 30 days ahead; generate intervention priority list for Dinas | Phase 3 |
| **AI Chatbot — Panduan Assistant** | RAG (Retrieval-Augmented Generation) over Panduan document corpus | User question in Bahasa Indonesia, indexed Panduan PDFs and video transcripts | Instant contextual answers to facility admin questions; reduces support ticket volume | Phase 4 |

End of Product Requirements Document (PRD)
