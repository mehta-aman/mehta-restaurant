-- Migration 014: Fix menu_categories RLS, transactional collection RPCs, missing collection backfill,
-- and mismatched menu_items.category_id references for online Cloud Sync.
-- Safe and idempotent to run repeatedly in Supabase SQL Editor.

CREATE TABLE IF NOT EXISTS public.menu_categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT UNIQUE NOT NULL,
    display_order INT DEFAULT 0,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

ALTER TABLE public.menu_items
    ADD COLUMN IF NOT EXISTS category_id UUID REFERENCES public.menu_categories(id) ON DELETE SET NULL;

-- Backfill any active menu_items categories that do not yet exist in menu_categories
WITH missing_cats AS (
    SELECT DISTINCT ON (LOWER(TRIM(m.category)))
        TRIM(m.category) AS clean_name
    FROM public.menu_items m
    WHERE COALESCE(TRIM(m.category), '') <> ''
      AND NOT EXISTS (
          SELECT 1
          FROM public.menu_categories mc
          WHERE LOWER(TRIM(mc.name)) = LOWER(TRIM(m.category))
      )
    ORDER BY LOWER(TRIM(m.category)), m.name
),
base_order AS (
    SELECT COALESCE(MAX(display_order), -1) + 1 AS start_idx
    FROM public.menu_categories
)
INSERT INTO public.menu_categories (name, display_order, is_active)
SELECT
    mc.clean_name,
    b.start_idx + (ROW_NUMBER() OVER (ORDER BY mc.clean_name) - 1),
    true
FROM missing_cats mc
CROSS JOIN base_order b
ON CONFLICT (name) DO NOTHING;

-- Repair missing or mismatched category_id references on menu_items
UPDATE public.menu_items mi
SET category = mc.name,
    category_id = mc.id
FROM public.menu_categories mc
WHERE LOWER(TRIM(mi.category)) = LOWER(TRIM(mc.name))
  AND (mi.category_id IS DISTINCT FROM mc.id OR mi.category IS DISTINCT FROM mc.name);

-- Align menu_categories RLS with the app's PIN-based terminal access model
ALTER TABLE public.menu_categories ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public Access Menu Categories" ON public.menu_categories;
DROP POLICY IF EXISTS "categories_read_policy" ON public.menu_categories;
DROP POLICY IF EXISTS "categories_write_policy" ON public.menu_categories;
CREATE POLICY "Public Access Menu Categories"
    ON public.menu_categories FOR ALL
    USING (true)
    WITH CHECK (true);

CREATE OR REPLACE FUNCTION public.rename_menu_category(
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

    IF EXISTS (
        SELECT 1
        FROM public.menu_categories
        WHERE id <> p_category_id AND LOWER(TRIM(name)) = LOWER(v_new_name)
    ) THEN
        RETURN jsonb_build_object('success', false, 'message', 'Another collection with that name already exists.');
    END IF;

    UPDATE public.menu_categories SET name = v_new_name WHERE id = p_category_id;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'message', 'Collection not found.');
    END IF;

    UPDATE public.menu_items
    SET category = v_new_name,
        category_id = p_category_id,
        updated_at = NOW()
    WHERE LOWER(TRIM(category)) = LOWER(TRIM(COALESCE(p_old_name, '')))
       OR category_id = p_category_id;

    RETURN jsonb_build_object('success', true, 'name', v_new_name);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_menu_category_and_reassign(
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
    v_resolved_name TEXT;
BEGIN
    IF v_target <> '' THEN
        SELECT id, name
        INTO v_target_id, v_resolved_name
        FROM public.menu_categories
        WHERE id <> p_category_id AND LOWER(TRIM(name)) = LOWER(v_target)
        LIMIT 1;

        UPDATE public.menu_items
        SET category = COALESCE(v_resolved_name, v_target),
            category_id = v_target_id,
            updated_at = NOW()
        WHERE LOWER(TRIM(category)) = LOWER(TRIM(COALESCE(p_old_name, '')))
           OR category_id = p_category_id;
    ELSE
        UPDATE public.menu_items
        SET category_id = NULL,
            updated_at = NOW()
        WHERE category_id = p_category_id;
    END IF;

    DELETE FROM public.menu_categories WHERE id = p_category_id;
    RETURN jsonb_build_object('success', true);
END;
$$;

GRANT EXECUTE ON FUNCTION public.rename_menu_category(UUID, TEXT, TEXT) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.delete_menu_category_and_reassign(UUID, TEXT, TEXT) TO anon, authenticated, service_role;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND tablename = 'menu_categories'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.menu_categories;
    END IF;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

NOTIFY pgrst, 'reload schema';
