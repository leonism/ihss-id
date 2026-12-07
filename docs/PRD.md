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
| **Trigger Logic** | AUTO: Platform Admin assigns follow-up action on a ticket; AUTO_SLA: 24 hours pass without response |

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
| Trigger B | SLA job finds PENDING ticket past `sla_deadline` -> create/flag downtime (`AUTO_SLA`), escalate notification; do not create duplicate active downtime record. |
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

# M. AI & Predictive Analytics Use Cases

| Use Case | ML Approach | Input Features | Output | Roadmap Phase |
| ------------------------------------------------- | ---------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- | ------------- |
| **Predictive Maintenance — Failure Risk Scoring** | Supervised classification (Random Forest / XGBoost) trained on historical breakdown data | Device age, maintenance_counter, days since last PM, downtime frequency, fault_type history, device category | Risk score 0–100 per device per week; alert if > 70% failure probability in next 30 days | Phase 4 |
| **Spare Parts Demand Forecasting** | Time-series forecasting (Facebook Prophet / LSTM) | Historical repair logs, fault types by device category, device counts per region, seasonal patterns | Monthly spare parts demand forecast per product per province; reorder triggers | Phase 4 |
| **Downtime Anomaly Detection** | Unsupervised clustering (Isolation Forest) | Downtime frequency, duration, facility, device type, geographic cluster | Flag facilities with statistically abnormal downtime patterns for Dinas Kesehatan intervention | Phase 3 |
| **ASPAK Compliance Prediction** | `Rule-based scoring → gradient boosted classifier` | Handover status, days since last ASPAK update, training completion, facility responsiveness score | Predict non-compliant facilities 30 days ahead; generate intervention priority list for Dinas | Phase 3 |
| **AI Chatbot — Panduan Assistant** | RAG (Retrieval-Augmented Generation) over Panduan document corpus | User question in Bahasa Indonesia, indexed Panduan PDFs and video transcripts | Instant contextual answers to facility admin questions; reduces support ticket volume | Phase 4 |

End of Product Requirements Document (PRD)
