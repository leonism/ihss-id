-- Phase 4E-01: add a distinct notification type for completed PM cycles.
-- Keep enum evolution separate from functions that consume the new value so
-- PostgreSQL can commit the enum value before the next migration uses it.
ALTER TYPE public.notif_type ADD VALUE IF NOT EXISTS 'PM_COMPLETED';
