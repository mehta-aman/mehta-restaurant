-- ==============================================================================
-- MEHTA RESTAURANT MANAGEMENT SYSTEM - MIGRATION 013
-- Staff Salary, Daily Attendance, Mid-Month Advances/Adjustments & Payroll Runs
-- ==============================================================================

-- 1. EXTEND STAFF PROFILES WITH COMPENSATION FIELDS
ALTER TABLE staff_profiles
  ADD COLUMN IF NOT EXISTS pay_type TEXT NOT NULL DEFAULT 'monthly'
    CHECK (pay_type IN ('monthly', 'daily', 'hourly')),
  ADD COLUMN IF NOT EXISTS base_salary NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS overtime_hourly_rate NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS joined_at TIMESTAMPTZ;

-- 2. STAFF ATTENDANCE TABLE (1 record per staff per calendar date)
CREATE TABLE IF NOT EXISTS staff_attendance (
  id TEXT PRIMARY KEY,
  staff_id TEXT NOT NULL,
  attendance_date DATE NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('present', 'halfDay', 'absent', 'paidLeave', 'weekOff')),
  shift_name TEXT NOT NULL DEFAULT 'Full Shift',
  hours_worked NUMERIC(5, 2) NOT NULL DEFAULT 10.00,
  overtime_hours NUMERIC(5, 2) NOT NULL DEFAULT 0.00,
  notes TEXT,
  marked_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (staff_id, attendance_date)
);

CREATE INDEX IF NOT EXISTS idx_staff_attendance_date ON staff_attendance (attendance_date DESC);
CREATE INDEX IF NOT EXISTS idx_staff_attendance_staff ON staff_attendance (staff_id, attendance_date);

-- 3. STAFF ADJUSTMENTS (Any-day advances / mid-month payouts, deductions, bonuses)
CREATE TABLE IF NOT EXISTS staff_adjustments (
  id TEXT PRIMARY KEY,
  staff_id TEXT NOT NULL,
  adjustment_type TEXT NOT NULL CHECK (adjustment_type IN ('advance', 'deduction', 'bonus')),
  amount NUMERIC(12, 2) NOT NULL CHECK (amount >= 0),
  adjustment_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  reason TEXT NOT NULL DEFAULT '',
  payment_mode TEXT NOT NULL DEFAULT 'cash' CHECK (payment_mode IN ('cash', 'upi', 'bank')),
  is_settled BOOLEAN NOT NULL DEFAULT false,
  settled_in_payroll_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_staff_adjustments_staff ON staff_adjustments (staff_id, adjustment_date DESC);
CREATE INDEX IF NOT EXISTS idx_staff_adjustments_settled ON staff_adjustments (is_settled, settled_in_payroll_id);

-- 4. STAFF PAYROLL RUNS (Monthly wage sheets & settled payouts)
CREATE TABLE IF NOT EXISTS staff_payroll_runs (
  id TEXT PRIMARY KEY,
  staff_id TEXT NOT NULL,
  staff_name TEXT NOT NULL,
  staff_role TEXT NOT NULL,
  period_month TEXT NOT NULL, -- YYYY-MM
  pay_type TEXT NOT NULL DEFAULT 'monthly',
  base_salary NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  total_days_in_period INT NOT NULL DEFAULT 30,
  present_days INT NOT NULL DEFAULT 0,
  half_days INT NOT NULL DEFAULT 0,
  absent_days INT NOT NULL DEFAULT 0,
  paid_leave_days INT NOT NULL DEFAULT 0,
  week_off_days INT NOT NULL DEFAULT 0,
  unmarked_days INT NOT NULL DEFAULT 0,
  total_hours_worked NUMERIC(8, 2) NOT NULL DEFAULT 0.00,
  overtime_hours NUMERIC(8, 2) NOT NULL DEFAULT 0.00,
  earned_base_pay NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  overtime_pay NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  bonus_amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  gross_pay NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  advance_recovery NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  deduction_amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  net_pay NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  carry_forward_advance NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'paid')),
  payment_mode TEXT NOT NULL DEFAULT 'cash' CHECK (payment_mode IN ('cash', 'upi', 'bank')),
  paid_at TIMESTAMPTZ,
  paid_by TEXT,
  transaction_ref TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (staff_id, period_month)
);

CREATE INDEX IF NOT EXISTS idx_staff_payroll_runs_month ON staff_payroll_runs (period_month DESC);

-- 5. RLS POLICIES
ALTER TABLE staff_attendance ENABLE ROW LEVEL SECURITY;
ALTER TABLE staff_adjustments ENABLE ROW LEVEL SECURITY;
ALTER TABLE staff_payroll_runs ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  DROP POLICY IF EXISTS "Public Access Staff Attendance" ON staff_attendance;
  CREATE POLICY "Public Access Staff Attendance" ON staff_attendance FOR ALL USING (true) WITH CHECK (true);

  DROP POLICY IF EXISTS "Public Access Staff Adjustments" ON staff_adjustments;
  CREATE POLICY "Public Access Staff Adjustments" ON staff_adjustments FOR ALL USING (true) WITH CHECK (true);

  DROP POLICY IF EXISTS "Public Access Staff Payroll Runs" ON staff_payroll_runs;
  CREATE POLICY "Public Access Staff Payroll Runs" ON staff_payroll_runs FOR ALL USING (true) WITH CHECK (true);
EXCEPTION WHEN OTHERS THEN NULL;
END $$;
