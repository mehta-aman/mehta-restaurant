-- ==============================================================================
-- MEHTA RESTAURANT MANAGEMENT SYSTEM - MIGRATION 009
-- Manageable Menu Collections (Categories), Cascading Rename & Reassign Delete
-- Target Database: mehta-restaurant (PostgreSQL / Supabase)
-- ==============================================================================

-- 1. ENSURE MENU_CATEGORIES TABLE EXISTS
CREATE TABLE IF NOT EXISTS menu_categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL UNIQUE,
    display_order INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE menu_items
    ADD COLUMN IF NOT EXISTS category_id UUID REFERENCES menu_categories(id) ON DELETE SET NULL;

-- Backfill menu_categories from existing menu_items.category values
INSERT INTO menu_categories (name, display_order)
SELECT DISTINCT TRIM(category), 100
FROM menu_items
WHERE TRIM(COALESCE(category, '')) <> ''
ON CONFLICT (name) DO NOTHING;

-- 2. ATOMIC RENAME MENU COLLECTION RPC (UPDATES BOTH MENU_CATEGORIES AND MENU_ITEMS)
CREATE OR REPLACE FUNCTION rename_menu_category(
    p_category_id UUID,
    p_old_name TEXT,
    p_new_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_new_name TEXT := TRIM(COALESCE(p_new_name, ''));
BEGIN
    IF v_new_name = '' THEN
        RETURN jsonb_build_object('success', false, 'message', 'New collection name cannot be empty.');
    END IF;

    UPDATE menu_categories
    SET name = v_new_name
    WHERE id = p_category_id;

    UPDATE menu_items
    SET category = v_new_name,
        category_id = p_category_id,
        updated_at = NOW()
    WHERE LOWER(TRIM(category)) = LOWER(TRIM(p_old_name))
       OR category_id = p_category_id;

    RETURN jsonb_build_object('success', true, 'name', v_new_name);
END;
$$;

-- 3. ATOMIC DELETE MENU COLLECTION + REASSIGN ITEMS RPC
CREATE OR REPLACE FUNCTION delete_menu_category_and_reassign(
    p_category_id UUID,
    p_old_name TEXT,
    p_target_category TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_target TEXT := TRIM(COALESCE(p_target_category, ''));
    v_target_id UUID;
BEGIN
    IF v_target <> '' THEN
        SELECT id INTO v_target_id
        FROM menu_categories
        WHERE LOWER(TRIM(name)) = LOWER(v_target)
        LIMIT 1;

        UPDATE menu_items
        SET category = v_target,
            category_id = v_target_id,
            updated_at = NOW()
        WHERE LOWER(TRIM(category)) = LOWER(TRIM(p_old_name))
           OR category_id = p_category_id;
    END IF;

    DELETE FROM menu_categories WHERE id = p_category_id;

    RETURN jsonb_build_object('success', true);
END;
$$;

GRANT EXECUTE ON FUNCTION rename_menu_category(UUID, TEXT, TEXT) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION delete_menu_category_and_reassign(UUID, TEXT, TEXT) TO anon, authenticated, service_role;

-- 4. RLS POLICIES FOR TERMINAL POS CLIENT SYNC
DO $$
BEGIN
    ALTER TABLE menu_categories ENABLE ROW LEVEL SECURITY;
    DROP POLICY IF EXISTS "Public Access Menu Categories" ON menu_categories;
    DROP POLICY IF EXISTS "categories_read_policy" ON menu_categories;
    DROP POLICY IF EXISTS "categories_write_policy" ON menu_categories;
    CREATE POLICY "Public Access Menu Categories" ON menu_categories FOR ALL USING (true) WITH CHECK (true);
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

-- 5. REALTIME BROADCASTING FOR MENU_CATEGORIES
DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE menu_categories;
EXCEPTION WHEN duplicate_object THEN
    NULL;
WHEN OTHERS THEN
    NULL;
END $$;
