-- ==============================================================================
-- MEHTA RESTAURANT MANAGEMENT SYSTEM - MIGRATION 016
-- Staff KYC & Terminal Access + Owner Role Dashboard Rules + Guest Call Waiter
-- ==============================================================================

-- 1. STAFF PROFILES KYC, PERSONAL INFO & TERMINAL ACCESS FLAG
ALTER TABLE public.staff_profiles
  ADD COLUMN IF NOT EXISTS has_terminal_access BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS designation TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS aadhaar_number TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS residential_address TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS emergency_contact TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS notes TEXT NOT NULL DEFAULT '';

-- Make non-dashboard helpers non-terminal by default if already seeded
UPDATE public.staff_profiles
  SET has_terminal_access = false
  WHERE staff_code IN ('s5', 's6', 's7', 's8')
     OR LOWER(COALESCE(full_name, '')) LIKE '%helper%';

-- 2. RESTAURANT SETTINGS: DYNAMIC OWNER-CONFIGURED DASHBOARD RULES JSONB
ALTER TABLE public.restaurant_settings
  ADD COLUMN IF NOT EXISTS role_permissions JSONB NOT NULL DEFAULT '{}'::jsonb;

-- 3. GUEST CALL WAITER ALERTS (Cross-Dashboard Real-Time Notification)
CREATE TABLE IF NOT EXISTS public.waiter_calls (
  id TEXT PRIMARY KEY,
  table_number TEXT NOT NULL,
  table_name TEXT NOT NULL DEFAULT '',
  section TEXT NOT NULL DEFAULT '',
  reason TEXT NOT NULL DEFAULT 'Need Waiter',
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'acknowledged', 'completed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  acknowledged_by TEXT,
  acknowledged_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_waiter_calls_status_created
  ON public.waiter_calls (status, created_at DESC);

ALTER TABLE public.waiter_calls ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public Access Waiter Calls" ON public.waiter_calls;
CREATE POLICY "Public Access Waiter Calls"
  ON public.waiter_calls FOR ALL
  USING (true)
  WITH CHECK (true);

-- Ensure Realtime broadcasts waiter_calls inserts/updates if publication exists
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.waiter_calls;
    EXCEPTION WHEN duplicate_object THEN
      NULL;
    END;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
