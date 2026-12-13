-- Migration 015: Ensure restaurant_settings has all dynamic settings columns,
-- open terminal RLS policy, and save_restaurant_settings RPC.
CREATE TABLE IF NOT EXISTS public.restaurant_settings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    restaurant_name TEXT DEFAULT 'Mehta Restaurant & Sweets',
    tagline TEXT DEFAULT 'Since 1955 • Pure Veg Restaurant & Sweets',
    address TEXT DEFAULT 'Main Road, Station Road Market',
    phone TEXT DEFAULT '+91 98290 12345',
    email TEXT DEFAULT '',
    gstin TEXT DEFAULT '',
    gst_enabled BOOLEAN DEFAULT false,
    tax_rate NUMERIC DEFAULT 5.0,
    service_charge_rate NUMERIC DEFAULT 0.0,
    invoice_prefix TEXT DEFAULT 'MR-',
    next_invoice_number INT DEFAULT 1001,
    upi_id TEXT DEFAULT 'mehtarestaurant@okhdfcbank',
    upi_payee_name TEXT DEFAULT 'Mehta Restaurant',
    inventory_tracking_enabled BOOLEAN DEFAULT false,
    receipt_footer_note TEXT DEFAULT 'Thank you! Visit Again.',
    thermal_paper_width INT DEFAULT 80,
    auto_print_receipt BOOLEAN DEFAULT false,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

ALTER TABLE public.restaurant_settings
    ADD COLUMN IF NOT EXISTS tagline TEXT DEFAULT 'Since 1955 • Pure Veg Restaurant & Sweets',
    ADD COLUMN IF NOT EXISTS email TEXT DEFAULT '',
    ADD COLUMN IF NOT EXISTS service_charge_rate NUMERIC DEFAULT 0.0,
    ADD COLUMN IF NOT EXISTS receipt_footer_note TEXT DEFAULT 'Thank you! Visit Again.',
    ADD COLUMN IF NOT EXISTS thermal_paper_width INT DEFAULT 80,
    ADD COLUMN IF NOT EXISTS auto_print_receipt BOOLEAN DEFAULT false;

ALTER TABLE public.restaurant_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public Access Settings" ON public.restaurant_settings;
DROP POLICY IF EXISTS "Public Access Restaurant Settings" ON public.restaurant_settings;
DROP POLICY IF EXISTS "settings_read_policy" ON public.restaurant_settings;
DROP POLICY IF EXISTS "settings_write_policy" ON public.restaurant_settings;
CREATE POLICY "Public Access Restaurant Settings"
    ON public.restaurant_settings FOR ALL
    USING (true)
    WITH CHECK (true);

CREATE OR REPLACE FUNCTION public.save_restaurant_settings(
    p_restaurant_name TEXT DEFAULT NULL,
    p_address TEXT DEFAULT NULL,
    p_phone TEXT DEFAULT NULL,
    p_gstin TEXT DEFAULT NULL,
    p_gst_enabled BOOLEAN DEFAULT NULL,
    p_tax_rate NUMERIC DEFAULT NULL,
    p_invoice_prefix TEXT DEFAULT NULL,
    p_next_invoice_number INT DEFAULT NULL,
    p_upi_id TEXT DEFAULT NULL,
    p_upi_payee_name TEXT DEFAULT NULL,
    p_inventory_tracking_enabled BOOLEAN DEFAULT NULL,
    p_tagline TEXT DEFAULT NULL,
    p_email TEXT DEFAULT NULL,
    p_receipt_footer_note TEXT DEFAULT NULL,
    p_thermal_paper_width INT DEFAULT NULL,
    p_service_charge_rate NUMERIC DEFAULT NULL,
    p_auto_print_receipt BOOLEAN DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_id UUID;
BEGIN
    SELECT id INTO v_id FROM public.restaurant_settings ORDER BY updated_at DESC LIMIT 1;

    IF v_id IS NULL THEN
        INSERT INTO public.restaurant_settings (
            restaurant_name, tagline, address, phone, email, gstin,
            gst_enabled, tax_rate, service_charge_rate, invoice_prefix,
            next_invoice_number, upi_id, upi_payee_name, inventory_tracking_enabled,
            receipt_footer_note, thermal_paper_width, auto_print_receipt, updated_at
        ) VALUES (
            COALESCE(p_restaurant_name, 'Mehta Restaurant'),
            COALESCE(p_tagline, 'Since 1955 • Pure Veg Restaurant & Sweets'),
            COALESCE(p_address, ''),
            COALESCE(p_phone, ''),
            COALESCE(p_email, ''),
            COALESCE(p_gstin, ''),
            COALESCE(p_gst_enabled, false),
            COALESCE(p_tax_rate, 5.0),
            COALESCE(p_service_charge_rate, 0.0),
            COALESCE(p_invoice_prefix, 'MR-'),
            COALESCE(p_next_invoice_number, 1001),
            COALESCE(p_upi_id, ''),
            COALESCE(p_upi_payee_name, 'Mehta Restaurant'),
            COALESCE(p_inventory_tracking_enabled, false),
            COALESCE(p_receipt_footer_note, 'Thank you! Visit Again.'),
            COALESCE(p_thermal_paper_width, 80),
            COALESCE(p_auto_print_receipt, false),
            NOW()
        ) RETURNING id INTO v_id;
    ELSE
        UPDATE public.restaurant_settings
        SET restaurant_name = COALESCE(p_restaurant_name, restaurant_name),
            tagline = COALESCE(p_tagline, tagline),
            address = COALESCE(p_address, address),
            phone = COALESCE(p_phone, phone),
            email = COALESCE(p_email, email),
            gstin = COALESCE(p_gstin, gstin),
            gst_enabled = COALESCE(p_gst_enabled, gst_enabled),
            tax_rate = COALESCE(p_tax_rate, tax_rate),
            service_charge_rate = COALESCE(p_service_charge_rate, service_charge_rate),
            invoice_prefix = COALESCE(p_invoice_prefix, invoice_prefix),
            next_invoice_number = COALESCE(p_next_invoice_number, next_invoice_number),
            upi_id = COALESCE(p_upi_id, upi_id),
            upi_payee_name = COALESCE(p_upi_payee_name, upi_payee_name),
            inventory_tracking_enabled = COALESCE(p_inventory_tracking_enabled, inventory_tracking_enabled),
            receipt_footer_note = COALESCE(p_receipt_footer_note, receipt_footer_note),
            thermal_paper_width = COALESCE(p_thermal_paper_width, thermal_paper_width),
            auto_print_receipt = COALESCE(p_auto_print_receipt, auto_print_receipt),
            updated_at = NOW()
        WHERE id = v_id;
    END IF;

    RETURN jsonb_build_object('success', true, 'id', v_id);
END;
$$;

GRANT EXECUTE ON FUNCTION public.save_restaurant_settings(
    TEXT, TEXT, TEXT, TEXT, BOOLEAN, NUMERIC, TEXT, INT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, TEXT, INT, NUMERIC, BOOLEAN
) TO anon, authenticated, service_role;

NOTIFY pgrst, 'reload schema';
