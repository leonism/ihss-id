# IHSS UI/UX Design System

> **Canonical source for:** UX principles, accessibility, PWA/offline UX behavior, and UX QA. Defers to `docs/DESIGN.md` for tokens, components, visual specs, and implementation code patterns; defers to `docs/PRD.md` for module requirements.

## Table of Contents

- [1. Purpose & Scope](#1-purpose-scope)
- [2. Design Principles](#2-design-principles)
- [3. Role-Based UX Behavior](#3-role-based-ux-behavior)
- [4. UX Patterns](#4-ux-patterns)
- [5. Accessibility Standards](#5-accessibility-standards)
- [6. PWA & Offline UX](#6-pwa-offline-ux)
- [7. UX QA Checklist](#7-ux-qa-checklist)
- [8. Mandatory UI States](#8-mandatory-ui-states)
- [9. Form Behaviour and Validation](#9-form-behaviour-and-validation)
- [10. File Upload UX](#10-file-upload-ux)
- [11. Accessibility and Localisation Contracts](#11-accessibility-and-localisation-contracts)
- [12. Form Inventory](#12-form-inventory)
- [Canonical References](#canonical-references)

# 1. Purpose & Scope

This document defines UX behavior for the IHSS platform: how the product should feel and behave across roles, devices, connectivity states, and locales.

| Attribute | Detail |
|---|---|
| Design stack | Nuxt.js (latest, Vue 3, Nitro), Tailwind CSS v4, shadcn-vue, Lucide Vue |
| Primary target | Android Chrome, 375–414px first; desktop enhanced |
| Locales | Bahasa Indonesia (`id`, default) and English (`en`) |
| Theme | Light default, optional dark mode; respect system preference; persist user choice |
| Canonical visual/component spec | [`DESIGN.md`](DESIGN.md) |

# 2. Design Principles

| Principle | Statement | Practical implication |
|---|---|---|
| 01 · Clarity First | Purpose understood quickly | Clear titles, status badges with text+color, plain language, bilingual UI. |
| 02 · Offline Resilient | Degrade gracefully with no connectivity | Queue critical forms locally; show pending sync state clearly. |
| 03 · Mobile-First | Design for small Android screens first | Card/list reflow, 44×44px touch targets, bottom nav on mobile. |
| 04 · Role-Appropriate Density | Show what each role needs | RBAC drives data and UI complexity; hide unauthorized actions. |
| 05 · Trustworthy & Official | Government-grade credibility | Conservative visual tone, no dark patterns, specific validation messages. |

# 3. Role-Based UX Behavior

| Role | UX scope | Key behavior |
|---|---|---|
| Facility Admin | Single facility, task-focused | Create fault reports, confirm receipt, complete PM checklist; no global audit log. |
| Field Engineer | Assigned facilities/tasks | Log Uji Fungsi/Pelatihan/PM results; no ticket assignment/admin config. |
| Platform Admin | All facilities, high density | Full operational control, user management, Audit Log viewer/export. |
| Dinas Kesehatan | Regional read-only | Regional dashboards/lists; no create/edit actions. |
| Kemenkes | National read-only | National KPIs/exports; Audit Log read-only for governance. |

> RBAC is enforced at API and Supabase RLS layers; UI must also hide unauthorized actions. See `PRD.md` and `DESIGN.md`.

# 4. UX Patterns

## 4.1 Loading, Empty, Error

| Pattern | Behavior |
|---|---|
| Loading | Use skeletons matching final layout; avoid layout shift. |
| Empty | Show icon + localized heading + short explanation + next action when applicable. |
| Error | Inline, specific, localized field errors; actionable recovery for system/network errors. |
| No results vs no data | Different empty-state copy and actions. |

## 4.2 Feedback & Notifications

| Pattern | Behavior |
|---|---|
| Toasts | Non-blocking success/info/warning/error; localized; auto-dismiss except critical errors. Include action when useful (`Retry`, `View`, `Undo`). |
| Undo | Offer only for reversible actions with clear time window; otherwise use confirm dialog before destructive commit. |
| Confirm dialogs | Use AlertDialog for destructive/irreversible actions; clear consequence and explicit confirm label. |
| Notification updates | Unread count refreshes on navigation and after read actions. WebSocket/Realtime push is not implemented; do not imply real-time delivery. |

## 4.3 Forms & Data Entry

- Labels always visible; placeholders are hints, not labels.
- Validate on blur/submit; revalidate on change after first error; preserve input on failures.
- Show inline field errors and actionable form/server error feedback; focus first invalid field.
- Date/number/phone formatting follows active locale; store canonical values.
- File uploads show type/size limits before submission; max 5MB unless specified.

## 4.4 Localization & Theme UX

- Language toggle visible and persistent; switching locale updates UI text and `<html lang>` without losing route context unnecessarily.
- Theme toggle visible and persistent; default light, respect system preference on first load.
- Charts, badges, focus rings, and status colors must remain readable in both themes.

# 5. Accessibility Standards

Target: **WCAG 2.1 AA**.

| Standard | Requirement |
|---|---|
| Contrast | 4.5:1 body text, 3:1 large text/UI components in light and dark themes. |
| Focus | Visible focus ring on all interactive elements; logical tab order; modal focus trap. |
| Keyboard | All interactive controls operable by keyboard. |
| Screen readers | Meaningful `aria-label` for icon buttons; live regions for toasts/dynamic status. |
| Touch targets | Minimum 44×44px. |
| Language | `<html lang>` follows active locale (`id`/`en`). |
| Forms | Visible labels, `aria-describedby` for errors, specific localized messages. |
| Motion | Respect `prefers-reduced-motion`. |
| Color meaning | Never use color alone for status; include text/icon. |

# 6. PWA & Offline UX

Critical offline workflows: **Laporan Kendala creation** and **Preventive Maintenance checklist completion**. PM online completion is implemented in Phase 4D-02; secure local proof/payload queueing is tracked separately under OD-17 until local-storage protection and retention are approved.

| Feature | Offline behavior | Sync behavior |
|---|---|---|
| Fault report form | Usable offline; submission queued locally; clear “queued” toast. | Background sync on reconnect; server ID/status reconciled. |
| PM checklist | Online checklist completion, server-validated proof upload and idempotent completion. Offline queue is pending OD-17 local-storage protection/retention approval. | Status becomes Selesai only after server confirmation; never mark a queued offline record as completed. |
| List pages | Show last cached data with timestamp/stale indicator. | Stale-while-revalidate when online. |
| Auth | Valid local session may open app shell; protected requests require valid server auth on reconnect. | Silent refresh where possible; redirect to login if expired. |

Offline UI indicators: sticky offline banner, stale-data banner and disabled online-only actions with explanation. Queued-item badge/count is shown only when an approved queue is implemented.

# 7. UX QA Checklist

| # | Check |
|---|---|
| 01 | Renders correctly at 375px, 768px, 1280px without horizontal scroll. |
| 02 | All touch targets >= 44×44px on mobile. |
| 03 | Keyboard navigation and visible focus rings work. |
| 04 | Color contrast passes WCAG AA in light and dark themes. |
| 05 | Status uses text/icon, not color alone. |
| 06 | Forms have visible labels, localized specific errors, and preserved input on error. |
| 07 | Empty/loading/error states are present and localized. |
| 08 | Toasts/dialogs are localized and accessible. |
| 09 | Language toggle updates text and `<html lang>`; theme toggle persists and respects system preference. |
| 10 | Offline banner/queued sync/stale-data states behave correctly. |
| 11 | Unauthorized actions are hidden (not only disabled), per RBAC. |

# 8. Mandatory UI States

Every data-bearing screen implements all ten states. A screen is not done until each state has copy in `id` and `en`, a visual treatment, and an accessibility announcement where content changes.

| # | State | Trigger | Required UI | Must not |
|---|---|---|---|---|
| 1 | Loading | First fetch, route change | Skeleton matching final layout; `aria-busy="true"` | Show an empty state before data arrives |
| 2 | Refreshing | Background revalidate with data present | Subtle progress indicator; keep current data | Blank the screen or steal focus |
| 3 | Empty — no data | Request succeeded, dataset genuinely empty | Icon, heading, explanation, primary next action when the role can act | Show "no results" copy when nothing exists |
| 4 | Empty — no results | Filters/search returned nothing | State the filters, offer clear-filters | Imply the dataset is empty |
| 5 | Error | Request failed and retry is meaningful | Plain-language message, request id, Retry button | Show a stack trace or raw database error |
| 6 | Forbidden | `403` or route guard denies | Explain lack of access, link back to an allowed page | Reveal whether the record exists |
| 7 | Offline | Browser reports no connectivity | Sticky banner, disabled online-only actions with reason, cached-data timestamp | Silently fail a submit |
| 8 | Stale | Cached data older than the freshness window | Warning strip with last-updated time and refresh | Present stale numbers as live |
| 9 | Queued / submitting | Offline queue holds an item, or a request is in flight | Per-item status, count badge, retry/cancel where safe, submit disabled | Allow a duplicate submit |
| 10 | Conflict | Server returns `409` | Show server state beside local values, explain the difference, offer reload and reapply | Overwrite the server silently |

Additional required states for specific screens:

| Screen | Extra state |
|---|---|
| Login | Rate-limited (`429`) with countdown; account-locked guidance |
| Dashboard | Partial-data (`DEPENDENCY_UNAVAILABLE`) with the failing panel isolated |
| Export | Queued, processing, ready, failed, expired link |
| Upload | Scanning, rejected (type/size/malware), upload failed |
| Offline queue | Expired item, session-expired item |
| MFA | Enrolment required, invalid code, recovery-code used |

State precedence when several apply: `Forbidden > Error > Conflict > Offline > Stale > Loading > Empty > Ready`.

**Read-only collection applicability:** A screen whose only operation is a server-side GET, such as the provisioning reconciliation viewer, must implement loading, refreshing, empty, error, forbidden, offline and stale states as applicable. Queued/submitting applies only to an actual client mutation or queued operation. Conflict applies only when the screen has a state-changing request with an optimistic concurrency contract. Do not invent mutation controls or synthetic conflict behavior for a read-only screen. Preserve existing records on a failed refresh, identify stale data, and provide an accessible recovery path.

# 9. Form Behaviour and Validation

## 9.1 Validation layers

| Layer | Runs | Owns | Never owns |
|---|---|---|---|
| 1. Input constraints | As the user types | `maxlength`, `inputmode`, `autocomplete`, numeric bounds | Business rules |
| 2. Client Zod | On blur for the touched field; on submit for all | Shape, required, format, cross-field consistency | Authority, uniqueness, lifecycle gates |
| 3. Server Zod | Every request | The same schema plus server-only refinements | Trusting client state |
| 4. Domain rules | In the service | Permission, scope, lifecycle, duplicate, evidence | Presentation |
| 5. Database | In the transaction | Constraints, unique keys, triggers, RLS | Friendly copy |

The client schema and the server schema are the same object from `shared/schemas`; the server adds refinements that need data. A rule that protects data exists in layer 4 or 5, never only in layer 2.

## 9.2 Timing

| Moment | Behaviour |
|---|---|
| Before first submit | Do not show errors for untouched fields |
| On blur | Validate the field the user just left; show one message |
| On change after an error | Revalidate that field immediately; clear the error as soon as it is valid |
| On submit | Validate all; focus the first invalid field; scroll it into view |
| Server field error | Attach to the matching field; keep the value; announce with `aria-live` |
| Server form error | Show above the submit button; keep the form editable |
| Network failure | Keep input; show Retry; do not clear the form |

Messages are specific: "Nomor seri wajib diisi" not "Input tidak valid". No error appears in a toast if it belongs to a field.

## 9.3 Form lifecycle

```text
pristine → dirty → validating → submitting → success
                     ↑            ↓
                   error ←── failed (recoverable)
                                  ↓
                              conflict (reload / reapply)
```

| State | Submit button | Navigation away | Data |
|---|---|---|---|
| Pristine | Enabled | Free | Unchanged |
| Dirty | Enabled | Confirm unsaved changes | Preserved |
| Submitting | Disabled with spinner and label | Blocked | Frozen |
| Failed | Re-enabled | Free | Preserved |
| Conflict | Re-enabled after reload | Free | Server state shown |
| Success | Disabled | Redirect or reset per flow | Server truth replaces local |

## 9.4 Safeguards

| Risk | Control |
|---|---|
| Double submit | Disable on submit; client sends one `Idempotency-Key` per attempt |
| Lost work | `beforeunload` prompt while dirty; autosave drafts only for long forms (fault, PM) |
| Stale overwrite | Send `updated_at`; server rejects mismatch with `409 CONFLICT` |
| Duplicate business key | Server uniqueness plus a clear `DUPLICATE_RECORD` message |
| Retry after timeout | Reuse the idempotency key; never create a second record |
| Destructive action | Confirmation dialog naming the record and consequence |
| Sensitive values | Never prefill passwords; never log payloads |
| Offline submit | Queue with key and owner; replay re-validates |
| Accessibility | Errors linked with `aria-describedby`; focus moves to the first error |
| Locale switch mid-form | Keep values; re-render messages in the new locale |

## 9.5 Field conventions

| Type | Convention |
|---|---|
| Text | Visible label; `maxlength`; trim on submit; reject whitespace-only |
| Email | `type="email"`, `autocomplete="email"`, lowercase on submit |
| Phone | `inputmode="tel"`; accept `+62`, `0`, spaces, dashes; store E.164-ish canonical |
| Date | Locale display; ISO on the wire; no free-text date where a picker is possible |
| Number | `inputmode="numeric"`; no leading zeros; server validates bounds |
| Select | Searchable above 10 options; empty option is "Pilih…" |
| Textarea | Counter when a max exists; resize vertical |
| File | Accept list visible before selection; see section 10 |
| Currency | Not used in v1 |

# 10. File Upload UX

| Rule | Value |
|---|---|
| Allowed types | PDF, JPG, PNG, DOC, DOCX; MP4 only in Guidance |
| Size limit | 5 MB standard; 50 MB for Guidance video |
| Count | One file per evidence slot unless the flow says otherwise |
| Pre-flight | Validate type and size client-side before requesting an upload URL |
| Progress | Per-file progress; cancel before completion |
| Failure | Named reason; retry the same file; never silently drop |
| Security | Server re-validates type and size; malware scan before publish; private buckets only |
| Storage | Show file name and size; never show a permanent URL |
| Download | Short-lived signed URL; expired link offers refresh |
| Removal | Removing before submit is silent; removing after submit is an audited action |
| Accessibility | File input has a label; errors announced; no drag-only interaction |

Object names are generated by the server. A user-supplied file name is metadata, never a path. Uploading does not authorise the user to read another entity's file; the policy uses the entity scope.

# 11. Accessibility and Localisation Contracts

| Contract | Requirement |
|---|---|
| Language | `<html lang>` is `id` or `en`; `dir="ltr"` for both |
| Document title | Changes per route and includes the product name |
| Focus | Route change moves focus to the page heading; dialogs trap and restore focus |
| Headings | One `h1` per page; no skipped levels |
| Landmarks | `header`, `nav`, `main`, `footer` present once |
| Forms | Every control has a programmatic label; required fields are announced |
| Errors | `aria-invalid`, `aria-describedby`, live-region announcement |
| Status | Text plus icon plus colour; never colour alone |
| Tables | Caption, header scope, sortable headers announce state |
| Charts | Text summary or data table alternative |
| Motion | `prefers-reduced-motion` disables non-essential motion |
| Contrast | 4.5:1 body, 3:1 large text and UI, both themes |
| Touch | 44×44 px minimum |
| Timeouts | Warn before session expiry; preserve work |
| Translation | No concatenated sentences; ICU plurals for counts and dates |
| Numbers | Locale-aware separators; ISO in transport |
| Empty copy | Localised per state; no lorem ipsum |

# 12. Form Inventory

| Form | Route | Roles | Required fields (summary) | Validation highlights | Submit result |
|---|---|---|---|---|---|
| Login | `/login` | Public | Identifier, password | Rate limit; generic failure | Session |
| Forgot password | `/forgot-password` | Public | Identifier or email | Always the same response | Email sent |
| Reset password | `/reset-password` | Public (token) | Password, confirm | Strength; match | Password changed |
| Change password | `/account/password` | All | Current, new, confirm | Strength; not equal to current | Sessions refreshed |
| MFA enrol/verify | `/account/mfa` | All | Code | 6 digits; rate limit | MFA active |
| Profile | `/account` | All | Full name, phone | Phone format | Profile updated |
| Create user | `/admin/users/new` | Platform Admin | Email, username, name, role, scope | Unique; role-scope fit | Invite sent |
| Edit role | `/admin/users/:id/role` | Super-admin for admins | Role, reason | Self-change blocked; last super-admin | Role changed |
| Create distribution | `/distributions/new` | Platform Admin | Batch, resi, facility, date, items | Unique batch; items unassigned | Batch created |
| Confirm receipt | `/distributions/:id/receipt` | Facility Admin | Receiver, date, evidence | Date ≥ dispatch; file required | Receipt recorded |
| Installation result | `/tests/:id/installation` | Field Engineer | Date, document | Document required | Stage recorded |
| Functional result | `/tests/:id/result` | Field Engineer | Result, evidence, note on fail | One active attempt | Result recorded |
| Verify test | `/tests/:id/verify` | Platform Admin | Decision, note | Verified is immutable | Verified |
| Schedule training | `/trainings/new` | Field Engineer, Platform Admin | Date, participants | Not in the past | Scheduled |
| Training outcome | `/trainings/:id/outcome` | Field Engineer, Platform Admin | Outcome, evidence | Fail requires note | Outcome recorded |
| Handover | `/handovers/:id` | Platform Admin | 3 documents, signatories, date | All three required | Handover complete |
| Create ticket | `/tickets` | Facility Admin, Platform Admin | Equipment, fault type, description, reporter, phone; evidence uploaded after ticket creation | Equipment/facility match; OTHER requires evidence before progress | Ticket created |
| Follow-up | `/tickets/:id` | Platform Admin | Action, optional note, optional assignee | Action required; active assignee | `ON_PROGRESS` |
| Ticket message | `/tickets/:id` | Facility Admin, Platform Admin | Message, optional attachment | 1–4,000 chars; sender derived from session | Message posted |
| Resolve ticket | `/tickets/:id` | Platform Admin | BA Penyelesaian, optional note | Registered private BA file required | `SELESAI` |
| Complete PM | `/maintenance/:id` | Platform Admin, own-facility Facility Admin, assigned Field Engineer | Dynamic checklist, actual date, private proof, notes | Proof required; flagged items require notes; date ≥ previous and not future | Completed + next cycle; equipment reactivated if under maintenance |
| Upload guidance | `/admin/guidance/new` | Platform Admin | Title, category, file | Type/size; scan | Published/draft |
| Create facility | `/admin/facilities/new` | Platform Admin | Code, name, type, region | Unique code | Facility created |
| Create category | `/admin/categories/new` | Platform Admin | Name, interval, type | Interval >0; unique | Category created |
| Export | `/reports/export` | Role-scoped | Period, filters, format | ≤366 days; scope | Queued export |

Each form must implement the lifecycle in §9.3 and the ten states in §8.

# Canonical References

- **Tokens/components/visual specs:** [`DESIGN.md`](DESIGN.md)
- **Module requirements/flows:** [`PRD.md`](PRD.md)
- **Stack decisions:** [`TECH_STACK.md`](TECH_STACK.md)
- **User journey narratives:** [`USER_JOURNEY.md`](USER_JOURNEY.md)


## Phase 4C-02 commissioning workspaces\n\n- **Functional Tests** (`/functional-tests`): bilingual test-attempt directory, checklist result capture, outcome, optional evidence upload and Platform Admin verification action. Attempt history is preserved; latest verified PASS is the only accepted lifecycle gate.\n- **Training** (`/trainings`): bilingual scheduling, participant roster, attendance capture, outcome, evidence and privileged verification. Retraining is a new session, never an overwrite.\n- **Handover** (`/handovers`): bilingual handover directory, commissioning-gated handover creation, three required private documents and explicit completion. The completion command is disabled until all three files are selected; server and database validation remain authoritative.\n- All pages show permission-aware states, loading, empty, error and stale-data messaging. API and RLS checks are authoritative; navigation guards are UX only.\n

## 13. Phase 4D-01 ticket and downtime workspaces

- **Ticket directory** (`/tickets`): scoped ticket search, status filters, pagination and Facility Admin/Platform Admin creation. OTHER tickets remain pending until evidence is uploaded.
- **Ticket detail** (`/tickets/{id}`): equipment/facility context, SLA deadline, private evidence list, immutable message thread, optional message attachments, Platform Admin progress/assignment and BA Penyelesaian resolution.
- **Downtime directory** (`/downtime`): read-only list with status and pagination. Users cannot manually create or close downtime records.
- **Downtime detail** (`/downtime/{id}`): read-only equipment and linked-ticket context, start/end dates and duration.
- All file uploads validate PDF/JPEG/PNG signature and a 5 MiB limit. The server generates paths; downloads use five-minute signed URLs from private buckets.
- When multiple tickets concern one equipment item, the shared downtime record stays open until every pending/on-progress ticket is resolved. Equipment returns to ACTIVE only after the final active downtime is closed.
- SLA deadlines are visible and filterable, but automatic escalation and notification are not implemented until OD-06 runtime ownership and Phase 4E notification work are approved.
- The pages preserve current data on refresh errors, display loading/empty/error states, and hide unauthorized actions. API permissions and database RPC/RLS checks remain authoritative.
