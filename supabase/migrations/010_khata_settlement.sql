-- Apply after 003. Preserve the existing RPC signature and execution grants.
CREATE OR REPLACE FUNCTION public.record_khata_settlement(
    p_customer_id TEXT, p_amount NUMERIC, p_payment_method TEXT DEFAULT 'cash',
    p_reference_number TEXT DEFAULT NULL, p_description TEXT DEFAULT 'Khata Repayment',
    p_staff_id UUID DEFAULT NULL
) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_ref TEXT := btrim(p_reference_number);
    v_mode TEXT := lower(btrim(p_payment_method));
    v_balance NUMERIC;
    v_entry public.ledger_entries%ROWTYPE;
    v_replay BOOLEAN;
BEGIN
    IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 99999999.99 OR
       round(p_amount, 2) <> p_amount OR coalesce(v_ref, '') = '' OR
       coalesce(v_mode, '') NOT IN ('upi','cash','bank_transfer','cheque') THEN
        RAISE EXCEPTION 'Invalid settlement details';
    END IF;

    -- Serialize settlement decisions for one customer. The app reads ledger_entries,
    -- including opening balances and manual bills that may only exist there.
    PERFORM 1 FROM public.customers WHERE id = p_customer_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Unknown customer'; END IF;
    SELECT coalesce(sum(CASE WHEN type = 'debit' THEN amount ELSE -amount END), 0)
      INTO v_balance FROM public.ledger_entries WHERE customer_id = p_customer_id;

    SELECT * INTO v_entry FROM public.ledger_entries
      WHERE customer_id = p_customer_id AND reference_type = 'PAYMENT'
        AND lower(btrim(reference_number)) = lower(v_ref)
      ORDER BY date DESC LIMIT 1;
    v_replay := FOUND;
    IF v_replay THEN
        IF v_entry.type <> 'credit' OR v_entry.amount <> p_amount OR
           v_entry.description IS DISTINCT FROM p_description OR NOT EXISTS (
              SELECT 1 FROM public.payments WHERE customer_id = p_customer_id
                AND reference_number = v_entry.reference_number AND amount = p_amount
                AND method = CASE WHEN v_mode = 'cheque' THEN 'other' ELSE v_mode END
           ) THEN RAISE EXCEPTION 'Conflicting payment reference'; END IF;
    ELSE
        IF EXISTS (SELECT 1 FROM public.customer_ledger WHERE customer_id = p_customer_id
                   AND reference_type = 'PAYMENT' AND lower(btrim(reference_number)) = lower(v_ref))
        THEN RAISE EXCEPTION 'Prior settlement needs reconciliation'; END IF;
        IF p_amount > v_balance THEN RAISE EXCEPTION 'Payment exceeds outstanding balance'; END IF;
        INSERT INTO public.ledger_entries
          (id, customer_id, type, amount, reference_type, reference_number, description, date)
          VALUES ('l_' || gen_random_uuid()::text, p_customer_id, 'credit', p_amount,
                  'PAYMENT', v_ref, p_description, now()) RETURNING * INTO v_entry;
        INSERT INTO public.customer_ledger
          (customer_id, entry_type, amount, reference_type, reference_number, description)
          VALUES (p_customer_id, 'credit', p_amount, 'PAYMENT', v_ref, p_description);
        INSERT INTO public.payments (customer_id, amount, method, reference_number, notes)
          VALUES (p_customer_id, p_amount, CASE WHEN v_mode = 'cheque' THEN 'other' ELSE v_mode END,
                  v_ref, p_description);
        INSERT INTO public.activity_logs (user_id, action, entity_name, entity_id, details)
          VALUES (p_staff_id, 'KHATA_SETTLEMENT', 'customers', p_customer_id,
                  jsonb_build_object('amount', p_amount, 'method', v_mode, 'reference', v_ref));
        v_balance := v_balance - p_amount;
    END IF;
    RETURN jsonb_build_object('success', true, 'customer_id', p_customer_id,
      'amount_settled', p_amount, 'reference_number', v_entry.reference_number,
      'new_balance', v_balance, 'entry_id', v_entry.id, 'date', v_entry.date,
      'idempotent_replay', v_replay);
END;
$$;

-- Versioned entry point keeps new clients from invoking a pre-migration server.
-- Invoker rights retain the caller's permission requirements on the original RPC.
CREATE OR REPLACE FUNCTION public.record_khata_settlement_v2(
    p_customer_id TEXT, p_amount NUMERIC, p_payment_method TEXT,
    p_reference_number TEXT, p_description TEXT
) RETURNS JSONB LANGUAGE sql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
    SELECT public.record_khata_settlement($1, $2, $3, $4, $5, NULL::uuid);
$$;
