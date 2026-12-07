# IHSS Platform — AI Design System Prompt

> **Canonical source for:** UI design system, tokens, components, interaction patterns, theme/localization implementation rules.


## DESIGN.md · Version 1.0 · April 2026

### Indonesia Health Systems Strengthening · IHSS Contributors · ihss.example.org

**Purpose of this file:** This document is the single authoritative reference an AI model (Claude, GPT-4o, Gemini, Cursor, v0, Lovable, or any code-generation agent) should read before generating any UI component, screen, page, or design token for the IHSS platform. Follow every rule here exactly. When in conflict with generic best practices, this document wins.

## Table of Contents

- [IHSS Platform — AI Design System Prompt](#ihss-platform-ai-design-system-prompt)
  - [design.md · Version 1.0 · April 2026](#designmd-version-10-april-2026)
    - [Indonesia Health Systems Strengthening · IHSS Contributors · ihss.example.org](#indonesia-health-systems-strengthening-ihss-contributors-ihssexampleorg)
  - [0. Context Snapshot](#0-context-snapshot)
    - [What the platform does (modules)](#what-the-platform-does-modules)
    - [Operational constraints you must never forget](#operational-constraints-you-must-never-forget)
  - [1. Tech Stack (Non-Negotiable)](#1-tech-stack-non-negotiable)
  - [2. Design Aesthetic Direction](#2-design-aesthetic-direction)
    - [The Concept: "Refined Authority"](#the-concept-refined-authority)
  - [3. Color System](#3-color-system)
    - [3.1 Primitive Tokens](#31-primitive-tokens)
    - [3.2 Status Color Reference Table](#32-status-color-reference-table)
    - [3.3 Do / Don't for Color](#33-do-dont-for-color)
  - [4. Typography](#4-typography)
    - [4.1 Font Loading (Nuxt.js)](#41-font-loading-nuxtjs)
    - [4.2 Type Scale](#42-type-scale)
    - [4.3 Typography Rules](#43-typography-rules)
  - [5. Spacing & Layout System](#5-spacing-layout-system)
    - [5.1 Spacing Scale](#51-spacing-scale)
    - [5.2 Border Radius Scale](#52-border-radius-scale)
    - [5.3 Shadow Scale](#53-shadow-scale)
  - [6. Layout Architecture](#6-layout-architecture)
    - [6.1 Root Layout Shell](#61-root-layout-shell)
    - [6.2 Content Grid Patterns](#62-content-grid-patterns)
    - [6.3 Page Header Component](#63-page-header-component)
  - [7. Component Specifications](#7-component-specifications)
    - [7.1 StatusBadge — Full Implementation](#71-statusbadge-full-implementation)
    - [7.2 KPI Card — Full Implementation](#72-kpi-card-full-implementation)
    - [7.3 DataTable Toolbar — Standard Pattern](#73-datatable-toolbar-standard-pattern)
    - [7.4 Table Column Definitions by Module](#74-table-column-definitions-by-module)
      - [Distribusi — Daftar Pengiriman](#distribusi-daftar-pengiriman)
      - [Laporan Kendala — Daftar Laporan](#laporan-kendala-daftar-laporan)
      - [Pelatihan — Daftar Pelatihan](#pelatihan-daftar-pelatihan)
      - [Preventive Maintenance](#preventive-maintenance)
      - [Monitoring Downtime](#monitoring-downtime)
    - [7.5 Empty States — Full Specifications](#75-empty-states-full-specifications)
    - [7.6 Sidebar — Full Specification](#76-sidebar-full-specification)
    - [7.7 File Upload Component](#77-file-upload-component)
    - [7.8 Overlay Patterns (Dialog / AlertDialog / Sheet / Drawer)](#78-overlay-patterns-dialog-alertdialog-sheet-drawer)
  - [8. Responsive Behavior](#8-responsive-behavior)
    - [8.1 Breakpoint Rules — Exact](#81-breakpoint-rules-exact)
    - [8.2 Table → Card Reflow](#82-table-card-reflow)
    - [8.3 Navigation Switching](#83-navigation-switching)
    - [8.4 Touch Target Rules](#84-touch-target-rules)
  - [9. Form Design Rules](#9-form-design-rules)
    - [9.1 Form Layout](#91-form-layout)
    - [9.2 Validation & Error Display](#92-validation-error-display)
    - [9.3 Form Section Headers](#93-form-section-headers)
  - [10. Interaction & Animation Rules](#10-interaction-animation-rules)
    - [10.1 Motion Philosophy](#101-motion-philosophy)
    - [10.2 Duration & Easing](#102-duration-easing)
    - [10.3 Component Motion](#103-component-motion)
    - [10.4 Loading & Optimistic Feedback](#104-loading-optimistic-feedback)
    - [10.5 Reduced Motion](#105-reduced-motion)
  - [11. Accessibility Rules](#11-accessibility-rules)
  - [12. Copy & Microcopy Standards](#12-copy-microcopy-standards)
    - [12.1 Language Rules](#121-language-rules)
    - [12.2 Button Label Standards](#122-button-label-standards)
    - [12.3 Toast / Feedback Message Templates](#123-toast-feedback-message-templates)
    - [12.4 Confirmation Dialog Copy](#124-confirmation-dialog-copy)
  - [13. Role-Specific UI Rules](#13-role-specific-ui-rules)
    - [13.1 What Each Role Sees (UI-Level Enforcement)](#131-what-each-role-sees-ui-level-enforcement)
    - [13.2 Dashboard Layout per Role](#132-dashboard-layout-per-role)
  - [14. PWA & Offline UI Implementation](#14-pwa-offline-ui-implementation)
    - [14.1 Offline Detection Composable](#141-offline-detection-composable)
    - [14.2 Offline Banner](#142-offline-banner)
    - [14.3 Offline Queue Badge](#143-offline-queue-badge)
  - [15. Notification Bell — Full Spec](#15-notification-bell-full-spec)
  - [16. Tailwind CSS v4 Configuration](#16-tailwind-css-v4-configuration)
  - [17. Component Installation Checklist](#17-component-installation-checklist)
  - [18. File Naming Conventions](#18-file-naming-conventions)
  - [19. Anti-Patterns — Never Do These](#19-anti-patterns-never-do-these)
  - [20. Quick Reference Card](#20-quick-reference-card)
  - [21. Theme & Localization](#21-theme-localization)

## 0. Context Snapshot

You are building the UI for **IHSS — Indonesia Health Systems Strengthening**, a government-grade SaaS platform operated by **IHSS Contributors**. The platform manages the full lifecycle of medical devices (Alat Kesehatan) distributed to Indonesia's public health facilities — Puskesmas and RSUD — across all 38 provinces.

### What the platform does (modules)

| **Module** | **Bahasa Label** | **Core Function** |
| ---------------------- | ---------------------- | ------------------------------------------------------------------------- |
| Authentication | Login / Profil | Facility-code login, mandatory first-login password change |
| Guidance Hub | Panduan | Video tutorials, user guides, downloadable document templates |
| Distribution | Distribusi | Track shipments from central warehouse to facilities, confirm delivery receipt |
| Functional Testing | Uji Fungsi | Post-delivery installation and commissioning workflow |
| Operational Training | Pelatihan | Training scheduling, outcome logging, compliance tracking |
| Formal Handover | Serah Terima | Official custody transfer with BASTO/STTB/BA ASPAK documents |
| Fault Reporting | Laporan Kendala | Helpdesk ticketing, SLA enforcement, resolution workflow |
| Downtime Monitoring | Monitoring Downtime | Real-time device downtime tracking, triggered by tickets/SLA breach |
| Preventive Maintenance | Preventive Maintenance | Recurring PM scheduling, checklist completion, next-cycle auto-generation |

### Operational constraints you must never forget

- **Primary device in the field:** Android phone, Chrome browser, 375–414px viewport
- **Connectivity:** Patchy 4G in outer islands; zero connectivity in 3T regions — PWA offline-first required
- **Language:** Bilingual UI — **Bahasa Indonesia (default)** and **English**, with a language toggle; user preference persisted.
- **Digital literacy:** Varies widely — Puskesmas admins may be first-time web app users
- **Government context:** Platform must feel credible, official, and trustworthy — not startup-playful

## 1. Tech Stack (Non-Negotiable)

See [`TECH_STACK.md`](TECH_STACK.md) for the canonical stack and architecture decisions.

Design-implementation constraints:
- Use **shadcn-vue + Tailwind v4 CSS variables**; no MUI/Ant/Chakra/Bootstrap/styled-components.
- Icons: **Lucide Vue** only.
- Forms: **VeeValidate + Zod**; localized validation messages.
- Dates: **date-fns** with active locale (`id` default, `en` secondary).
- Theme/i18n: follow Section 15 and `TECH_STACK.md`.

## 2. Design Aesthetic Direction

### The Concept: "Refined Authority"

IHSS occupies a precise aesthetic position: **serious but not cold, modern but not trendy, clean but not sparse.** Think of the visual language of best-in-class government digital services (GOV.UK, Singapore MyInfo) merged with the information density of a professional SaaS tool (Linear, Vercel dashboard).

The platform signals **institutional trust** through:

- A controlled, deep navy + crisp white color system with a single blue accent
- Geist Sans — geometric, legible, and distinctly modern without being fashionable
- Consistent, predictable layouts that reduce cognitive load for low-literacy users
- Conservative animation — functional feedback, not decoration
- High information density on desktop; radical simplification on mobile

**What this is NOT:** It is not glassmorphism. It is not gradient-heavy. It is not playful or rounded-bubbly. It is not corporate-gray lifeless. It is precise, purposeful, and professional. Dark mode is supported as an optional theme (light default; respect user/system preference).

## 3. Color System

### 3.1 Primitive Tokens

Define these in app/globals.css as CSS custom properties. All Tailwind color references must use hsl(var(--token)) notation.

:root {

/\* ── Brand: Deep Navy (Kemenkes-aligned) ─────────────────────────── \*/

\--brand-950: 220 71% 18%; /\* #1E3A5F — darkest, text on light \*/

\--brand-900: 220 71% 30%; /\* #1F4E79 — sidebar background, page headers \*/

\--brand-800: 218 66% 36%; /\* #285E8A — sidebar hover \*/

\--brand-600: 213 60% 45%; /\* #2E75B6 — primary accent, links, active state \*/

\--brand-400: 210 65% 57%; /\* #4A90D9 — hover on accent elements \*/

\--brand-200: 212 55% 78%; /\* #8BBDD9 — muted accent \*/

\--brand-100: 213 53% 88%; /\* #D6E4F0 — subtle backgrounds, table alt \*/

\--brand-50: 213 53% 95%; /\* #EBF3FB — lightest tint, hover states \*/

/\* ── Zinc (Neutral base — shadcn-vue default) ─────────────────────── \*/

\--zinc-950: 240 10% 4%; /\* #09090B \*/

\--zinc-900: 240 6% 10%; /\* #18181B \*/

\--zinc-800: 240 4% 16%; /\* #27272A \*/

\--zinc-700: 240 5% 26%; /\* #3F3F46 \*/

\--zinc-600: 240 4% 36%; /\* #52525B \*/

\--zinc-500: 240 4% 46%; /\* #71717A \*/

\--zinc-400: 240 5% 65%; /\* #A1A1AA \*/

\--zinc-300: 240 5% 84%; /\* #D4D4D8 \*/

\--zinc-200: 240 6% 90%; /\* #E4E4E7 \*/

\--zinc-100: 240 5% 96%; /\* #F4F4F5 \*/

\--zinc-50: 240 9% 98%; /\* #FAFAFA \*/

/\* ── Semantic: shadcn-vue token mapping ───────────────────────────── \*/

\--background: 0 0% 98%; /\* zinc-50 equivalent \*/

\--foreground: 240 10% 4%; /\* zinc-950 \*/

\--card: 0 0% 100%; /\* pure white \*/

\--card-foreground: 240 10% 4%;

\--popover: 0 0% 100%;

\--popover-foreground: 240 10% 4%;

\--primary: 220 71% 30%; /\* brand-900 \*/

\--primary-foreground: 0 0% 100%;

\--secondary: 240 5% 96%; /\* zinc-100 \*/

\--secondary-foreground: 240 6% 10%; /\* zinc-900 \*/

\--muted: 240 5% 96%;

\--muted-foreground: 240 4% 46%; /\* zinc-500 \*/

\--accent: 213 60% 45%; /\* brand-600 \*/

\--accent-foreground: 0 0% 100%;

\--destructive: 0 72% 51%; /\* red-600 equivalent \*/

\--destructive-foreground: 0 0% 100%;

\--border: 240 6% 90%; /\* zinc-200 \*/

\--input: 240 6% 90%;

\--ring: 213 60% 45%; /\* brand-600 — focus ring \*/

\--radius: 0.5rem; /\* 8px — base border-radius \*/

/\* ── Status semantic tokens ──────────────────────────────────────── \*/

\--status-active-bg: 142 76% 93%; /\* green-50 \*/

\--status-active-text: 142 71% 25%; /\* green-800 \*/

\--status-active-dot: 142 71% 45%; /\* green-600 \*/

\--status-pending-bg: 48 96% 89%; /\* amber-100 \*/

\--status-pending-text: 32 98% 28%; /\* amber-900 \*/

\--status-pending-dot: 43 96% 56%; /\* amber-500 \*/

\--status-progress-bg: 213 53% 88%; /\* brand-100 \*/

\--status-progress-text: 220 71% 30%; /\* brand-900 \*/

\--status-progress-dot: 213 60% 45%; /\* brand-600 \*/

\--status-error-bg: 0 86% 97%; /\* red-50 \*/

\--status-error-text: 0 72% 30%; /\* red-800 \*/

\--status-error-dot: 0 72% 51%; /\* red-600 \*/

\--status-neutral-bg: 240 5% 96%; /\* zinc-100 \*/

\--status-neutral-text: 240 4% 36%; /\* zinc-600 \*/

\--status-neutral-dot: 240 5% 65%; /\* zinc-400 \*/

\--status-warning-bg: 48 96% 89%;

\--status-warning-text: 32 80% 30%;

\--status-warning-dot: 43 96% 56%;

/\* ── Sidebar-specific tokens ─────────────────────────────────────── \*/

\--sidebar-bg: 220 71% 30%; /\* brand-900 \*/

\--sidebar-text: 0 0% 100%;

\--sidebar-text-muted: 213 30% 75%; /\* desaturated white-blue \*/

\--sidebar-item-hover: 220 71% 38%; /\* brand-800 \*/

\--sidebar-item-active-bg: 213 60% 45%; /\* brand-600 \*/

\--sidebar-item-active-text: 0 0% 100%;

\--sidebar-border: 220 50% 40%; /\* subtle dividers inside sidebar \*/

\--sidebar-width: 16rem; /\* 256px expanded \*/

\--sidebar-width-collapsed: 4rem; /\* 64px icon-only \*/

/\* ── Topbar ──────────────────────────────────────────────────────── \*/

\--topbar-height: 3.5rem; /\* 56px \*/

}

### 3.2 Status Color Reference Table

| **Status Value** | **Background** | **Text** | **Dot** | **Bahasa Label** |
| ---------------------- | -------------- | ----------------- | --------------- | ------------------ |
| `ACTIVE` | `bg-green-50` | `text-green-800` | `bg-green-500` | Aktif |
| `DOWNTIME` | `bg-red-50` | `text-red-800` | `bg-red-500` | Downtime |
| `UNDER_MAINTENANCE` | `bg-blue-50` | `text-blue-800` | `bg-blue-500` | Maintenance |
| `PENDING_DELIVERY` | `bg-zinc-100` | `text-zinc-600` | `bg-zinc-400` | Menunggu Kirim |
| `ON_DELIVERY` | `bg-amber-50` | `text-amber-800` | `bg-amber-500` | On Delivery |
| `DELIVERED` | `bg-sky-50` | `text-sky-800` | `bg-sky-500` | Terkirim |
| `INSTALLATION` | `bg-purple-50` | `text-purple-800` | `bg-purple-500` | Instalasi |
| `FUNCTIONAL_TEST` | `bg-indigo-50` | `text-indigo-800` | `bg-indigo-500` | Uji Fungsi |
| `TRAINING` | `bg-sky-50` | `text-sky-800` | `bg-sky-500` | Pelatihan |
| `HANDOVER` | `bg-teal-50` | `text-teal-800` | `bg-teal-500` | Serah Terima |
| `DECOMMISSIONED` | `bg-zinc-100` | `text-zinc-500` | `bg-zinc-300` | Dinonaktifkan |
| `PENDING` (ticket) | `bg-amber-50` | `text-amber-800` | `bg-amber-500` | Pending |
| `ON_PROGRESS` (ticket) | `bg-blue-50` | `text-blue-800` | `bg-blue-500` | On Progress |
| `DOWNTIME_ON_PROGRESS` | `bg-amber-50` | `text-amber-800` | `bg-amber-500` | On Progress |
| `SELESAI` | `bg-green-50` | `text-green-800` | `bg-green-500` | Selesai |
| `RESOLVED` | `bg-green-50` | `text-green-800` | `bg-green-500` | Resolved |
| `LULUS` | `bg-green-50` | `text-green-800` | `bg-green-500` | Lulus |
| `GAGAL` | `bg-red-50` | `text-red-800` | `bg-red-500` | Gagal |
| `BELUM_SELESAI` | `bg-zinc-100` | `text-zinc-600` | `bg-zinc-400` | Belum Selesai |
| `MENUNGGU_JADWAL` | `bg-purple-50` | `text-purple-800` | `bg-purple-500` | Menunggu Jadwal |
| `TERJADWAL` | `bg-sky-50` | `text-sky-800` | `bg-sky-500` | Terjadwal |
| `BELUM_DILAKSANAKAN` | `bg-zinc-100` | `text-zinc-500` | `bg-zinc-300` | Belum Dilaksanakan |

### 3.3 Do / Don't for Color

DO use text-primary (brand-900) for headings and primary navigation

DO use text-muted-foreground (zinc-500) for secondary labels, timestamps, placeholders

DO use bg-background (zinc-50) for the page canvas

DO use bg-card (white) for Card components and panels

DO use border-border (zinc-200) for all dividers and card borders

DO use hsl(var(--accent)) (brand-600) for links, active tabs, focus rings, CTA buttons

DO always pair a status color with a text label — never color alone

DON'T use purple gradients anywhere

DON'T use bg-gray-\* — use bg-zinc-\* exclusively

DON'T use opacity hacks (opacity-20 on a color) to fake brand tokens — define the token

DON'T use red for anything except errors, Gagal status, and Downtime

DON'T use more than 2 accent colors per screen

DON'T force dark mode; support light (default) and dark themes with user/system preference and accessible contrast in both

## 4. Typography

### 4.1 Font Loading (Nuxt.js)

// app/app.vue / layouts/default.vue

import { Geist, Geist_Mono } from '@nuxt/fonts';

const geistSans = Geist({

subsets: \['latin'\],

variable: '--font-geist-sans',

display: 'swap',

});

const geistMono = Geist_Mono({

subsets: \['latin'\],

variable: '--font-geist-mono',

display: 'swap',

});

export default function RootLayout({ default slot }) {

return (

&lt;html lang="id" class={\`\${geistSans.variable} \${geistMono.variable}\`}&gt;

&lt;body class="font-sans antialiased bg-background text-foreground"&gt;

{children}

&lt;/body&gt;

&lt;/html&gt;

);

}

### 4.2 Type Scale

| **Role** | **Class** | **Size** | **Weight** | **Line Height** | **Usage** |
| -------------- | ------------------------------- | -------- | ---------- | --------------- | ----------------------------------------- |
| Page Title | `text-2xl font-bold` | 24px | 700 | 1.25 | Module page headings (e.g., "Distribusi") |
| Section Title | `text-xl font-semibold` | 20px | 600 | 1.3 | Card headings, section breaks |
| Subsection | `text-base font-semibold` | 16px | 600 | 1.4 | Sub-section headings inside cards |
| KPI Value | `text-3xl font-bold` | 30px | 700 | 1.2 | Large numbers in KPI cards |
| Body Primary | `text-sm` | 14px | 400 | 1.5 | Table cells, descriptions, body content |
| Body Secondary | `text-xs text-muted-foreground` | 12px | 400 | 1.4 | Timestamps, captions, metadata |
| Label | `text-sm font-medium` | 14px | 500 | 1.2 | Form labels, nav items |
| Badge | `text-xs font-medium` | 12px | 500 | 1 | Status badges, chips |
| Code / Serial | `font-mono text-sm` | 14px | 400 | 1.5 | Serial numbers, product codes, ticket IDs |
| Code Small | `font-mono text-xs` | 12px | 400 | 1.4 | Inline IDs, small reference codes |
| Button | `text-sm font-medium` | 14px | 500 | 1 | All button labels |

### 4.3 Typography Rules

1\. Serial numbers, product codes (e.g., IHSS-MP-001234), ticket numbers (#20260113),

and facility codes (PSKMS-BDG-001) ALWAYS use font-mono class.

Never display these in the regular sans-serif font.

2\. Page titles match the active sidebar label exactly in wording.

If sidebar says "Laporan Kendala", the page &lt;h1&gt; says "Laporan Kendala".

3\. Never use text-lg (18px) for body text — jump directly from text-base (16px)

to text-sm (14px). text-lg is reserved for card titles and prominent subtitles only.

4\. All truncated text uses truncate or line-clamp-2 with a Tooltip showing

the full value on hover. Never silently clip text.

5\. Dates display as: "19 Des 2025" (DD MMM YYYY, abbreviated Indonesian month).

Use date-fns format(date, activeLocale==='en' ? 'MMM dd, yyyy' : 'dd MMM yyyy', { locale: activeLocale==='en' ? enUS : id }).

Never display raw ISO strings in the UI.

6\. Phone numbers display as: "+62 812-3456-789" (formatted).

Strip the raw 08xx stored value and format at display time.

## 5. Spacing & Layout System

### 5.1 Spacing Scale

IHSS uses Tailwind's default spacing scale (4px base unit). These are the canonical values used across the platform:

| **Token** | **Tailwind** | **px** | **Used For** |
| ---------- | ------------- | ------ | --------------------------------------------- |
| `space-1` | p-1 / gap-1 | 4px | Tight inline: icon-to-text gap, badge padding |
| `space-2` | p-2 / gap-2 | 8px | Badge padding, compact chip spacing |
| `space-3` | p-3 / gap-3 | 12px | Mobile card inner padding |
| `space-4` | p-4 / gap-4 | 16px | Standard card/form field padding |
| `space-5` | p-5 / gap-5 | 20px | Comfortable table row padding |
| `space-6` | p-6 / gap-6 | 24px | Desktop card padding, section spacing |
| `space-8` | p-8 / gap-8 | 32px | Page-level padding, large section breaks |
| `space-10` | p-10 / gap-10 | 40px | Modal internal padding |
| `space-12` | p-12 / gap-12 | 48px | Hero section padding |

### 5.2 Border Radius Scale

rounded-sm → 4px — input fields, tags

rounded-md → 6px — buttons, dropdowns, most components (shadcn default)

rounded-lg → 8px — cards, modals, dialogs, popovers

rounded-xl → 12px — KPI cards, feature sections

rounded-2xl → 16px — mobile bottom sheet handle area

rounded-full → 9999px — status badge dots, avatar circles, notification badge

### 5.3 Shadow Scale

shadow-none — flat elements (table rows, input on focus inside card)

shadow-sm — subtle card lift: 0 1px 2px rgba(0,0,0,0.05)

shadow-md — dialogs, dropdowns: 0 4px 6px -1px rgba(0,0,0,0.07)

shadow-lg — sheets, floating panels: 0 10px 15px -3px rgba(0,0,0,0.10)

shadow-xl — command palette, global search: 0 20px 25px -5px rgba(0,0,0,0.12)

## 6. Layout Architecture

### 6.1 Root Layout Shell

┌─────────────────────────────────────────────────────────────────┐

│ TOPBAR (h-14, sticky, z-40, border-b, bg-background/95 blur) │

├──────────────┬──────────────────────────────────────────────────┤

│ │ │

│ SIDEBAR │ MAIN CONTENT AREA │

│ (w-64) │ px-4 py-6 sm:px-6 lg:px-8 │

│ fixed │ max-w-screen-2xl mx-auto │

│ inset-y-0 │ overflow-y-auto │

│ hidden lg │ │

│ │ │

└──────────────┴──────────────────────────────────────────────────┘

BOTTOM NAV (mobile only, fixed bottom, z-50)

### 6.2 Content Grid Patterns

Every page must use one of these canonical content grid patterns. Do not invent new layouts.

// Pattern A: Full-width list page (most module list views)

&lt;div class="space-y-6"&gt;

&lt;PageHeader title="Distribusi" /&gt;

&lt;KPIGrid /&gt; {/\* optional — only for modules with summary cards \*/}

&lt;DataTableCard /&gt;

&lt;/div&gt;

// Pattern B: Detail page — wizard (Distribusi, Uji Fungsi, Pelatihan, Serah Terima)

&lt;div class="flex gap-6"&gt;

&lt;StepNavigator class="hidden lg:flex w-48 shrink-0 flex-col" /&gt;

&lt;div class="flex-1 min-w-0"&gt;

&lt;Card&gt;

&lt;CardHeader&gt;

&lt;CardTitle&gt;{currentStep.label}&lt;/CardTitle&gt;

&lt;/CardHeader&gt;

&lt;CardContent&gt;{renderStep()}&lt;/CardContent&gt;

&lt;CardFooter class="justify-between"&gt;

&lt;Button variant="outline"&gt;Kembali&lt;/Button&gt;

&lt;Button&gt;Selanjutnya&lt;/Button&gt;

&lt;/CardFooter&gt;

&lt;/Card&gt;

&lt;/div&gt;

&lt;/div&gt;

// Pattern C: Dashboard (role-specific overview)

&lt;div class="space-y-6"&gt;

&lt;PageHeader title="Dashboard" /&gt;

&lt;div class="grid grid-cols-2 lg:grid-cols-4 gap-4"&gt;

{kpiCards}

&lt;/div&gt;

&lt;div class="grid grid-cols-1 xl:grid-cols-2 gap-6"&gt;

{chartCard}

{recentActivityCard}

&lt;/div&gt;

&lt;/div&gt;

// Pattern D: Single-column form (Profil, settings)

&lt;div class="max-w-2xl mx-auto space-y-6"&gt;

&lt;PageHeader title="Profil" /&gt;

&lt;Card&gt;

&lt;CardContent class="pt-6 space-y-4"&gt;

{formFields}

&lt;/CardContent&gt;

&lt;CardFooter class="justify-end"&gt;

&lt;Button&gt;Simpan Perubahan&lt;/Button&gt;

&lt;/CardFooter&gt;

&lt;/Card&gt;

&lt;/div&gt;

### 6.3 Page Header Component

Every module page starts with a consistent `PageHeader`. Nuxt auto-imports components in `components/`, so the file is used as `<IhssPageHeader>`.

```vue
<!-- components/ihss/PageHeader.vue -->
<script setup lang="ts">
interface BreadcrumbItem {
  label: string
  href?: string
}

const props = defineProps<{
  title: string
  description?: string
  breadcrumb?: BreadcrumbItem[]
}>()
</script>

<template>
  <div class="space-y-1 mb-6">
    <Breadcrumb v-if="props.breadcrumb?.length">
      <BreadcrumbList>
        <template v-for="(item, index) in props.breadcrumb" :key="item.label">
          <BreadcrumbItem>
            <BreadcrumbLink v-if="item.href" :href="item.href">{{ item.label }}</BreadcrumbLink>
            <BreadcrumbPage v-else>{{ item.label }}</BreadcrumbPage>
          </BreadcrumbItem>
          <BreadcrumbSeparator v-if="index < props.breadcrumb.length - 1" />
        </template>
      </BreadcrumbList>
    </Breadcrumb>

    <div class="flex items-center justify-between gap-4">
      <h1 class="text-2xl font-bold text-foreground">{{ props.title }}</h1>
      <div class="flex items-center gap-2">
        <slot name="actions" />
      </div>
    </div>

    <p v-if="props.description" class="text-sm text-muted-foreground">
      {{ props.description }}
    </p>
  </div>
</template>
```

## 7. Component Specifications

### 7.1 StatusBadge — Full Implementation

This is the most frequently rendered component. Every instance must be consistent.

```vue
<!-- components/ihss/StatusBadge.vue -->
<script setup lang="ts">
import { computed } from 'vue'
import { cn } from '~/lib/utils'

type StatusKey =
  | 'ACTIVE' | 'DOWNTIME' | 'UNDER_MAINTENANCE' | 'PENDING_DELIVERY'
  | 'ON_DELIVERY' | 'DELIVERED' | 'INSTALLATION' | 'FUNCTIONAL_TEST'
  | 'TRAINING' | 'HANDOVER' | 'DECOMMISSIONED'
  | 'PENDING' | 'ON_PROGRESS' | 'SELESAI'
  | 'LULUS' | 'GAGAL' | 'BELUM_SELESAI' | 'MENUNGGU_JADWAL'
  | 'TERJADWAL' | 'BELUM_DILAKSANAKAN' | 'RESOLVED'

const props = defineProps<{
  status: string
  class?: string
}>()

const CONFIG: Record<StatusKey, { label: string, bg: string, text: string, dot: string }> = {
  ACTIVE: { label: 'Aktif', bg: 'bg-green-50', text: 'text-green-800', dot: 'bg-green-500' },
  DOWNTIME: { label: 'Downtime', bg: 'bg-red-50', text: 'text-red-800', dot: 'bg-red-500' },
  UNDER_MAINTENANCE: { label: 'Maintenance', bg: 'bg-blue-50', text: 'text-blue-800', dot: 'bg-blue-500' },
  PENDING_DELIVERY: { label: 'Menunggu Kirim', bg: 'bg-zinc-100', text: 'text-zinc-600', dot: 'bg-zinc-400' },
  ON_DELIVERY: { label: 'On Delivery', bg: 'bg-amber-50', text: 'text-amber-800', dot: 'bg-amber-500' },
  DELIVERED: { label: 'Terkirim', bg: 'bg-sky-50', text: 'text-sky-800', dot: 'bg-sky-500' },
  INSTALLATION: { label: 'Instalasi', bg: 'bg-purple-50', text: 'text-purple-800', dot: 'bg-purple-500' },
  FUNCTIONAL_TEST: { label: 'Uji Fungsi', bg: 'bg-indigo-50', text: 'text-indigo-800', dot: 'bg-indigo-500' },
  TRAINING: { label: 'Pelatihan', bg: 'bg-sky-50', text: 'text-sky-800', dot: 'bg-sky-500' },
  HANDOVER: { label: 'Serah Terima', bg: 'bg-teal-50', text: 'text-teal-800', dot: 'bg-teal-500' },
  DECOMMISSIONED: { label: 'Dinonaktifkan', bg: 'bg-zinc-100', text: 'text-zinc-500', dot: 'bg-zinc-300' },
  PENDING: { label: 'Pending', bg: 'bg-amber-50', text: 'text-amber-800', dot: 'bg-amber-500' },
  ON_PROGRESS: { label: 'On Progress', bg: 'bg-blue-50', text: 'text-blue-800', dot: 'bg-blue-500' },
  SELESAI: { label: 'Selesai', bg: 'bg-green-50', text: 'text-green-800', dot: 'bg-green-500' },
  LULUS: { label: 'Lulus', bg: 'bg-green-50', text: 'text-green-800', dot: 'bg-green-500' },
  GAGAL: { label: 'Gagal', bg: 'bg-red-50', text: 'text-red-800', dot: 'bg-red-500' },
  BELUM_SELESAI: { label: 'Belum Selesai', bg: 'bg-zinc-100', text: 'text-zinc-600', dot: 'bg-zinc-400' },
  MENUNGGU_JADWAL: { label: 'Menunggu Jadwal', bg: 'bg-purple-50', text: 'text-purple-800', dot: 'bg-purple-500' },
  TERJADWAL: { label: 'Terjadwal', bg: 'bg-sky-50', text: 'text-sky-800', dot: 'bg-sky-500' },
  BELUM_DILAKSANAKAN: { label: 'Belum Dilaksanakan', bg: 'bg-zinc-100', text: 'text-zinc-500', dot: 'bg-zinc-300' },
  RESOLVED: { label: 'Resolved', bg: 'bg-green-50', text: 'text-green-800', dot: 'bg-green-500' },
}

const config = computed(() => CONFIG[props.status as StatusKey] ?? CONFIG.BELUM_SELESAI)
</script>

<template>
  <span
    :class="cn(
      'inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-medium whitespace-nowrap',
      config.bg, config.text, props.class,
    )"
  >
    <span :class="cn('h-1.5 w-1.5 rounded-full shrink-0', config.dot)" />
    {{ config.label }}
  </span>
</template>
```

### 7.2 KPI Card — Full Implementation

```vue
<!-- components/ihss/KPICard.vue -->
<script setup lang="ts">
import { computed } from 'vue'
import type { Component } from 'vue'
import { Card, CardContent } from '~/components/ui/card'
import { cn } from '~/lib/utils'

const props = defineProps<{
  title: string
  value: number | string
  icon: Component
  variant?: 'default' | 'success' | 'warning' | 'destructive' | 'info'
  delta?: { value: number, label: string }
  loading?: boolean
}>()

const VARIANTS = {
  default: { card: '', icon: 'bg-zinc-100 text-zinc-500', value: 'text-foreground' },
  success: { card: 'border-green-200', icon: 'bg-green-100 text-green-600', value: 'text-green-700' },
  warning: { card: 'border-amber-200', icon: 'bg-amber-100 text-amber-600', value: 'text-amber-700' },
  destructive: { card: 'border-red-200', icon: 'bg-red-100 text-red-600', value: 'text-red-700' },
  info: { card: 'border-blue-200', icon: 'bg-blue-100 text-blue-600', value: 'text-blue-700' },
}

const v = computed(() => VARIANTS[props.variant ?? 'default'])
</script>

<template>
  <Card v-if="props.loading" class="animate-pulse">
    <CardContent class="pt-6 pb-4 px-6">
      <div class="h-4 bg-zinc-200 rounded w-24 mb-3" />
      <div class="h-8 bg-zinc-200 rounded w-16" />
    </CardContent>
  </Card>

  <Card v-else :class="cn('shadow-sm transition-shadow hover:shadow-md', v.card)">
    <CardContent class="pt-6 pb-4 px-6">
      <div class="flex items-start justify-between gap-4">
        <div class="min-w-0">
          <p class="text-sm font-medium text-muted-foreground truncate">{{ props.title }}</p>
          <p :class="cn('text-3xl font-bold mt-1 tabular-nums', v.value)">{{ props.value }}</p>
          <p v-if="props.delta" class="text-xs text-muted-foreground mt-1 flex items-center gap-1">
            <span>{{ props.delta.value >= 0 ? '↑' : '↓' }}</span>
            <span>{{ Math.abs(props.delta.value) }}% {{ props.delta.label }}</span>
          </p>
        </div>
        <div :class="cn('h-12 w-12 rounded-xl flex items-center justify-center shrink-0', v.icon)">
          <component :is="props.icon" class="h-6 w-6" />
        </div>
      </div>
    </CardContent>
  </Card>
</template>
```

### 7.3 DataTable Toolbar — Standard Pattern

Every list-view toolbar must follow this exact structure. Do not add or remove elements without documented reason.

```vue
<!-- components/ihss/DataTableToolbar.vue -->
<script setup lang="ts">
import { Filter, Plus, RefreshCw, Search, X } from 'lucide-vue-next'
import { Button } from '~/components/ui/button'
import { Input } from '~/components/ui/input'

const props = defineProps<{
  modelValue: string
  placeholder: string
  isRefreshing?: boolean
  createLabel?: string
}>()

const emit = defineEmits<{
  'update:modelValue': [value: string]
  filter: []
  refresh: []
  create: []
}>()
</script>

<template>
  <div class="flex flex-col sm:flex-row gap-3 items-start sm:items-center justify-between">
    <div class="relative w-full sm:w-72">
      <Search class="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-muted-foreground" />
      <Input
        :model-value="props.modelValue"
        :placeholder="props.placeholder"
        class="pl-9 h-9"
        @update:model-value="emit('update:modelValue', $event)"
      />
      <button
        v-if="props.modelValue"
        class="absolute right-3 top-1/2 -translate-y-1/2 text-muted-foreground hover:text-foreground"
        aria-label="Hapus pencarian"
        @click="emit('update:modelValue', '')"
      >
        <X class="h-4 w-4" />
      </button>
    </div>

    <div class="flex items-center gap-2 shrink-0">
      <Button variant="outline" size="sm" class="h-9" @click="emit('filter')">
        <Filter class="h-4 w-4 mr-2" />
        <span class="hidden sm:inline">Filter</span>
      </Button>
      <Button variant="outline" size="sm" class="h-9" :disabled="props.isRefreshing" @click="emit('refresh')">
        <RefreshCw :class="['h-4 w-4', props.isRefreshing && 'animate-spin']" />
        <span class="sr-only">Refresh</span>
      </Button>
      <Button v-if="props.createLabel" size="sm" class="h-9" @click="emit('create')">
        <Plus class="h-4 w-4 mr-2" />
        {{ props.createLabel }}
      </Button>
    </div>
  </div>
</template>
```

// ── Search placeholders by module ──────────────────────────────

// Distribusi: "Cari alat, fasilitas, atau nomor resi..."

// Laporan Kendala: "Cari alat, fasilitas, atau lokasi..."

// Pelatihan: "Cari alat, fasilitas, atau jadwal pelatihan..."

// Preventive Maintenance: "Cari serial number atau nama produk..."

// Uji Fungsi: "Cari alat, fasilitas, atau serial number..."

// Monitoring Downtime: "Cari alat atau fasilitas..."

### 7.4 Table Column Definitions by Module

#### Distribusi — Daftar Pengiriman

No. (40px) | Produk (product_name bold + product_code mono muted) |

Lokasi (province badge) | Resi (mono font) |

Pengiriman (formatted date) | Status (StatusBadge) | Aksi (DropdownMenu ⋮)

#### Laporan Kendala — Daftar Laporan

No. (40px) | Produk (name + code mono) | Serial Number (mono) |

Nomor Tiket (mono, #YYYYMMNN bold) | Jenis Kendala (outlined chip) |

Deskripsi (truncate 60 chars + Tooltip) | Terakhir Maintenance (date or em dash) |

Tindak Lanjut (badge or em dash) | Status (StatusBadge) | Aksi (⋮)

#### Pelatihan — Daftar Pelatihan

No. (40px) | Alat (name + serial mono) | Fasilitas (name bold + kab/kota muted) |

Lokasi (province) | Jadwal (date; invalid value shows localized validation/error, not saved) |

Trainer (name or em dash) | Status (StatusBadge) | Aksi (⋮)

#### Preventive Maintenance

Serial Number (mono) | Nama Produk | Jenis Maintenance |

Due Date (colored: red if overdue, amber if ≤14 days, muted if >14 days) |

Counter (badge: "Ke-N") | Status (StatusBadge) | Kode Fasilitas (mono) | Aksi (⋮)

#### Monitoring Downtime

Kode (mono) | Produk + Serial (mono) | Fasilitas |

Masalah (fault type chip) | Tindak Lanjut (badge) |

Dibuat (date + time) | Durasi (hours if resolved, live timer if on progress) |

Status (StatusBadge) | Aksi (⋮)

### 7.5 Empty States — Full Specifications

Every module list has a dedicated empty state. Render when data.length === 0 AND loading is complete.

```vue
<!-- components/ihss/EmptyState.vue -->
<script setup lang="ts">
import type { Component } from 'vue'
import { Button } from '~/components/ui/button'

const props = defineProps<{
  icon: Component
  title: string
  description: string
  action?: { label: string, onClick: () => void }
}>()
</script>

<template>
  <div class="flex flex-col items-center justify-center py-16 px-4 text-center">
    <div class="h-16 w-16 rounded-2xl bg-zinc-100 flex items-center justify-center mb-4">
      <component :is="props.icon" class="h-8 w-8 text-zinc-400" />
    </div>
    <h3 class="text-base font-semibold text-foreground mb-1">{{ props.title }}</h3>
    <p class="text-sm text-muted-foreground max-w-sm">{{ props.description }}</p>
    <Button v-if="props.action" variant="outline" class="mt-4" @click="props.action.onClick()">
      {{ props.action.label }}
    </Button>
  </div>
</template>
```

// ── Empty state text by module and context ─────────────────────────

// Distribusi (no data):

// icon: Package

// title: "Belum ada pengiriman"

// description: "Distribusi ke fasilitas Anda akan muncul di sini setelah penyedia mengirimkan alat kesehatan."

// Distribusi (no search results):

// icon: SearchX

// title: "Tidak ada hasil"

// description: "Tidak ada pengiriman yang sesuai dengan pencarian \\"\[query\]\\". Coba kata kunci lain."

// Laporan Kendala (no tickets):

// icon: CheckCircle (green-400)

// title: "Tidak ada laporan kendala"

// description: "Semua alat kesehatan berfungsi dengan baik. Buat laporan jika ada kendala."

// action: { label: "+ Buat Laporan", onClick: openCreateModal }

// Laporan Kendala (no search results):

// icon: SearchX

// title: "Tiket tidak ditemukan"

// description: "Tidak ada tiket yang cocok dengan pencarian Anda."

// Preventive Maintenance (no schedules):

// icon: Wrench

// title: "Belum ada jadwal maintenance"

// description: "Jadwal preventive maintenance akan muncul otomatis setelah alat kesehatan aktif dan diserahterimakan."

// Monitoring Downtime (no downtime — good state!):

// icon: ShieldCheck (green-400)

// title: "Semua alat beroperasi normal"

// description: "Tidak ada alat yang sedang dalam kondisi downtime saat ini."

// Pelatihan (no records):

// icon: GraduationCap

// title: "Belum ada jadwal pelatihan"

// description: "Jadwal pelatihan operasional alat kesehatan akan ditampilkan di sini."

// Serah Terima (no records):

// icon: ClipboardCheck

// title: "Belum ada serah terima"

// description: "Proses serah terima alat kesehatan akan tercatat di sini setelah uji fungsi dan pelatihan selesai."

// Panduan — Video (no results):

// icon: PlayCircle

// title: "Video tidak ditemukan"

// description: "Tidak ada video tutorial yang sesuai dengan pencarian \\"\[query\]\\"."

### 7.6 Sidebar — Full Specification

// Navigation structure — in render order

const NAV_ITEMS = \[

{

label: 'Panduan',

href: '/panduan',

icon: BookOpen,

roles: \['FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

},

{

label: 'Distribusi',

href: '/distribusi',

icon: Package,

roles: \['FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

},

{

label: 'Uji Fungsi dan Pelatihan',

icon: ClipboardList,

roles: \['FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

children: \[

{ label: 'Uji Fungsi', href: '/uji-fungsi' },

{ label: 'Pelatihan', href: '/pelatihan' },

\],

},

{

label: 'Serah Terima',

href: '/serah-terima',

icon: ClipboardCheck,

roles: \['FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

},

{

label: 'Monitoring Downtime',

href: '/monitoring-downtime',

icon: Monitor,

roles: \['FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

},

{

label: 'Preventive Maintenance',

href: '/preventive-maintenance',

icon: Wrench,

roles: \['FACILITY_ADMIN', 'FIELD_ENGINEER', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

},

{

label: 'Laporan Kendala',

href: '/laporan-kendala',

icon: AlertCircle,

roles: \['FACILITY_ADMIN', 'PLATFORM_ADMIN', 'DINAS_KESEHATAN', 'KEMENKES'\],

},

{

label: 'Log Audit',

href: '/audit-log',

icon: ScrollText,

roles: \['PLATFORM_ADMIN', 'KEMENKES'\],

},

{

label: 'Profil',

href: '/profil',

icon: User,

roles: \['ALL'\],

position: 'bottom', // rendered at bottom of sidebar above logout

},

\];

// Sidebar visual rules:

// - Background: bg-\[hsl(var(--sidebar-bg))\] (brand-900, #1F4E79)

// - All nav text: text-white/80 (80% white)

// - Active nav item: bg-\[hsl(var(--sidebar-item-active-bg))\] text-white rounded-lg

// - Hover: bg-white/10 rounded-lg transition-colors duration-150

// - Icons: h-5 w-5 shrink-0

// - Item padding: px-3 py-2.5

// - Section label: text-xs font-semibold text-white/40 uppercase tracking-wider px-3 mb-1

// - Logout button: text-white/60 hover:text-white hover:bg-red-500/20 rounded-lg

// - User info bottom: flex items-center gap-3 p-3 border-t border-white/10

// Avatar: h-8 w-8 rounded-full bg-brand-600 text-white text-sm font-medium

// Name: text-sm font-medium text-white

// Facility: text-xs text-white/60

// Settings icon: h-4 w-4 text-white/60 hover:text-white

### 7.7 File Upload Component

// Exact visual specification for ALL file upload zones in the platform:

// Default (idle) state:

<div class="border-2 border-dashed border-border rounded-lg p-8 text-center

hover:border-primary/50 hover:bg-primary/5 transition-all duration-200 cursor-pointer">

&lt;Upload class="h-8 w-8 text-muted-foreground mx-auto mb-3" /&gt;

&lt;p class="text-sm font-medium text-foreground mb-1"&gt;

Click to browse or drag files

&lt;/p&gt;

&lt;p class="text-xs text-muted-foreground"&gt;

Maximum file size {maxSizeMB} MB

&lt;/p&gt;

&lt;/div&gt;

// Dragging state:

// border-primary (solid) + bg-primary/5 + scale-\[1.01\]

// Uploading state:

// Show Progress bar below the drop zone

// &lt;Progress value={progress} class="mt-3 h-1.5" /&gt;

// "Mengunggah \[filename\]..." text below

// Uploaded/success state:

&lt;div class="border border-border rounded-lg p-3 flex items-center gap-3 bg-green-50"&gt;

&lt;div class="h-9 w-9 rounded-md bg-green-100 flex items-center justify-center shrink-0"&gt;

&lt;FileCheck class="h-5 w-5 text-green-600" /&gt;

&lt;/div&gt;

&lt;div class="flex-1 min-w-0"&gt;

&lt;p class="text-sm font-medium text-foreground truncate"&gt;{fileName}&lt;/p&gt;

&lt;p class="text-xs text-muted-foreground"&gt;{formatFileSize(fileSize)}&lt;/p&gt;

&lt;/div&gt;

&lt;button @click="onRemove" class="text-muted-foreground hover:text-destructive"&gt;

&lt;X class="h-4 w-4" /&gt;

&lt;/button&gt;

&lt;/div&gt;

// Error state (file too large or wrong type):

// Drop zone: border-destructive border-solid bg-red-50

// Error message below: text-sm text-destructive flex items-center gap-1

// &lt;AlertCircle class="h-4 w-4" /&gt; Ukuran file melebihi 5MB. Maksimal 5MB per file.

// Accepted file types label:

// text-xs text-muted-foreground mt-2: "Format yang diterima: PDF, JPG, PNG, DOC, DOCX"

### 7.8 Overlay Patterns (Dialog / AlertDialog / Sheet / Drawer)

Use shadcn-vue/Radix overlay primitives. Pick by intent, not by style.

| Component | Use for | Mobile | Desktop | Close behavior |
|---|---|---|---|---|
| **Dialog** | Standard task/modal form (create/edit/view details) | Centered modal or full-screen on very small screens when needed | Centered modal (`sm:max-w-*`) | Overlay click + Esc allowed unless dirty form requires confirm |
| **AlertDialog** | Destructive/irreversible confirmation, critical decisions | Same | Same | No accidental dismiss; explicit Cancel/Confirm |
| **Sheet** | Secondary panel, filters, details, nav ("Lainnya") | Bottom/side sheet | Side sheet (`side="right"`) | Overlay/Esc ok; confirm if unsaved changes |
| **Drawer** | Mobile-first action/form flows where bottom sheet affordance is better | Bottom drawer, drag handle optional | Prefer Dialog/Sheet on desktop | Same as Sheet |

**Rules**
- Focus trap on open; restore focus to trigger on close.
- `DialogTitle`/`Description` required for accessibility.
- Destructive actions: `AlertDialog` only, destructive confirm button, clear consequence text.
- Dirty form close: confirm discard (`AlertDialog`) before closing.
- Submit buttons show loading; disable duplicate submits.
- Long content: scroll inside body, keep footer visible.

**Examples**
- **Create Fault Ticket**: `Dialog sm:max-w-lg`, required fields, submit disabled until valid.
- **PM Checklist**: `Dialog sm:max-w-md`, date + required proof file, submit disabled until ready.
- **Delete/Deactivate**: `AlertDialog`, cancel + destructive confirm.
- **Mobile "Lainnya" nav / filters**: `Sheet`.

## 8. Responsive Behavior

### 8.1 Breakpoint Rules — Exact

Mobile first. Design for 375px, then enhance.

< 640px (no prefix) → Mobile: single column, bottom nav, card list instead of table

≥ 640px (sm:) → Small tablet: 2-col forms, slightly wider inputs

≥ 768px (md:) → Tablet: tables visible (reduced columns), sidebar still hidden

≥ 1024px (lg:) → Desktop: sidebar visible, full data density, multi-column grids

≥ 1280px (xl:) → Wide desktop: max-content-width caps at screen-2xl

≥ 1536px (2xl:) → Ultra-wide: content max-w-screen-2xl mx-auto (no further expansion)

### 8.2 Table → Card Reflow

// Every module list page must implement this pattern:

const isMobile = useIsMobile(); // hook: checks matchMedia (max-width: 767px)

// Desktop: standard shadcn-vue Table

// Mobile: stack of Cards

{isMobile ? (

&lt;div class="space-y-3"&gt;

{data.map((item) => (

&lt;Card key={item.id} class="p-4 hover:shadow-md transition-shadow"&gt;

{/\* Row 1: Title + Status badge \*/}

&lt;div class="flex items-start justify-between gap-3"&gt;

&lt;div class="min-w-0"&gt;

&lt;p class="font-medium text-sm truncate"&gt;{item.productName}&lt;/p&gt;

&lt;p class="font-mono text-xs text-muted-foreground mt-0.5"&gt;{item.serialNumber}&lt;/p&gt;

&lt;/div&gt;

&lt;StatusBadge status={item.status} /&gt;

&lt;/div&gt;

{/\* Row 2: Secondary info \*/}

&lt;div class="mt-3 grid grid-cols-2 gap-2 text-xs text-muted-foreground"&gt;

&lt;span&gt;{item.facilityName}&lt;/span&gt;

&lt;span class="text-right"&gt;{formatDate(item.date)}&lt;/span&gt;

&lt;/div&gt;

{/\* Row 3: Action button \*/}

&lt;Button variant="outline" size="sm" class="mt-3 w-full h-9" asChild&gt;

&lt;Link href={\`/\${module}/\${item.id}\`}&gt;

&lt;Eye class="h-4 w-4 mr-2" /&gt; Lihat Detail

&lt;/Link&gt;

&lt;/Button&gt;

&lt;/Card&gt;

))}

&lt;/div&gt;

) : (

&lt;DataTable columns={columns} data={data} /&gt;

)}

### 8.3 Navigation Switching

Desktop (lg+):

\- Fixed left sidebar (w-64) always visible

\- No bottom nav

Mobile/Tablet (< lg):

\- Bottom nav bar: fixed bottom, h-16, z-50, bg-background, border-t

\- 5 tabs: Home(Beranda) | Distribusi | Laporan | Maintenance | Lainnya

\- "Lainnya" opens Sheet (side=bottom, h-\[85vh\]) listing remaining modules

\- Sidebar accessible via hamburger (Menu icon) in TopBar → Sheet (side=left, w-64)

\- TopBar: h-14, Menu icon left, page title center, Bell + Avatar right

### 8.4 Touch Target Rules

Every interactive element on mobile must meet these minimums:

\- Buttons: min-h-\[44px\] min-w-\[44px\]

\- Nav tabs (bottom bar): h-16 (full height is the target)

\- Checkboxes & radio buttons: wrapped in a 44×44px touch area

\- Table row ⋮ menus: h-9 w-9 minimum (use size="sm" Button with icon only on mobile)

\- Links in lists: add py-3 to ensure sufficient tap area

\- DatePicker trigger: h-10 minimum

\- Switch: h-6 w-11 (shadcn-vue default meets this)

## 9. Form Design Rules

### 9.1 Form Layout

Single column always on mobile.

Two column grid (lg:grid-cols-2) on desktop for forms with many fields.

Group related fields visually with a subtle section header + Separator.

// Two-column form example:

&lt;div class="grid grid-cols-1 lg:grid-cols-2 gap-4"&gt;

&lt;FormField name="admin_name" ... /&gt;

&lt;FormField name="admin_phone" ... /&gt;

&lt;FormField name="admin_email" ... /&gt;

&lt;FormField name="jabatan" ... /&gt;

&lt;/div&gt;

// Spanning full width (for textarea, file upload, notes):

&lt;div class="lg:col-span-2"&gt;

&lt;FormField name="description" ... /&gt;

&lt;/div&gt;

### 9.2 Validation & Error Display

**Rules**
- Validate on blur for fields, on submit for form; revalidate changed fields on change after first submit/error.
- Show inline field error below the field; never tooltip-only. Preserve user input on failure.
- Disable submit while request is in-flight; show loading state on submit button.
- Map server/API errors to field errors when possible; otherwise show form-level error Alert + error toast.
- Use localized, specific messages (id/en). Do not expose raw server internals.

```tsx
<FormMessage class="text-xs text-destructive flex items-center gap-1 mt-1">
  <AlertCircle class="h-3 w-3 shrink-0" /> {message}
</FormMessage>

<Input class={cn(error && "border-destructive focus-visible:ring-destructive")} />

<FormLabel>
  Nama Admin <span class="text-destructive ml-0.5">*</span>
</FormLabel>

<p class="text-xs text-muted-foreground"><span class="text-destructive">*</span> Wajib diisi</p>
```

```ts
// Zod messages via i18n keys (id/en)
required: t('validation.required', { field })
min: t('validation.min', { field, min })
max: t('validation.max', { field, max })
invalid: t('validation.invalid', { field })
```

**Server failure pattern**: keep dialog/form open, preserve values, focus first invalid field, show inline/alert message, and fire error toast with retry action when applicable.

### 9.3 Form Section Headers

// Use this pattern to break long forms into logical sections:

&lt;div class="space-y-4"&gt;

&lt;div&gt;

&lt;h3 class="text-sm font-semibold text-foreground"&gt;Informasi Penerima&lt;/h3&gt;

&lt;p class="text-xs text-muted-foreground mt-0.5"&gt;

Isi dengan data orang yang menerima alat di fasilitas.

&lt;/p&gt;

&lt;/div&gt;

&lt;Separator /&gt;

&lt;div class="grid grid-cols-1 lg:grid-cols-2 gap-4"&gt;

{/\* fields \*/}

&lt;/div&gt;

&lt;/div&gt;

## 10. Interaction & Animation Rules

### 10.1 Motion Philosophy

Motion is functional: communicate state change, hierarchy, or feedback. No decorative/parallax/looping attention effects. Respect `prefers-reduced-motion`.

### 10.2 Duration & Easing

| Use | Duration | Easing / Motion |
|---|---:|---|
| Hover/focus/color | 120–150ms | `ease-out` / `transition-colors` |
| Button press / small UI | 100–150ms | subtle scale/opacity, no bounce |
| Dialog/Sheet/Drawer enter | 180–220ms | ease-out |
| Dialog/Sheet/Drawer exit | 150–180ms | ease-in |
| Toast enter/exit | 150–200ms | slide/fade, no overshoot |
| Skeleton shimmer | 1.5–2s | `animate-pulse` |

### 10.3 Component Motion

- **Dialog/AlertDialog**: fade + slight scale/slide; focus trap on open; return focus on close.
- **Sheet/Drawer**: slide from edge (bottom on mobile for action sheets/drawers, right/left for nav where specified); overlay fade.
- **Toast**: stack newest on top/right (desktop) or top center (mobile, if chosen); exit on dismiss/timeout; pause timer on hover/focus.
- **Collapse/accordion**: height/opacity transition, 200ms.

### 10.4 Loading & Optimistic Feedback

- Use skeletons matching final layout; never spinner overlay on existing table data.
- Optimistic updates only for reversible actions; on failure rollback and show error toast with retry.
- Undo-capable actions: show success toast with `Undo` for a short window (e.g. 5s) before final commit, or perform commit immediately and provide compensating undo API when safe.

### 10.5 Reduced Motion

```css
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { animation-duration: 0.01ms !important; transition-duration: 0.01ms !important; scroll-behavior: auto !important; }
}
```

## 11. Accessibility Rules

These rules are non-negotiable. Violating them blocks sprint completion.

1\. COLOR CONTRAST

All text on white/light backgrounds: minimum 4.5:1 ratio (WCAG AA)

\- text-foreground (#09090B) on white: (yes) passes

\- text-muted-foreground (#71717A) on white: (yes) passes (4.6:1)

\- text-brand-600 (#2E75B6) on white: (yes) passes (5.1:1)

\- white text on brand-900 (#1F4E79): (yes) passes (9.8:1)

Status badge text must pass 4.5:1 against its background color — all CONFIG values above meet this.

2\. FOCUS RINGS

All interactive elements must show focus-visible:ring-2 focus-visible:ring-ring

Never remove outline without providing an alternative focus indicator.

Test: Tab through every interactive element on every screen.

3\. ARIA LABELS

Icon-only buttons MUST have aria-label:

&lt;Button size="icon" aria-label="Refresh data"&gt;&lt;RefreshCw /&gt;&lt;/Button&gt;

&lt;Button size="icon" aria-label="More actions"&gt;&lt;MoreHorizontal /&gt;&lt;/Button&gt;

&lt;Button size="icon" aria-label="Tutup"&gt;&lt;X /&gt;&lt;/Button&gt;

4\. FORM LABELS

Every input/select/textarea must have &lt;FormLabel&gt; with htmlFor matching the field id.

Never use placeholder text as the sole label.

Error messages linked via aria-describedby.

5\. LIVE REGIONS

Notification bell count updates: wrap in &lt;span aria-live="polite" aria-atomic="true"&gt;

Toast messages: Sonner / vue-sonner handles aria-live automatically (yes)

6\. TOUCH TARGETS

Minimum 44×44px. See Section 8.4.

7\. REDUCED MOTION

Prefix all animations with motion-safe: to respect user preference:

class="motion-safe:animate-spin"

class="motion-safe:transition-colors duration-150"

8\. LANGUAGE

&lt;html lang="id"&gt; in root layout — mandatory for screen reader pronunciation.

9\. HEADINGS HIERARCHY

One &lt;h1&gt; per page (page title in PageHeader).

Card titles: &lt;h2&gt; or &lt;CardTitle&gt; (renders as &lt;h3&gt; in shadcn by default — override if needed).

Never skip heading levels.

10\. IMAGES & ICONS

Decorative icons: aria-hidden="true"

Informational icons: provide text alternative via aria-label or adjacent text

## 12. Copy & Microcopy Standards

### 12.1 Language Rules

All user-facing text must be available in Bahasa Indonesia and English via i18n keys.

No hardcoded language strings in components; buttons, form fields, table columns, navigation items,

toast message, empty state, or error message.

Exceptions (may remain unchanged across locales where appropriate):

\- Status badge labels that match the API value and are understood by Indonesian users:

"On Delivery", "On Progress" — these match what Field Engineer staff already use

\- Product/brand names: "Neonatal Straight Blade Laryngoscopes", "Infusion Pump"

\- Technical codes: serial numbers, product codes, ticket IDs, resi numbers

\- Document type names when matching government official document names:

"BASTO", "STTB", "BA Instalasi" (these are official abbreviations)

### 12.2 Button Label Standards

Primary action labels (verb + noun, imperative):

Masuk (Login)

Simpan (Save form)

Simpan Perubahan (Save changes — profile/settings)

Selesai (Complete/finish — wizard final step, modal confirm)

Buat Laporan (Create fault report)

Unduh (Download file)

Unggah (Upload file)

Selanjutnya (Next — wizard step)

Kembali (Back — wizard step, navigation)

Konfirmasi (Confirm — destructive alert dialog)

Batal (Cancel — any dismissible modal/dialog)

Coba Lagi (Retry — error state)

Perpanjang Sesi (Extend session — expiry warning toast action)

DO NOT USE:

"OK", "Submit", "Save", "Cancel", "Yes", "No", "Click here", "See more"

### 12.3 Toast / Feedback Message Templates

Use vue-sonner for non-blocking feedback. Toasts must be localized (id/en) and accessible (`aria-live`).

| Type | When | Example | Action |
|---|---|---|---|
| Success | Save/create/complete succeeded | "Data berhasil disimpan" / "Saved successfully" | Optional "View" |
| Error | Action failed, user can retry | "Gagal menyimpan data. Coba lagi." / "Failed to save. Try again." | `Retry` |
| Warning | Attention needed, non-blocking | "Sesi akan berakhir dalam 5 menit" / "Session expires in 5 minutes" | `Extend` |
| Info | Neutral status/queued sync | "Laporan disimpan sementara..." / "Report queued for sync..." | Optional |
| Undo | Reversible action just completed | "Item diarsipkan" / "Item archived" | `Undo` (5s) |

**Rules**
- No success toast for simple navigation/login/logout redirects unless useful.
- Error toast must be specific and actionable; keep form open and preserve input.
- Undo: only when truly reversible. If action is already committed server-side, call compensating undo API; if not safe, use confirm dialog instead of undo.
- Do not stack duplicate toasts for the same event.

### 12.4 Confirmation Dialog Copy

// Destructive action — format:

Title: "Konfirmasi \[Tindakan\]"

Description: "Tindakan ini tidak dapat dibatalkan. \[Penjelasan konsekuensi spesifik\]."

Cancel: "Batal"

Confirm: "\[Tindakan\]" (same verb as title, destructive red)

// Examples:

"Konfirmasi Hapus Pengguna"

"Pengguna ini akan dihapus secara permanen dan tidak dapat dipulihkan."

Cancel: "Batal" | Confirm: "Hapus Pengguna"

"Konfirmasi Penonaktifan Alat"

"Alat dengan serial TESTING-123456 akan ditandai sebagai Dinonaktifkan. Data historis tetap tersimpan."

Cancel: "Batal" | Confirm: "Nonaktifkan Alat"

## 13. Role-Specific UI Rules

### 13.1 What Each Role Sees (UI-Level Enforcement)

The backend enforces RLS (Row-Level Security). The frontend must ALSO hide unauthorized actions — not just disable them.

FACILITY_ADMIN:

\- Sees only own facility's data in all module lists

\- Create buttons: visible on Laporan Kendala only

\- Edit/action controls: visible only on Tanda Terima (Distribusi) and PM Checklist

\- Sidebar: all modules visible (read access everywhere)

\- Dashboard: single-facility overview

FIELD_ENGINEER:

\- Sees only assigned-facility records

\- Action controls: Hasil Instalasi, Hasil Uji Fungsi, Hasil Pelatihan, PM Checklist

\- Cannot create Distribusi, cannot respond to tickets

\- Sidebar: no User Management

PLATFORM_ADMIN:

\- Sees ALL facilities' data in all lists

\- Full create/edit/action across all modules

\- User Management and Log Audit menu items visible

\- Log Audit: can view/search/export immutable audit records

\- Dashboard: system-wide KPIs

DINAS_KESEHATAN:

\- Sees only facilities within their region (province/kab)

\- Zero create/edit/action buttons — read only

\- "+ Buat Laporan" button: hidden

\- "Checklist" button: hidden

\- All ⋮ menus: show only "Detail" option (no edit/action items)
\- Log Audit: no direct access by default (may be granted only via governed reporting/policy exception)

KEMENKES:

\- Sees all data (national scope)

\- Same as Dinas Kesehatan for UI — read only

\- Dashboard: national KPI view (different layout from other roles)

\- ASPAK Export button: visible (generates CSV download)
\- Log Audit: read-only access for governance/compliance review

### 13.2 Dashboard Layout per Role

FACILITY_ADMIN dashboard:

Row 1: 4 KPI cards — Active Equipment, Pending Delivery, Open Tickets, Upcoming PM (14 days)

Row 2 Left: Recent Fault Tickets (last 5, mini table)

Row 2 Right: PM Due Soon (list, with days-remaining chip)

FIELD_ENGINEER dashboard:

Row 1: 3 KPI cards — My Open Uji Fungsi, My Open Pelatihan, My PM Tasks

Row 2: Task list — sorted by due date, grouped by facility

PLATFORM_ADMIN dashboard:

Row 1: 4 KPI cards — Total Active Equipment %, Open SLA-breach Risk Tickets, Facilities with Overdue PM, Distributions This Month

Row 2 Left: Ticket SLA Performance bar chart (last 30 days)

Row 2 Right: Recent Activity feed (last 10 events across all facilities)

DINAS_KESEHATAN dashboard:

Row 1: 3 KPI cards — Regional Uptime %, Handover Completion %, Training Compliance %

Row 2: Facility ranking table — sorted by uptime % ascending (worst first)

Columns: Facility Name | Type | Uptime % (with mini progress bar) | Open Tickets | PM Compliance

KEMENKES dashboard:

Row 1: 4 large KPI cards — National Uptime %, Total Active Devices, Open Downtime Count, Facilities w/o Handover

Row 2: Regional comparison bar chart (Chart.js (vue-chartjs) BarChart, province-level uptime %)

Row 3: RPJMN Progress tracker — card per KPI with target vs actual progress bars

## 14. PWA & Offline UI Implementation

### 14.1 Offline Detection Composable

```ts
// composables/useOffline.ts
export function useOffline() {
  const isOffline = ref(!navigator.onLine)

  const handleOnline = () => { isOffline.value = false }
  const handleOffline = () => { isOffline.value = true }

  onMounted(() => {
    window.addEventListener('online', handleOnline)
    window.addEventListener('offline', handleOffline)
  })

  onUnmounted(() => {
    window.removeEventListener('online', handleOnline)
    window.removeEventListener('offline', handleOffline)
  })

  return { isOffline }
}
```

### 14.2 Offline Banner

```vue
<!-- components/ihss/OfflineBanner.vue -->
<script setup lang="ts">
import { X, WifiOff } from 'lucide-vue-next'

const { isOffline } = useOffline()
const dismissed = ref(false)

watch(isOffline, (offline) => {
  if (!offline) dismissed.value = false
})
</script>

<template>
  <div
    v-if="isOffline && !dismissed"
    class="sticky top-14 z-30 flex items-center gap-3 px-4 py-2.5 bg-amber-50 border-b border-amber-200 text-amber-800"
  >
    <WifiOff class="h-4 w-4 shrink-0" />
    <p class="text-sm font-medium flex-1">
      Anda sedang offline. Beberapa fitur mungkin tidak tersedia.
    </p>
    <button class="text-amber-600 hover:text-amber-800" aria-label="Tutup" @click="dismissed = true">
      <X class="h-4 w-4" />
    </button>
  </div>
</template>
```

### 14.3 Offline Queue Badge

// When offline and a form has been queued to sync:

// Show on mobile bottom nav "Laporan" tab:

```vue
<span
  v-if="queuedCount > 0"
  class="absolute -top-1 -right-1 h-5 w-5 rounded-full bg-amber-500 text-white text-xs font-bold flex items-center justify-center"
>
  {{ queuedCount > 9 ? '9+' : queuedCount }}
</span>
```

## 15. Notification Bell — Full Spec

// Notification types and their icons + colors:

const NOTIF_CONFIG = {

PM_DUE: { icon: Wrench, color: 'text-amber-500', bg: 'bg-amber-50' },

TICKET_CREATED: { icon: AlertCircle, color: 'text-blue-500', bg: 'bg-blue-50' },

TICKET_RESPONDED: { icon: MessageSquare, color: 'text-blue-500', bg: 'bg-blue-50' },

TICKET_RESOLVED: { icon: CheckCircle, color: 'text-green-500', bg: 'bg-green-50' },

SLA_BREACH: { icon: AlertTriangle, color: 'text-red-500', bg: 'bg-red-50' },

DELIVERY_ARRIVED: { icon: Package, color: 'text-blue-500', bg: 'bg-blue-50' },

HANDOVER_COMPLETE: { icon: ClipboardCheck, color: 'text-green-500', bg: 'bg-green-50' },

};

// Bell icon badge:

// Unread count > 0: absolute badge, bg-destructive, text-white, text-xs, rounded-full

// Count display: show actual number up to 9; show "9+" for ≥ 10 unread

// On new notification: brief animate-ping on the dot only (1 cycle)

// Popover panel:

// max-w-sm, max-h-\[420px\] overflow-y-auto

// Header row: "Notifikasi" (font-semibold) + "Tandai semua dibaca" (ghost xs button)

// Divider: Separator

// Notification list: divide-y divide-border

// Each notification item:

<div class={cn(

"flex gap-3 p-3 hover:bg-muted/50 cursor-pointer transition-colors",

!item.is_read && "border-l-2 border-primary bg-primary/5"

)}>

&lt;div class={cn("h-8 w-8 rounded-full flex items-center justify-center shrink-0 mt-0.5", config.bg)}&gt;

&lt;config.icon class={cn("h-4 w-4", config.color)} /&gt;

&lt;/div&gt;

&lt;div class="flex-1 min-w-0"&gt;

&lt;p class="text-sm font-medium text-foreground line-clamp-1"&gt;{item.title}&lt;/p&gt;

&lt;p class="text-xs text-muted-foreground line-clamp-2 mt-0.5"&gt;{item.body}&lt;/p&gt;

&lt;p class="text-xs text-muted-foreground mt-1"&gt;

{formatDistanceToNow(item.created_at, { locale: activeLocale==='en' ? enUS : id, addSuffix: true })}

// e.g.: "5 menit yang lalu", "2 jam yang lalu", "kemarin"

&lt;/p&gt;

&lt;/div&gt;

&lt;/div&gt;

// Footer: "Lihat semua notifikasi" link → /notifikasi (future full page)

## 16. Tailwind CSS v4 Configuration

Tailwind v4 is CSS-first. There is no `tailwind.config.js`. Design tokens live in `app/assets/css/main.css` and are exposed as utilities through `@theme`.

```css
/* app/assets/css/main.css */
@import "tailwindcss";
@import "tw-animate-css";

@custom-variant dark (&:is(.dark *));

:root {
  --background: oklch(1 0 0);
  --foreground: oklch(0.145 0 0);
  --primary: oklch(0.42 0.09 249);
  --primary-foreground: oklch(0.985 0 0);
  --muted: oklch(0.97 0 0);
  --muted-foreground: oklch(0.556 0 0);
  --border: oklch(0.922 0 0);
  --ring: oklch(0.708 0 0);
  --radius: 0.625rem;
  --sidebar-bg: #1F4E79;
  --sidebar-item-active-bg: #2E6DA4;
}

.dark {
  --background: oklch(0.145 0 0);
  --foreground: oklch(0.985 0 0);
  --primary: oklch(0.65 0.12 249);
  --primary-foreground: oklch(0.2 0 0);
  --muted: oklch(0.269 0 0);
  --muted-foreground: oklch(0.708 0 0);
  --border: oklch(1 0 0 / 12%);
}

@theme inline {
  --color-background: var(--background);
  --color-foreground: var(--foreground);
  --color-primary: var(--primary);
  --color-primary-foreground: var(--primary-foreground);
  --color-muted: var(--muted);
  --color-muted-foreground: var(--muted-foreground);
  --color-border: var(--border);
  --color-ring: var(--ring);
  --color-sidebar-bg: var(--sidebar-bg);
  --color-sidebar-active: var(--sidebar-item-active-bg);
  --radius-lg: var(--radius);
  --radius-md: calc(var(--radius) - 2px);
  --font-sans: "Geist", system-ui, sans-serif;
  --font-mono: "Geist Mono", monospace;
}

@layer base {
  * {
    @apply border-border outline-ring/50;
  }
  body {
    @apply bg-background text-foreground font-sans antialiased;
  }
}
```

`nuxt.config.ts`:

```ts
export default defineNuxtConfig({
  modules: ['@nuxt/fonts', '@vite-pwa/nuxt'],
  css: ['~/assets/css/main.css'],
})
```

Rules:

- Never reintroduce `tailwind.config.js` or `content` globs. Tailwind v4 detects content automatically.
- Use semantic tokens (`bg-background`, `text-muted-foreground`, `border-border`), never raw hex values in components.
- shadcn-vue components are generated against these variables; changing a variable updates every component.

## 17. Component Installation Checklist

Run these commands in order for a fresh IHSS Nuxt.js project:

\# 1. Create Nuxt.js project

npx nuxi@latest init ihss-platform --typescript --tailwind --eslint --app --src-dir=false --import-alias='@/\*'

\# 2. Initialize shadcn-vue

npx shadcn-vue@latest init

\# → Style: default | Base color: zinc | CSS variables: yes

\# 3. Install all required shadcn components

npx shadcn-vue@latest add alert alert-dialog avatar badge breadcrumb button

npx shadcn-vue@latest add calendar card checkbox collapsible command

npx shadcn-vue@latest add dialog dropdown-menu form input label

npx shadcn-vue@latest add pagination popover progress radio-group

npx shadcn-vue@latest add scroll-area select separator sheet skeleton

npx shadcn-vue@latest add switch table tabs textarea toggle tooltip

\# 4. Install additional dependencies

npm install sonner # Toast notifications

npm install @tanstack/vue-table # DataTable engine

npm install @tanstack/vue-query # Server state management

npm install @tanstack/vue-query-devtools # Dev-only

npm install vee-validate # Form management

npm install zod # Schema validation

npm install @vee-validate/zod # VeeValidate + Zod integration

npm install date-fns # Date formatting

npm install dexie # IndexedDB for offline

npm install @vite-pwa/nuxt # PWA / Service Worker

npm install vue-chartjs chart.js # Charts for dashboards

npm install lucide-vue-next # Icons (likely already installed)

\# 5. Configure fonts (Geist via @nuxt/fonts)

\# If not: npm install geist

## 18. File Naming Conventions

- Components: PascalCase `.vue` files → `StatusBadge.vue`, `KPICard.vue`, `PageHeader.vue`.
- Pages: Nuxt file-based routing in `app/pages/` → `app/pages/distribusi/index.vue`, `app/pages/distribusi/[id].vue`.
- Layouts: `app/layouts/default.vue`, `app/layouts/auth.vue`.
- Composables: camelCase with `use` prefix → `composables/useOffline.ts`, `composables/useAuth.ts`.
- Utilities: camelCase → `lib/formatDate.ts`, `lib/utils.ts`.
- Server API routes: `server/api/<module>/<action>.<method>.ts` → `server/api/tickets/create.post.ts`.
- Type definitions: `types/equipment.ts`, `types/ticket.ts`.
- shadcn-vue components: `app/components/ui/` (generated; do not edit by hand).
- IHSS components: `app/components/ihss/` (PascalCase).

## 19. Anti-Patterns — Never Do These

No Never use &lt;table&gt; without the shadcn-vue Table component wrapper

No Never use inline styles (style={{ }}) — use Tailwind classes only

Exception: dynamic values not expressible in Tailwind (e.g., chart colors from data)

No Never use px-\* and py-\* when p-\* covers both equally

No Never use text-gray-\* — use text-zinc-\* exclusively

No Never render a spinner overlay on top of a loaded table (use skeleton instead)

No Never use alert() or confirm() — use AlertDialog

No Never use window.location for navigation — use Nuxt router (useRouter / NuxtLink)

No Never make API calls directly in component bodies — use TanStack Query (Vue Query) hooks

No Never store sensitive data (JWT, passwords) in localStorage — use httpOnly cookies or sessionStorage with proper scope

No Never use Magic Numbers — define all spacing/timing as named tokens

No Never put more than 5 columns in a mobile table — either reflow to cards or use horizontal scroll

No Never use "Click here", "More", "See all" as link text — be descriptive

No Never add animation to form labels or input fields

No Never use a Dialog for multi-step flows longer than 3 steps — use a full page

No Never use purple anywhere in the brand palette — it is not in the IHSS color system

No Never use gradient backgrounds on any production screen

No Never display raw database values (UUIDs, ISO timestamps, raw enums) to users

No Never show a blank white screen during loading — always show skeleton or loading state

No Never close a modal after a destructive action without a success/error toast

No Never make a full-page redirect for form errors — show inline validation

## 20. Quick Reference Card

Primary brand color: #1F4E79 (sidebar, page headers, primary text)

Accent color: #2E75B6 (buttons, links, focus rings, active states)

Page background: #FAFAFA (zinc-50)

Card background: #FFFFFF (pure white)

Border color: #E4E4E7 (zinc-200)

Body text: #09090B (zinc-950)

Muted text: #71717A (zinc-500)

Primary font: Geist Sans — var(--font-geist-sans)

Monospace font: Geist Mono — var(--font-geist-mono)

Base font size: 14px (text-sm) for most UI; 16px for body content

Heading font size: 24px (text-2xl) for page titles

Base border radius: 8px (rounded-lg for cards; rounded-md for buttons/inputs)

Sidebar width: 256px (w-64) expanded; 64px (w-16) collapsed

TopBar height: 56px (h-14)

Bottom nav height: 64px (h-16) — mobile only

Mobile breakpoint: 1024px (lg:) for sidebar/bottom-nav switch; 768px (md:) for table/card reflow

Touch target minimum: 44×44px

File upload maximum: 5MB per file

Accepted upload formats: .pdf, .jpg, .jpeg, .png, .doc, .docx

Date format: locale-aware — id: "19 Des 2025" (`dd MMM yyyy`, locale id); en: "Dec 19, 2025" (`MMM dd, yyyy`, locale enUS)

Phone format display: "+62 812-3456-789"

Serial/code font: font-mono always

shadcn-vue base color: zinc

shadcn-vue style: default

shadcn-vue CSS vars: enabled


## 21. Theme & Localization

### 15.1 Dark Mode

- **Default**: light theme; respect `prefers-color-scheme` on first load; persist user choice.
- **Implementation**: use CSS variable tokens (`:root` / `.dark`) with Tailwind/shadcn-vue theming; toggle `dark` class on `<html>`.
- **Nuxt**: use `@nuxtjs/color-mode` (or equivalent) with `classSuffix: ''`, preference persisted.
- **Contrast**: verify WCAG AA contrast for text, status badges, charts, sidebar, and focus rings in both themes.
- **Charts**: Chart.js colors must read theme tokens/CSS vars; avoid hardcoded light-only palettes.

### 15.2 Bilingual (Bahasa Indonesia + English)

- **Locales**: `id` (default), `en` (secondary). Fallback to `id` for missing keys in dev warnings, but maintain complete key coverage.
- **Nuxt**: use `@nuxtjs/i18n`; store messages in `i18n/locales/id.json` and `i18n/locales/en.json`.
- **UI copy**: no hardcoded user-facing strings; use translation keys (`t('module.key')`).
- **HTML lang**: set `<html lang>` dynamically from active locale.
- **Formatting**: use locale-aware date/number formatting (`date-fns` locale or Intl). Keep serial numbers, codes, resi, and official document abbreviations as-is.
- **Validation/toasts**: localize Zod messages, empty states, toast messages, and confirmation dialogs.
- **Language toggle**: visible in TopBar/profile menu; persists preference; does not reset current route state unnecessarily.
