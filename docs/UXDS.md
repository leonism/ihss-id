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
| Real-time updates | Notification bell and status changes update without manual refresh where feasible. |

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

Critical offline workflows: **Laporan Kendala creation** and **Preventive Maintenance checklist completion**.

| Feature | Offline behavior | Sync behavior |
|---|---|---|
| Fault report form | Usable offline; submission queued locally; clear “queued” toast. | Background sync on reconnect; server ID/status reconciled. |
| PM checklist | Usable offline; proof upload queued per policy/cache limits. | Sync on reconnect; status becomes Selesai after server confirmation. |
| List pages | Show last cached data with timestamp/stale indicator. | Stale-while-revalidate when online. |
| Auth | Valid local session may open app shell; protected requests require valid server auth on reconnect. | Silent refresh where possible; redirect to login if expired. |

Offline UI indicators: sticky offline banner, queued-item badge/count, stale-data banner, disabled online-only actions with explanation.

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

# Canonical References

- **Tokens/components/visual specs:** [`DESIGN.md`](DESIGN.md)
- **Module requirements/flows:** [`PRD.md`](PRD.md)
- **Stack decisions:** [`TECH_STACK.md`](TECH_STACK.md)
- **User journey narratives:** [`USER_JOURNEY.md`](USER_JOURNEY.md)
