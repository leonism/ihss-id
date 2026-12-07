**INDONESIA HEALTH SYSTEMS STRENGTHENING**

**(IHSS)**

**UAT Plan**

_Test Scenarios, Acceptance Criteria & Sign-Off Framework_

## Table of Contents

- [**1\. Document Purpose & Scope**](#1-document-purpose-scope)
- [**2\. Testing Objectives**](#2-testing-objectives)
- [**3\. Testing Scope**](#3-testing-scope)
  - [**3.1 In Scope**](#31-in-scope)
  - [**3.2 Out of Scope**](#32-out-of-scope)
- [**4\. Test Environment & Data Setup**](#4-test-environment-data-setup)
  - [**4.1 Environment Configuration**](#41-environment-configuration)
  - [**4.2 Pre-Seeded Test Data**](#42-pre-seeded-test-data)
  - [**4.3 Test User Credentials**](#43-test-user-credentials)
- [**5\. Entry & Exit Criteria**](#5-entry-exit-criteria)
  - [**5.1 UAT Entry Criteria**](#51-uat-entry-criteria)
  - [**5.2 UAT Exit Criteria (Acceptance Gate)**](#52-uat-exit-criteria-acceptance-gate)
- [**6\. UAT Roles & Responsibilities**](#6-uat-roles-responsibilities)
- [**7\. Defect Classification & SLA**](#7-defect-classification-sla)
- [**8\. Test Cases by Module**](#8-test-cases-by-module)
  - [**8.1 Module: Authentication & Profile Management**](#81-module-authentication-profile-management)
  - [**8.2 Module: Panduan (Guidance & Documentation)**](#82-module-panduan-guidance-documentation)
  - [**8.3 Module: Distribusi (Distribution Tracking)**](#83-module-distribusi-distribution-tracking)
  - [**8.4 Module: Uji Fungsi (Functional Testing)**](#84-module-uji-fungsi-functional-testing)
  - [**8.5 Module: Pelatihan (Operational Training)**](#85-module-pelatihan-operational-training)
  - [**8.6 Module: Serah Terima (Formal Handover)**](#86-module-serah-terima-formal-handover)
  - [**8.7 Module: Laporan Kendala (Fault Reporting)**](#87-module-laporan-kendala-fault-reporting)
  - [**8.8 Module: Monitoring Downtime**](#88-module-monitoring-downtime)
  - [**8.9 Module: Preventive Maintenance**](#89-module-preventive-maintenance)
  - [**8.10 Cross-Cutting: Role-Based Access Control (RBAC)**](#810-cross-cutting-role-based-access-control-rbac)
  - [**8.10b Reporting & Dashboard Correctness**](#810b-reporting-dashboard-correctness)
  - [**8.10c Equipment, File, Notification & Dashboard Tests**](#810c-equipment-file-notification-dashboard-tests)
  - [**8.11 Cross-Cutting: Audit Log & Activity Trail**](#811-cross-cutting-audit-log-activity-trail)
  - [**8.12 Non-Functional & Performance Tests**](#812-non-functional-performance-tests)
- [**9\. UAT Execution Schedule**](#9-uat-execution-schedule)
- [**10\. Defect Log Template**](#10-defect-log-template)
- [**11\. Formal Sign-Off Framework**](#11-formal-sign-off-framework)

# **1\. Document Purpose & Scope**

> **Canonical source for:** UAT scope, test cases, execution, defect/sign-off process. Defers to `PRD.md`/`BRD.md` for requirements.


This User Acceptance Testing (UAT) Plan defines the structured testing framework for the IHSS platform (ihss.example.org), developed by IHSS Contributors. It provides a comprehensive set of test scenarios, acceptance criteria, role-based testing responsibilities, and a formal sign-off framework for use by Kementerian Kesehatan (Kemenkes), Dinas Kesehatan, and implementing facility partners prior to national rollout.

UAT is the final validation gate before production deployment. It ensures that the platform meets all business requirements documented in the IHSS Business Requirements Document (BRD v1.0) and that all user-facing workflows described in the Product Requirements Document (PRD v1.0) function correctly under real-world operational conditions.

| **Attribute** | **Detail** |
| ------------------- | --------------------------------------------------------------------- |
| Document ID | IHSS-UAT-001 |
| Version | 1.0 |
| Date | April 2026 |
| Prepared By | IHSS Contributors — Quality Assurance & Implementation Team |
| Reviewed By | Kemenkes Direktorat Tata Kelola Alat Kesehatan |
| Testing Environment | ihss-staging.ihss.example.org (isolated from production data) |
| Test Data | Pre-seeded anonymised facility and equipment data (see Section 4) |
| Sign-Off Authority | Kemenkes (national acceptance), Dinas Kesehatan (regional acceptance) |
| Reference Documents | IHSS-BRD-001 v1.0, IHSS-PRD-001 v1.0, IHSS-ERD-001 v1.0 |

# **2\. Testing Objectives**

The UAT process pursues the following objectives, each aligned to a corresponding section of the BRD:

| **Objective ID** | **Objective** | **BRD Reference** |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------- |
| OBJ-01 | Verify that all equipment lifecycle stages — from distribution to decommission — are tracked accurately and transitions are enforced correctly by the system | BR-EQ-01 to BR-EQ-06 |
| OBJ-02 | Validate the complete distribution and delivery confirmation workflow, including document generation and receiver info capture | BR-DIST-01 to BR-DIST-05 |
| OBJ-03 | Confirm that Uji Fungsi (functional testing) and Pelatihan (operational training) workflows capture all required data and correctly update equipment status | BR-UFT-01, BR-PLT-01 to BR-PLT-03 |
| OBJ-04 | Validate the Serah Terima (formal handover) process including BASTO, STTB, and BA ASPAK document upload and status transitions | BR-ST-01 to BR-ST-03 |
| OBJ-05 | Verify fault ticket creation, SLA enforcement (24-hour response), follow-up action assignment, messaging, and resolution with BA Penyelesaian Keluhan | BR-LK-01 to BR-LK-06 |
| OBJ-06 | Confirm Monitoring Downtime accurately reflects device state and is triggered by both manual follow-up assignment and SLA breach | BR-DT-01 |
| OBJ-07 | Validate Preventive Maintenance scheduling, completion logging, and automatic next-cycle generation | BR-MNT-01 to BR-MNT-05 |
| OBJ-08 | Verify Role-Based Access Control (RBAC) — each role can access only their permitted modules and actions | PRD Section H |
| OBJ-09 | Validate document template download, video tutorial access, and Panduan module completeness | BR-RPT-01, PRD Section C.2 |
| OBJ-10 | Confirm notification delivery (in-app bell) for all trigger events across all roles | FR-NOT-01 |
| OBJ-11 | Verify non-functional requirements: page load performance, offline form capability, and mobile responsiveness on Android Chrome | PRD Section F |
| OBJ-12 | Verify Audit Log captures critical mutations immutably and enforces role-based read access | PRD Section I / BR-RPT-04 |

# **3\. Testing Scope**

## **3.1 In Scope**

- All 8 platform modules: Panduan, Distribusi, Uji Fungsi, Pelatihan, Serah Terima, Laporan Kendala, Monitoring Downtime, Preventive Maintenance
- Authentication, password change, and session management
- Role-based access control across all 5 roles: Facility Admin, Field Engineer, Platform Admin, Dinas Kesehatan, Kemenkes
- File upload and document download for all document types (BASTO, STTB, BA Uji Fungsi, BA Pelatihan, BA Penyelesaian Keluhan, etc.)
- In-app notification delivery for all event triggers
- Automated SLA breach detection (24-hour ticket response window)
- Automated PM next-cycle generation after checklist completion
- Mobile responsiveness on Android Chrome (minimum screen 375px)
- Offline form submission capability for Laporan Kendala and PM Checklist (PWA)

## **3.2 Out of Scope**

- ASPAK API live integration (export CSV only in this phase — API integration is Phase 3)
- SMS/external email notification campaigns (Phase 3 — not in MVP UAT); Supabase Email auth/transactional notifications are configured but not bulk-campaign tested
- IoT device feed integration (Phase 3 roadmap)
- Load/stress testing and penetration testing (covered in separate Security Architecture document)
- BPJS Kesehatan live data integration
- AI/ML predictive features (Phase 4 roadmap)

# **4\. Test Environment & Data Setup**

## **4.1 Environment Configuration**

| **Parameter** | **Configuration** |
| -------------------- | --------------------------------------------------------------------------------------------------------- |
| UAT URL | <https://ihss-staging.ihss.example.org> |
| Environment | Staging — isolated from production, identical infrastructure (Cloudflare Workers, Cloudflare global network) |
| Database | Dedicated Supabase (PostgreSQL) staging instance with anonymised seed data |
| File Storage | Dedicated Supabase Storage staging bucket (ihss-staging-documents) |
| Browser Requirements | Google Chrome latest (desktop); Chrome for Android (mobile UAT) |
| Network Conditions | Standard WiFi for primary tests; 4G throttle simulation for performance tests; offline mode for PWA tests |
| Test Data Reset | Staging database can be reset to baseline seed state by Platform Admin before each test phase |

## **4.2 Pre-Seeded Test Data**

| **Entity** | **Test Records** | **Details** |
| ------------- | ---------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| Regions | 5 | KAB. BANDUNG, KAB. BOGOR (JAWA BARAT), KOTA ADM. JAKARTA PUSAT (DKI JAKARTA), KOTA SEMARANG (JAWA TENGAH), KOTA MAKASSAR (SULAWESI SELATAN) |
| Facilities | 10 | 6 Puskesmas (PSKMS-UAT-001 to 006), 2 RSUD (RSUD-UAT-001, 002), 2 Puskesmas in 3T region (PSKMS-3T-001, 002) |
| Users | 9 accounts | 2 Facility Admins, 2 Field Engineers, 2 Platform Admins, 2 Dinas Kesehatan, 1 Kemenkes |
| Equipment | 20 | Neonatal Straight Blade Laryngoscopes (8 units), Infusion Pump (6 units), Pulse Oximeter (6 units) — across various lifecycle stages |
| Distributions | 6 | 2 completed (Selesai), 2 in delivery (On Delivery), 2 pending receipt — pre-assigned to test facilities |
| Fault Tickets | 5 | 1 Pending, 1 On Progress (with messages), 1 Selesai (with BA Penyelesaian), 2 Pending SLA breach simulation |
| PM Schedules | 10 base rows | 5 upcoming (due in 14 days — for alert testing), 3 overdue, 2 completed. Completion generates the next cycle, so the table holds 12 rows after seeding. |

## **4.3 Test User Credentials**

| **Test Role** | **Username** | **Default Password** | **Facility / Scope** |
| --------------- | ------------- | -------------------- | --------------------------------------- |
| Facility Admin | UAT-FA-001 | UATtest@2026 | PSKMS-UAT-001 (Puskesmas Bandung 1) |
| Facility Admin | UAT-FA-002 | UATtest@2026 | PSKMS-3T-001 (Puskesmas 3T Region) |
| Field Engineer | UAT-ENG-001 | UATtest@2026 | Assigned to KAB. BANDUNG facilities |
| Field Engineer | UAT-ENG-002 | UATtest@2026 | Assigned to SULAWESI SELATAN facilities |
| Platform Admin | UAT-ADMIN-001 | UATtest@2026 | All facilities (national scope) |
| Platform Admin | UAT-ADMIN-002 | UATtest@2026 | All facilities (national scope; backup operator) |
| Dinas Kesehatan | UAT-DK-001 | UATtest@2026 | JAWA BARAT regional scope |
| Dinas Kesehatan | UAT-DK-002 | UATtest@2026 | SULAWESI SELATAN regional scope |
| Kemenkes | UAT-KMK-001 | UATtest@2026 | National scope — read-only dashboard |

# **5\. Entry & Exit Criteria**

## **5.1 UAT Entry Criteria**

The following conditions must be satisfied before UAT begins:

- Staging environment deployed and accessible at ihss-staging.ihss.example.org
- All test user credentials created and tested for login
- Seed data loaded and verified by QA team
- All Phase 1 and Phase 2 features marked 'Done' in the development backlog
- Developer-run integration tests passing at ≥ 95% on staging
- UAT participant list confirmed with names from Kemenkes, Dinas Kesehatan, and facility representatives
- UAT schedule confirmed and communicated to all participants (minimum 5 business days' notice)
- This UAT Plan document reviewed and approved by IHSS Contributors and Kemenkes UAT coordinator

## **5.2 UAT Exit Criteria (Acceptance Gate)**

UAT is considered passed and ready for production sign-off when ALL of the following are met:

- 100% of Critical priority test cases executed with Pass result
- ≥ 95% of High priority test cases executed with Pass result
- ≥ 85% of Medium priority test cases executed with Pass result
- Zero open Critical defects; all Critical defects resolved and re-tested
- All High defects either resolved or have an approved workaround documented
- Formal sign-off signatures obtained from Kemenkes UAT Coordinator and at least 2 Dinas Kesehatan representatives
- UAT Defect Log closed or all items triaged with agreed resolution timelines

# **6\. UAT Roles & Responsibilities**

| **UAT Role** | **Person / Team** | **Responsibilities** |
| --------------------------- | -------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| UAT Coordinator (Kemenkes) | Direktorat Tata Kelola Alat Kesehatan | Own the UAT process; coordinate participants; review defect log; issue formal acceptance sign-off on behalf of Kemenkes |
| UAT Participants (Facility) | Selected Puskesmas/RSUD Admins (2–3 per region) | Execute Facility Admin test cases; report defects; provide usability feedback; sign facility-level acceptance |
| UAT Participants (Dinas) | Dinas Kesehatan officers (1 per province in pilot) | Execute Dinas Kesehatan test cases; validate regional dashboard; sign regional acceptance |
| UAT Participants (Kemenkes) | Kemenkes technical staff (2 persons) | Execute Kemenkes/national-view test cases; validate KPI reports and ASPAK export |
| QA Lead | IHSS Contributors QA Team | Maintain test environment; prepare seed data; triage defects; re-test fixes; document results |
| Product Manager | IHSS Contributors PM | Facilitate UAT sessions; capture feedback; prioritize defect resolution; manage sign-off timeline |
| Developer On-Call | IHSS Contributors Engineering | Fix Critical and High defects during UAT window (max 24hr SLA for Critical, 72hr for High) |

# **7\. Defect Classification & SLA**

| **Severity** | **Definition** | **Examples** | **Fix SLA** | **UAT Impact** |
| ------------ | ------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- | --------------- | -------------------------------------------------------------------------------------- |
| Critical | Feature is completely broken; no workaround; blocks acceptance | Login fails; ticket creation crashes; equipment status not updating; file upload returns server error | 24 hours | UAT halted for affected module until fixed and re-tested |
| High | Core feature works but with significant incorrect behavior; workaround exists but is impractical for real use | SLA timer not triggering downtime; PM next-cycle not auto-generating; RBAC allowing unauthorized access to another facility's data | 72 hours | Test case marked Fail; UAT continues on unaffected modules |
| Medium | Minor incorrect behavior; workaround available; does not block core workflow | Date format inconsistency; notification bell count not updating in real time; filter not persisting after navigation | 5 business days | Test case marked Fail with note; does not block exit criteria if fixed before sign-off |
| Low | Cosmetic or UX issue; no functional impact | Typo in label; table column width misaligned; loading spinner too brief | Post-UAT sprint | Logged but does not affect UAT pass/fail outcome |

# **8\. Test Cases by Module**

Each test case follows the format: TC-ID | Test Case Name | Step-by-step test procedure | Expected Result | Executing Role | Priority | Initial Status. All test cases begin in 'Pending' status and are updated to Pass, Fail, or Blocked during execution.

## **8.1 Module: Authentication & Profile Management**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| -------------- | ------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- | -------------- | ------------ | ----------- |
| **TC-AUTH-01** | Login with valid credentials | 1\. Navigate to ihss-staging.ihss.example.org2. Enter valid username (UAT-FA-001) and password3. Click 'Masuk' | User is authenticated and redirected to their role-specific dashboard. Facility name and role shown in sidebar (Puskesmas 1 / Puskesmas). | Facility Admin | **Critical** | **Pending** |
| **TC-AUTH-02** | Login with invalid password | 1\. Enter valid username and incorrect password2. Click 'Masuk' | System displays error message. User is NOT logged in. No session created. | Facility Admin | **Critical** | **Pending** |
| **TC-AUTH-03** | First-login password change mandatory | 1\. Login with a fresh account (is_first_login = true)2. Observe system behavior | System intercepts navigation and presents mandatory password change form before any module is accessible. | Facility Admin | **Critical** | **Pending** |
| **TC-AUTH-04** | Password change via Profile menu | 1\. Login successfully2. Navigate to Profil from sidebar3. Fill in current password and new password fields4. Click 'Simpan Perubahan' | Password updated successfully. Subsequent login with new password succeeds. Old password no longer works. | Facility Admin | **High** | **Pending** |
| **TC-AUTH-05** | Session expiry and re-login | 1\. Login successfully2. Leave session idle for the configured timeout period (e.g., 60 minutes)3. Attempt to navigate to any module | User is automatically logged out and redirected to login screen. Session token invalidated. | All Roles | **High** | **Pending** |
| **TC-AUTH-06** | Panduan login guide ('Tampilkan Petunjuk Login') | 1\. On the login page, click 'Tampilkan Petunjuk Login' | A collapsible guide expands with login instructions. Guide can be collapsed again. | (Pre-login) | **Medium** | **Pending** |

## **8.2 Module: Panduan (Guidance & Documentation)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------- | ------------------------------------------------ | ---------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------- | ------------ | ----------- |
| **TC-PAN-01** | Access Video Tutorial tab | 1\. Login as Facility Admin2. Navigate to Panduan → Video Tutorial tab | Video Tutorial tab is active. Video thumbnails displayed (at minimum: 'Panduan Penggunaan Aplikasi', 'Panduan Produk Laryngoscope'). Search bar present. | Facility Admin | **High** | **Pending** |
| **TC-PAN-02** | Search video tutorial by keyword | 1\. In Video Tutorial tab, type 'Laryngoscope' in search bar | Search results filter to show only videos matching the keyword. Non-matching videos hidden. | Facility Admin | **Medium** | **Pending** |
| **TC-PAN-03** | Play video tutorial | 1\. Click play button on any video thumbnail | Video plays within the platform (embedded player or external link). No error. | Facility Admin | **High** | **Pending** |
| **TC-PAN-04** | Access Template Dokumen tab | 1\. Click 'Template Dokumen' tab2. Verify all 8 templates are present | The following templates visible: Surat Tanda Terima Barang, BA Instalasi, BA Uji Fungsi, BA Pelatihan Operasional, BA Update ASPAK, BASTO Dinkes Kab Kota, BAST Pemindahtanganan BMN, BA Penyelesaian Keluhan. | Facility Admin | **Critical** | **Pending** |
| **TC-PAN-05** | Download a document template | 1\. Click 'Download' on 'BA Uji Fungsi' template card | File downloads successfully to device. File is a valid PDF or DOCX (not corrupted). Filename matches template name. | Facility Admin | **High** | **Pending** |
| **TC-PAN-06** | View a document template inline | 1\. Click 'View' on 'Surat Tanda Terima Barang' template card | Document opens in browser preview or new tab. Content is readable and not blank. | Facility Admin | **Medium** | **Pending** |
| **TC-PAN-07** | Dinas Kesehatan cannot manage (upload) templates | 1\. Login as Dinas Kesehatan (UAT-DK-001)2. Navigate to Panduan → Template Dokumen | View and Download buttons are present. No 'Upload' or management controls are visible. RBAC enforced. | Dinas Kesehatan | **High** | **Pending** |

## **8.3 Module: Distribusi (Distribution Tracking)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| -------------- | ----------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------- | ------------ | ----------- |
| **TC-DIST-01** | View distribution list (Facility Admin scope) | 1\. Login as Facility Admin (UAT-FA-001)2. Navigate to Distribusi | Only distributions for PSKMS-UAT-001 are displayed. Columns: No, Product, Lokasi, Resi, Pengiriman date, Status. Pagination and Filter controls visible. | Facility Admin | **Critical** | **Pending** |
| **TC-DIST-02** | Filter distributions by status | 1\. Click Filter button2. Select status 'On Delivery'3. Apply filter | List updates to show only On Delivery shipments. Other status rows are hidden. Refresh clears filter. | Facility Admin | **Medium** | **Pending** |
| **TC-DIST-03** | View Distribution Detail — Informasi Pengiriman | 1\. Click ⋮ on a distribution row2. Select Detail3. View 'Informasi Pengiriman' tab | Tab shows: product name, serial(s), resi number, dispatch date, carrier. Read-only. Sidebar steps visible (Informasi Pengiriman highlighted). | Facility Admin | **High** | **Pending** |
| **TC-DIST-04** | View Distribution Detail — Informasi Penerima | 1\. In Detail Distribusi, click 'Informasi Penerima' tab | Form fields shown: Nama, Jabatan, Nomor Telepon, Email, Tanggal Pengiriman, Tanggal Terima, Catatan. Editable by Facility Admin. | Facility Admin | **High** | **Pending** |
| **TC-DIST-05** | Confirm receipt — Tanda Terima | 1\. Navigate to Tanda Terima tab in Detail Distribusi2. Enter: Receipt Date, Nama, Jabatan, Nomor Telepon, Email, Catatan3. Upload a test PDF (< 5MB) as Receipt File4. Click 'Selesai' | Distribution status changes to 'Selesai'. Receipt date, name, and file URL saved. Equipment items status updated to DELIVERED. In-app notification sent to Platform Admin. | Facility Admin | **Critical** | **Pending** |
| **TC-DIST-06** | File upload validation — size limit | 1\. In Tanda Terima, attempt to upload a file larger than 5MB | System displays error message: file exceeds 5MB limit. Upload is rejected. Form remains open. | Facility Admin | **High** | **Pending** |
| **TC-DIST-07** | Platform Admin views all facility distributions | 1\. Login as Platform Admin (UAT-ADMIN-001)2. Navigate to Distribusi | Distributions from ALL facilities are visible (not scoped to one facility). Count matches total seeded distributions. | Platform Admin | **Critical** | **Pending** |
| **TC-DIST-08** | Dinas Kesehatan views regional distributions | 1\. Login as Dinas Kesehatan (UAT-DK-001)2. Navigate to Distribusi | Only distributions to facilities within JAWA BARAT region are visible. Facilities in DKI Jakarta or Sulawesi Selatan not shown. | Dinas Kesehatan | **Critical** | **Pending** |
| **TC-DIST-09** | Tracking tab shows logistics timeline | 1\. Open Detail Distribusi for an On Delivery shipment2. Click 'Tracking' tab | Timeline view shown with status milestones and timestamps. At minimum: Dispatched milestone present. Latest status reflected. | Facility Admin | **Medium** | **Pending** |

## **8.4 Module: Uji Fungsi (Functional Testing)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------- | --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- | ------------ | ----------- |
| **TC-UFT-01** | View Uji Fungsi detail — Informasi Uji Fungsi | 1\. Login as Facility Admin2. Navigate to Uji Fungsi dan Pelatihan → Uji Fungsi3. Click on a device record | Informasi Uji Fungsi tab displays: Nama Alat, Serial Number, Fasilitas Kesehatan, Kode Fasilitas, Alamat, Target Tanggal Instalasi, Target Tanggal Uji Fungsi, Catatan. All fields read-only. | Facility Admin | **High** | **Pending** |
| **TC-UFT-02** | Field Engineer logs installation result (Lulus) | 1\. Login as Field Engineer (UAT-ENG-001)2. Open Uji Fungsi for assigned device3. Click 'Hasil Instalasi' tab4. Enter actual installation date, select 'Lulus', upload BA Instalasi PDF5. Click 'Selanjutnya' | Hasil Instalasi saved. Equipment status updated to INSTALLATION. Uploaded BA Instalasi accessible via download link. | Field Engineer | **Critical** | **Pending** |
| **TC-UFT-03** | Field Engineer logs Uji Fungsi result (Lulus) | 1\. In Hasil Uji Fungsi tab2. Enter actual test date3. Select 'Lulus'4. Upload BA Uji Fungsi document5. Click 'Selanjutnya' | Status badge shows 'Lulus' (green). Document downloadable with auto-generated filename (e.g., PSKMS-UAT-001_20260106_uji-fungsi-hasil-berita-acara.doc). Equipment status → FUNCTIONAL_TEST. | Field Engineer | **Critical** | **Pending** |
| **TC-UFT-04** | Uji Fungsi result Gagal — equipment stays in INSTALLATION | 1\. Log Hasil Uji Fungsi with result 'Gagal'2. Check equipment status | Status badge shows 'Gagal' (red). Equipment status does NOT advance to FUNCTIONAL_TEST. Facility Admin notified. | Field Engineer | **High** | **Pending** |
| **TC-UFT-05** | Platform Admin Verifikasi step | 1\. Login as Platform Admin2. Open a completed Uji Fungsi with Lulus result3. Navigate to 'Verifikasi' tab4. Complete verification | Verification recorded with verified_by and verified_at. Record is locked for further edits. Equipment status advances. | Platform Admin | **High** | **Pending** |
| **TC-UFT-06** | Facility Admin cannot log test results (RBAC) | 1\. Login as Facility Admin2. Open Uji Fungsi record3. Click 'Hasil Instalasi' tab | Form fields are read-only or tab is not accessible. No Save/Submit button visible. RBAC enforced per PRD Section H. | Facility Admin | **Critical** | **Pending** |

## **8.5 Module: Pelatihan (Operational Training)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------- | ------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- | ------------ | ----------- |
| **TC-PLT-01** | View Pelatihan dashboard KPI cards | 1\. Login as Platform Admin2. Navigate to Pelatihan | Four KPI cards displayed: Total Pelatihan, Terjadwal, Lulus Pelatihan, Gagal Pelatihan. Counts match seed data. | Platform Admin | **High** | **Pending** |
| **TC-PLT-02** | View Pelatihan list table | 1\. View Daftar Pelatihan table | Table shows: Alat + serial, Fasilitas, Lokasi (Kab, Provinsi), Jadwal Pelatihan, Trainer, Status badge. Filter and Refresh controls present. | Platform Admin | **High** | **Pending** |
| **TC-PLT-03** | Log training outcome — Lulus | 1\. Open a Pelatihan record with status 'Terjadwal'2. Navigate to 'Hasil' tab3. Enter actual training date4. Upload training document (BA Pelatihan Operasional)5. Select status 'Lulus'6. Save | Status updated to 'Lulus'. Document stored. Equipment training status updated. Platform Admin can proceed to Verifikasi. | Field Engineer | **Critical** | **Pending** |
| **TC-PLT-04** | Log training outcome — Gagal triggers re-scheduling | 1\. Log training result as 'Gagal'2. Observe system behavior | Status shows 'Gagal'. Facility Admin notified. Training can be rescheduled (new Pelatihan record or status reset to Menunggu Jadwal per business rule). | Field Engineer | **High** | **Pending** |
| **TC-PLT-05** | Pelatihan status 'Belum dilaksanakan' shown correctly | 1\. Open Detail Pelatihan for a session not yet conducted2. View 'Hasil' tab | Status badge shows 'Belum dilaksanakan' (grey). Tanggal Pelatihan field shows 'Belum ada data pelatihan aktual'. No Dokumen Pelatihan link. | Facility Admin | **Medium** | **Pending** |
| **TC-PLT-06** | Facility Admin scope — sees only own facility training | 1\. Login as Facility Admin (UAT-FA-001)2. Navigate to Pelatihan | Only training records for PSKMS-UAT-001 are visible. Records from other facilities not shown. | Facility Admin | **Critical** | **Pending** |

## **8.6 Module: Serah Terima (Formal Handover)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------ | --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------- | ------------ | ----------- |
| **TC-ST-01** | View Serah Terima — Status Serah Terima tab | 1\. Login as Facility Admin2. Navigate to Serah Terima3. Click on a completed record | Status Serah Terima tab shows: Nama Alat, Serial Number, Kode Fasilitas, Fasilitas Kesehatan, Alamat, Status badge (Selesai — green). BASTO and BA ASPAK downloadable links present. | Facility Admin | **High** | **Pending** |
| **TC-ST-02** | Download BASTO document | 1\. In Status Serah Terima, click 'basto.pdf' download link | PDF downloads successfully. Content is readable and corresponds to the correct device and facility. | Facility Admin | **Critical** | **Pending** |
| **TC-ST-03** | Download Berita Acara ASPAK | 1\. Click 'aspak.pdf' download link | PDF downloads successfully. ASPAK document contains correct device and facility information. | Facility Admin | **Critical** | **Pending** |
| **TC-ST-04** | Platform Admin completes Serah Terima — uploads all documents | 1\. Login as Platform Admin2. Open a Pending Serah Terima record3. Upload STTB, BASTO, and BA ASPAK files4. Click 'Selesai' | Handover status → SELESAI. Equipment status → ACTIVE. equipment.aspak_registered = true. Documents stored and downloadable. Dinas Kesehatan in-app notification dispatched. | Platform Admin | **Critical** | **Pending** |
| **TC-ST-05** | Equipment cannot be ACTIVE without Serah Terima | 1\. Verify in staging: attempt to manually set equipment status to ACTIVE via API without completed handover | System rejects status change. Equipment remains in HANDOVER state. Error response returned. | Platform Admin | **Critical** | **Pending** |
| **TC-ST-06** | Dinas Kesehatan can view handover status for their region | 1\. Login as Dinas Kesehatan (UAT-DK-001)2. Navigate to Serah Terima | Handover records for JAWA BARAT facilities are visible. Records from other regions not accessible. | Dinas Kesehatan | **High** | **Pending** |
| **TC-ST-07** | Kemenkes views national handover completion rate | 1\. Login as Kemenkes (UAT-KMK-001)2. Navigate to Serah Terima or Reports | National view: all handover records accessible. Completion rate (Selesai / Total) calculable from displayed data. | Kemenkes | **High** | **Pending** |

## **8.7 Module: Laporan Kendala (Fault Reporting)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------ | -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------- | ------------ | ----------- |
| **TC-LK-01** | View Laporan Kendala dashboard KPI cards | 1\. Login as Facility Admin (UAT-FA-001)2. Navigate to Laporan Kendala | Four KPI cards visible: Total Tiket, Pending, On Progress, Closed. Counts match facility's seeded tickets (subset of total). Cards update in real time. | Facility Admin | **High** | **Pending** |
| **TC-LK-02** | Create new fault ticket — hardware fault | 1\. Click '+ Buat Laporan'2. In modal: select device 'Neonatal Straight Blade Laryngoscopes (TESTING-123456)', select 'Kerusakan Hardware'3. Enter description 'Hardware rusak. Layar tidak menyala.'4. Enter Nama Admin 'Santi', Nomor Telepon '08123456789'5. Upload evidence file (PDF < 5MB)6. Click 'Selesai' | Ticket created with unique ticket_number (e.g., #20260419). Status = Pending. Appears in Daftar Laporan Kendala. Platform Admin receives in-app notification. SLA deadline = now + 24 hours. | Facility Admin | **Critical** | **Pending** |
| **TC-LK-03** | SLA timer visible in admin view | 1\. Login as Platform Admin2. Navigate to Laporan Kendala3. View the newly created ticket | Ticket shows SLA deadline timestamp. Ticket highlighted or flagged if deadline is within 2 hours. | Platform Admin | **High** | **Pending** |
| **TC-LK-04** | Platform Admin assigns follow-up action — Service | 1\. Login as Platform Admin2. Open Pending ticket3. Select 'Tindak Lanjut: Service'4. Enter follow-up note 'Alat perlu diservice langsung di lokasi'5. Save | Ticket status → On Progress. responded_at timestamp set. Follow-up badge 'Service' displayed in table. Facility Admin receives in-app notification. Downtime record automatically created for the device. | Platform Admin | **Critical** | **Pending** |
| **TC-LK-05** | Downtime record created automatically after follow-up assigned | 1\. After TC-LK-04, navigate to Monitoring Downtime | New downtime record visible with: record_code, device name, serial, facility, created_at, follow_up action, follow_up note, status = On Progress. trigger_type = MANUAL. | Platform Admin | **Critical** | **Pending** |
| **TC-LK-06** | Messaging — Histori Tanggapan | 1\. In ticket Detail, click 'Lihat Histori Tanggapan'2. Facility Admin types a message: 'Apakah teknisi bisa datang Senin?'3. Send message4. Switch to Platform Admin session5. Open same ticket messaging thread6. Reply: 'Iya, Senin pukul 09:00 WIB' | Messages appear in chronological order with sender name, role, and timestamp. Message thread updated in real time for both parties without page refresh. | Facility Admin, Platform Admin | **High** | **Pending** |
| **TC-LK-07** | Ticket closure — requires BA Penyelesaian Keluhan | 1\. Login as Platform Admin2. Open On Progress ticket3. Attempt to click 'Selesai' WITHOUT uploading BA Penyelesaian Keluhan | 'Selesai' button is disabled or system displays validation error: 'BA Penyelesaian Keluhan harus diunggah sebelum menutup tiket.' | Platform Admin | **Critical** | **Pending** |
| **TC-LK-08** | Ticket closure — with BA Penyelesaian Keluhan | 1\. Upload BA Penyelesaian Keluhan PDF into ticket2. Click 'Selesai' | Ticket status → Selesai. resolved_at timestamp set. Downtime record closed (status → RESOLVED, resolved_hours calculated). Equipment status → ACTIVE. Facility Admin notified. | Platform Admin | **Critical** | **Pending** |
| **TC-LK-09** | SLA auto-breach — Downtime auto-created after 24 hours | 1\. Simulate: set a Pending ticket's sla_deadline to 1 minute in the past2. Wait for the SLA background job to run (or trigger manually in staging)3. Check Monitoring Downtime | New Downtime record created automatically with trigger_type = AUTO_SLA. Platform Admin receives escalation notification. Ticket flagged in admin view. | Platform Admin (observe) | **Critical** | **Pending** |
| **TC-LK-10** | Facility Admin cannot see tickets from other facilities | 1\. Login as Facility Admin (UAT-FA-002 — different facility)2. Navigate to Laporan Kendala | Only tickets created by PSKMS-3T-001 are visible. Tickets from PSKMS-UAT-001 (UAT-FA-001's facility) are NOT accessible. | Facility Admin | **Critical** | **Pending** |

## **8.8 Module: Monitoring Downtime**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------ | ---------------------------------------------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------- | ------------ | ----------- |
| **TC-DT-01** | View Monitoring Downtime list | 1\. Login as Facility Admin2. Navigate to Monitoring Downtime | List shows all downtime records for own facility. Columns: Record Code, Device Name, Serial, Problem, Follow Up, Status, Created At. | Facility Admin | **High** | **Pending** |
| **TC-DT-02** | View Downtime Detail — all fields present | 1\. Click on a downtime record | Detail view shows: Informasi Monitoring Downtime section (Product Code, Serial Number, Created At, Follow Up, Follow Up Note), Detail Masalah (Problem type, description), Resolve Date, Resolved Time, Status badge (On Progress / Resolved). | Facility Admin | **High** | **Pending** |
| **TC-DT-03** | Resolved downtime shows correct resolved_hours | 1\. Open a RESOLVED downtime record (pre-seeded)2. Check Resolved Time field | Resolved Time field shows a numeric value in hours (e.g., '36.5'). Value correctly represents time between created_at and the resolved timestamp. | Platform Admin | **High** | **Pending** |
| **TC-DT-04** | Platform Admin views downtime across all facilities | 1\. Login as Platform Admin2. Navigate to Monitoring Downtime | Downtime records from all facilities are visible. Can filter by facility, status, or date range. | Platform Admin | **High** | **Pending** |
| **TC-DT-05** | Dinas Kesehatan views regional downtime | 1\. Login as Dinas Kesehatan2. Navigate to Monitoring Downtime | Only downtime from JAWA BARAT facilities visible. Regional scope enforced by RLS. | Dinas Kesehatan | **High** | **Pending** |

## **8.9 Module: Preventive Maintenance**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------ | ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- | ------------ | ----------- |
| **TC-PM-01** | View PM list for own facility | 1\. Login as Facility Admin (UAT-FA-001)2. Navigate to Preventive Maintenance | PM schedules for PSKMS-UAT-001 devices shown. Table includes: Serial Number, Product Name, Due Date, Jenis Maintenance, Kode Fasilitas, Status. | Facility Admin | **High** | **Pending** |
| **TC-PM-02** | View PM Detail — all fields present | 1\. Click on a PM record with status 'Belum Selesai' | Detail view shows: Nama Produk, Kode Produk, Serial Number, Jenis Maintenance (e.g., Overhaul), Fasilitas Kesehatan, Kode Fasilitas, Alamat, Tanggal Dibuat, Due Date, Tanggal Aktual (blank), Counter, Status badge, Provinsi, Kota, Kecamatan. 'Checklist' button visible. | Facility Admin | **High** | **Pending** |
| **TC-PM-03** | Complete PM — Checklist flow | 1\. Click 'Checklist' button2. In modal: enter Tanggal Pelaksanaan (e.g., 15 Jan 2026)3. Upload Dokumen Bukti PDF4. Click 'Simpan' | Toast 'Unggahan Berhasil: \[filename\] berhasil diunggah'. PM status → Selesai. Document listed with download icon. equipment.last_maintenance_at updated. Toast: 'Checklist berhasil diselesaikan. Preventive maintenance telah ditandai sebagai selesai.' | Facility Admin | **Critical** | **Pending** |
| **TC-PM-04** | Next PM auto-generated after completion | 1\. After TC-PM-03, refresh Preventive Maintenance list | A NEW PM record appears for the same device with: counter = previous + 1, due_date = completion date + maintenance_interval (e.g., +180 days), status = Belum Selesai. | Facility Admin | **Critical** | **Pending** |
| **TC-PM-05** | PM due-soon notification (14 days before) | 1\. Check pre-seeded PM records with due_date = today + 14 days2. Verify in-app notification bell | Bell shows unread notification: 'Preventive Maintenance Jatuh Tempo' for the device. Clicking notification navigates to the PM record. | Facility Admin | **High** | **Pending** |
| **TC-PM-06** | Proof document download after completion | 1\. Open a Selesai PM record2. Click download icon on Dokumen Bukti | File downloads successfully. Filename matches uploaded file. Not corrupted. | Facility Admin | **High** | **Pending** |
| **TC-PM-07** | Overdue PM highlighted in list | 1\. View PM records with due_date in the past and status Belum Selesai | Overdue records are visually differentiated (e.g., red due date text or overdue badge). Sort by due_date ascending places these at the top. | Platform Admin | **Medium** | **Pending** |
| **TC-PM-08** | Platform Admin sees PM across all facilities | 1\. Login as Platform Admin2. Navigate to Preventive Maintenance | PM schedules from all registered facilities visible. Can filter by facility, status, or due date. | Platform Admin | **High** | **Pending** |

## **8.10 Cross-Cutting: Role-Based Access Control (RBAC)**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| -------------- | --------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | --------------- | ------------ | ----------- |
| **TC-RBAC-01** | Facility Admin cannot access other facility data via URL manipulation | 1\. Login as Facility Admin (UAT-FA-001, facility PSKMS-UAT-001)2. Manually type URL of a distribution belonging to PSKMS-UAT-002 (e.g., /facility/distribusi/\[uuid-of-other-facility\]) | System returns 403 Forbidden or redirects to the user's own facility dashboard. Other facility's data is NOT displayed. | Facility Admin | **Critical** | **Pending** |
| **TC-RBAC-02** | Field Engineer cannot create distributions | 1\. Login as Field Engineer2. Navigate to Distribusi3. Look for 'Create Distribution' or similar action | No create/add distribution action is available in the UI. If attempted via direct API call, returns 403. | Field Engineer | **Critical** | **Pending** |
| **TC-RBAC-03** | Dinas Kesehatan cannot create fault tickets | 1\. Login as Dinas Kesehatan2. Navigate to Laporan Kendala | '+ Buat Laporan' button is NOT visible or is disabled. RBAC enforced at UI and API level. | Dinas Kesehatan | **Critical** | **Pending** |
| **TC-RBAC-04** | Kemenkes access is read-only across all modules | 1\. Login as Kemenkes (UAT-KMK-001)2. Navigate through all accessible modules | No create, edit, upload, or delete actions visible. All data is displayed in read-only view. National scope: data from all regions visible. | Kemenkes | **Critical** | **Pending** |
| **TC-RBAC-05** | Facility Admin cannot complete Serah Terima | 1\. Login as Facility Admin2. Navigate to Serah Terima3. Open a Pending handover record | Upload and 'Selesai' controls are not visible or not interactive. View-only access confirmed. | Facility Admin | **Critical** | **Pending** |
| **TC-RBAC-06** | Platform Admin has full system access | 1\. Login as Platform Admin (UAT-ADMIN-001)2. Navigate through all modules | All modules are accessible. Create, edit, assign, upload, and manage controls are available where applicable. User Management module accessible. | Platform Admin | **Critical** | **Pending** |

## **8.10b Reporting & Dashboard Correctness**

| **Test Case ID** | **Test Scenario** | **Steps** | **Expected Outcome** | **Role** | **Priority** | **Status** |
|---|---|---|---|---|---|---|
| **TC-RPT-01** | Dinas Kesehatan dashboard KPIs scoped to region | 1. Login as Dinas Kesehatan2. View dashboard KPIs | KPI values reflect only facilities in the user's region; totals match filtered data. | Dinas Kesehatan | **High** | **Pending** |
| **TC-RPT-02** | ASPAK export correctness | 1. Login as Platform Admin/Dinas Kesehatan/Kemenkes2. Export ASPAK CSV for scope | CSV downloads; columns/values match selected facility/region scope; no out-of-scope rows. | Platform Admin | **Critical** | **Pending** |

## **8.10c Equipment, File, Notification & Dashboard Tests**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
|---|---|---|---|---|---|---|
| **TC-EQ-01** | Bulk import equipment CSV/Excel | 1. Login as Platform Admin2. Upload valid template with duplicates/errors3. Preview and import | Schema validated; duplicates flagged; valid rows imported; error report downloadable. | Platform Admin | **High** | **Pending** |
| **TC-EQ-02** | Generate and scan equipment QR | 1. Generate QR for equipment2. Scan/open QR URL as authorized user | QR resolves to correct equipment detail; unauthorized/out-of-scope access denied. | Platform Admin | **Medium** | **Pending** |
| **TC-EQ-03** | Equipment status transition validation | 1. Attempt valid transition (ACTIVE->UNDER_MAINTENANCE)2. Attempt invalid transition | Valid transition succeeds with reason/audit; invalid transition rejected with error. | Platform Admin | **Critical** | **Pending** |
| **TC-FILE-01** | Private file upload and signed URL access | 1. Upload allowed file2. Access returned URL3. Attempt unauthorized/out-of-scope access | File stored in private bucket; signed URL works for authorized scope; unauthorized access denied. | Facility Admin | **Critical** | **Pending** |
| **TC-NOT-01** | Notification fan-out and read state | 1. Trigger ticket/PM event2. Check recipient bell/notifications3. Mark read | Only scoped recipients receive notification; bell count updates; read state persists. | Platform Admin/Facility Admin | **High** | **Pending** |
| **TC-DASH-01** | Role-scoped dashboard KPIs | 1. Login as Facility Admin/Dinas/Kemenkes2. Compare dashboard KPIs to scoped data | KPI values match only in-scope data; no cross-scope leakage. | All scoped roles | **High** | **Pending** |

## **8.11 Cross-Cutting: Audit Log & Activity Trail**

| **Test Case ID** | **Test Scenario** | **Steps** | **Expected Outcome** | **Role** | **Priority** | **Status** |
| ----------------- | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- | ------------ | ---------- |
| **TC-AUD-01** | Critical mutation creates immutable audit log entry | 1. Login as Platform Admin2. Update an equipment record (e.g., status/note)3. Open Audit Log Viewer and filter by entity/table and record ID | A new audit entry exists with correct user, role, timestamp, action, table_name, record_id, and before/after values. | Platform Admin | **Critical** | **Pending** |
| **TC-AUD-02** | Audit log is read-only | 1. Login as Platform Admin2. Attempt to edit/delete an audit log entry via UI/API (if exposed) | No edit/delete controls are available; API returns 403/405 or denies mutation. Audit record remains unchanged. | Platform Admin | **Critical** | **Pending** |
| **TC-AUD-03** | RBAC restricts audit log access | 1. Login as Facility Admin2. Attempt to access Audit Log Viewer URL/API | Access denied (403/redirect) or not visible in navigation. Facility Admin cannot view global audit logs. | Facility Admin | **Critical** | **Pending** |
| **TC-AUD-04** | Audit log filter and export | 1. Login as Platform Admin/Kemenkes2. Filter by date range, user, and action3. Export CSV/PDF | Results match filters; export file downloads and contains expected audit columns. | Platform Admin / Kemenkes | **High** | **Pending** |
| **TC-AUD-05** | Dinas Kesehatan cannot access Audit Log | 1. Login as Dinas Kesehatan2. Attempt to open Audit Log Viewer URL/API | Access denied/not visible. No direct audit log access. | Dinas Kesehatan | **Critical** | **Pending** |

## **8.12 Non-Functional & Performance Tests**

| **TC-ID** | **Test Case** | **Test Steps** | **Expected Result** | **Role** | **Priority** | **Status** |
| ------------- | ----------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- | ------------ | ----------- |
| **TC-NFR-01** | Page load performance — dashboard | 1\. On Chrome desktop, navigate to any module's main list page2. Measure with Chrome DevTools Network tab (Fast 4G throttle) | Page is fully interactive in < 2 seconds. No layout shift after initial load. | Any Role | **High** | **Pending** |
| **TC-NFR-02** | Mobile responsiveness — Android Chrome | 1\. Open ihss-staging.ihss.example.org on Android phone (Chrome)2. Navigate through Distribusi, Laporan Kendala, and PM module | All pages render correctly without horizontal scroll. Tables are readable. Forms are usable. Buttons are tappable (min 44px touch target). No element overlaps. | Facility Admin | **High** | **Pending** |
| **TC-NFR-03** | Offline form submission — Laporan Kendala | 1\. Load Laporan Kendala page while online2. Turn off device network connection (airplane mode)3. Fill in Buat Laporan form4. Submit5. Reconnect to network | Form submission is queued locally by Service Worker. Toast: 'Sedang offline — laporan akan dikirim saat terhubung kembali'. On reconnect, submission completes automatically. Ticket appears in list. | Facility Admin | **High** | **Pending** |
| **TC-NFR-04** | Offline form submission — PM Checklist | 1\. Load PM Checklist page while online2. Go offline3. Complete checklist form and upload document4. Reconnect | PM completion queued; synced on reconnect; status updates correctly. | Facility Admin | **High** | **Pending** |
| **TC-NFR-05** | File upload size validation — 5MB limit | 1\. Attempt to upload a 6MB PDF in any file upload field | System rejects the file immediately with a clear error message before the upload begins. Form remains usable. | Any Role | **High** | **Pending** |
| **TC-NFR-06** | Notification bell — real-time badge count | 1\. Login as Facility Admin2. In a separate session, Platform Admin assigns follow-up to Facility Admin's ticket3. Observe notification bell on Facility Admin session without page refresh | Bell badge count increments in real time (WebSocket push). No manual refresh required. | Facility Admin | **Medium** | **Pending** |
| **TC-NFR-07** | Concurrent user session isolation | 1\. Login as UAT-FA-001 in Browser A and UAT-FA-002 in Browser B2. In Browser A, create a new fault ticket3. Observe Browser B | Browser B does NOT see UAT-FA-001's new ticket in its Laporan Kendala list. Data isolation confirmed. | Facility Admin | **Critical** | **Pending** |

# **9\. UAT Execution Schedule**

| **Day / Phase** | **Activity** | **Participants** | **Modules Covered** |
| ------------------------------- | --------------------------------------------------------------------------------- | ---------------------------------------------- | ----------------------------------------- |
| Day 1 — Onboarding | Environment setup, credential distribution, platform walkthrough (demo), Q&A | All UAT participants, Project Manager, QA | Overview, Panduan, Authentication |
| Day 2 — Distribution & Handover | Execute TC-AUTH, TC-PAN, TC-DIST, TC-ST test cases | Facility Admins, Platform Admin, Dinas Kesehatan | Panduan, Distribusi, Serah Terima |
| Day 3 — Commissioning | Execute TC-UFT, TC-PLT test cases | Field Engineers, Platform Admin, Facility Admins | Uji Fungsi, Pelatihan |
| Day 4 — Fault Management | Execute TC-LK, TC-DT test cases; simulate SLA breach | Facility Admins, Platform Admin | Laporan Kendala, Monitoring Downtime |
| Day 5 — Maintenance, RBAC & Audit Log | Execute TC-PM, TC-RBAC, TC-AUD test cases | All roles | Preventive Maintenance, RBAC, Audit Log cross-checks |
| Day 6 — Non-Functional | Execute TC-NFR tests; mobile devices; offline simulation | Facility Admins (mobile), QA | NFR, PWA, Performance |
| Day 7 — Defect Fixes | Developer addresses Critical/High defects found in Days 1–6; re-testing by QA | Developer, QA | Re-test failed TCs |
| Day 8 — Re-test & Sign-Off | Re-test all previously failed cases; stakeholder review; formal sign-off session | All UAT participants, Kemenkes UAT Coordinator | All modules |

# **10\. Defect Log Template**

All defects discovered during UAT are recorded in the following format and maintained in the shared UAT Defect Log spreadsheet (provided separately by IHSS Contributors).

| **Field** | **Description** |
| ------------------ | --------------------------------------------------------------- |
| Defect ID | Auto-incremented, e.g., DEF-001, DEF-002 |
| TC Reference | Test Case ID that discovered the defect, e.g., TC-LK-07 |
| Title | One-line summary of the defect |
| Severity | Critical / High / Medium / Low (per Section 7) |
| Module | Platform module affected, e.g., Laporan Kendala |
| Description | Detailed description of what was observed vs. what was expected |
| Steps to Reproduce | Numbered steps to consistently reproduce the defect |
| Screenshot/Video | File attachment link (uploaded to shared UAT folder) |
| Environment | Browser, device, OS, and network condition during discovery |
| Reported By | Name and role of UAT participant who found the defect |
| Date Reported | Date defect was logged |
| Assigned To | Developer assigned to fix |
| Fix Version | Build/version where fix was applied |
| Re-test Date | Date QA re-tested after fix |
| Re-test Result | Pass / Fail / Partially Fixed |
| Status | Open / In Progress / Fixed / Closed / Deferred |

# **11\. Formal Sign-Off Framework**

Upon successful completion of UAT (exit criteria met per Section 5.2), formal acceptance signatures are required from the following authorities. This document, together with the completed Defect Log and Test Execution Report, constitutes the official UAT completion package submitted to Kemenkes.

| **Sign-Off Party** | **Name** | **Title / Institution** | **Scope of Acceptance** | **Signature** | **Date** |
| ------------------------ | -------------------- | -------------------------------------------------- | ---------------------------------------------------- | -------------------- | ------------------------ |
| Kemenkes UAT Coordinator | \_**\_**\_**\_**\___ | Direktorat Tata Kelola Alat Kesehatan, Kemenkes RI | National platform acceptance — all modules and roles | \_**\_**\_**\_**\___ | \_**\__ / \_**\__ / 2026 |
| Dinas Kesehatan Rep. (1) | \_**\_**\_**\_**\___ | Dinas Kesehatan Provinsi Jawa Barat | Regional acceptance — Jawa Barat scope | \_**\_**\_**\_**\___ | \_**\__ / \_**\__ / 2026 |
| Dinas Kesehatan Rep. (2) | \_**\_**\_**\_**\___ | Dinas Kesehatan Provinsi \[TBD\] | Regional acceptance — \[Province\] scope | \_**\_**\_**\_**\___ | \_**\__ / \_**\__ / 2026 |
| Facility Representative | \_**\_**\_**\_**\___ | Kepala Puskesmas / RSUD \[TBD\] | Facility-level acceptance — Facility Admin workflow | \_**\_**\_**\_**\___ | \_**\__ / \_**\__ / 2026 |
| IHSS Contributors PM | \_**\_**\_**\_**\___ | Product Manager, IHSS Contributors | Platform delivery confirmation | \_**\_**\_**\_**\___ | \_**\__ / \_**\__ / 2026 |
| IHSS Contributors QA | \_**\_**\_**\_**\___ | QA Lead, IHSS Contributors | Test execution completeness certification | \_**\_**\_**\_**\___ | \_**\__ / \_**\__ / 2026 |

By signing above, the designated representatives confirm that the IHSS platform has been tested against the scenarios defined in this UAT Plan, that all Critical exit criteria have been met, and that the platform is approved for production deployment and national rollout under the Indonesia Health Systems Strengthening (IHSS) program.

**End of UAT Plan — IHSS Platform**
