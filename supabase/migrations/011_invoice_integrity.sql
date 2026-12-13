-- Requires migrations 003 and 007. Save split details in the checkout transaction.
CREATE OR REPLACE FUNCTION public.finalize_split_invoice(
    p_idempotency_key TEXT, p_table_number TEXT, p_subtotal NUMERIC,
    p_tax_amount NUMERIC, p_grand_total NUMERIC, p_cash_paid NUMERIC,
    p_upi_paid NUMERIC, p_credit_amount NUMERIC, p_customer_name TEXT,
    p_customer_phone TEXT, p_customer_id TEXT, p_items JSONB,
    p_upi_reference TEXT, p_staff_id UUID, p_splits JSONB, p_split_summary TEXT
) RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    result JSONB;
    cash NUMERIC;
    upi NUMERIC;
    credit NUMERIC;
BEGIN
    IF p_splits IS NULL OR jsonb_typeof(p_splits) <> 'array' OR jsonb_array_length(p_splits) < 2
       OR EXISTS (SELECT 1 FROM jsonb_array_elements(p_splits) s
          WHERE coalesce(s->>'payment_mode','') NOT IN ('Cash','UPI','Credit')
             OR coalesce((s->>'amount')::numeric,0) <= 0
             OR round((s->>'amount')::numeric,2) <> (s->>'amount')::numeric
             OR (s->>'payment_mode' <> 'Credit' AND s->>'is_paid' IS DISTINCT FROM 'true'))
    THEN RAISE EXCEPTION 'Invalid payer details'; END IF;
    SELECT coalesce(sum(amount) FILTER (WHERE payment_mode='Cash'),0),
           coalesce(sum(amount) FILTER (WHERE payment_mode='UPI'),0),
           coalesce(sum(amount) FILTER (WHERE payment_mode='Credit'),0)
      INTO cash, upi, credit FROM jsonb_to_recordset(p_splits) AS t(amount numeric,payment_mode text);
    IF cash IS DISTINCT FROM round(p_cash_paid,2) OR upi IS DISTINCT FROM round(p_upi_paid,2)
       OR credit IS DISTINCT FROM round(p_credit_amount,2)
       OR cash + upi + credit IS DISTINCT FROM p_grand_total
    THEN RAISE EXCEPTION 'Payer totals do not match invoice'; END IF;
    result := public.finalize_invoice_transaction(p_idempotency_key,p_table_number,p_subtotal,
        p_tax_amount,p_grand_total,cash,upi,credit,p_customer_name,p_customer_phone,
        p_customer_id,p_items,p_upi_reference,p_staff_id);
    IF result->>'success' IS DISTINCT FROM 'true' THEN RETURN result; END IF;
    IF result->>'idempotent_replay' = 'true' THEN
        IF NOT EXISTS (SELECT 1 FROM public.invoices WHERE id=p_idempotency_key AND splits=p_splits)
        THEN RAISE EXCEPTION 'Split details changed since checkout'; END IF;
    ELSE
        UPDATE public.invoices SET splits=p_splits, split_summary=p_split_summary
          WHERE id=p_idempotency_key;
        IF NOT FOUND THEN RAISE EXCEPTION 'Split save failed'; END IF;
    END IF;
    RETURN result;
END;
$$;

-- Lock the invoice before cancellation and reverse the original debit only once.
CREATE OR REPLACE FUNCTION public.void_invoice_transaction(
    p_invoice_number TEXT, p_reason TEXT DEFAULT 'Voided by Management', p_staff_id UUID DEFAULT NULL
) RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    bill public.invoices%ROWTYPE;
    customer TEXT;
BEGIN
    SELECT * INTO bill FROM public.invoices WHERE invoice_number=p_invoice_number FOR UPDATE;
    IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'message','Invoice missing'); END IF;
    IF bill.is_voided THEN
        RETURN jsonb_build_object('success',true,'invoice_number',p_invoice_number,'idempotent_replay',true);
    END IF;
    IF bill.credit_amount > 0 THEN
        SELECT customer_id INTO STRICT customer FROM public.ledger_entries
          WHERE reference_type='INVOICE' AND reference_number=p_invoice_number AND type='debit'
            AND amount=bill.credit_amount;
        INSERT INTO public.customer_ledger(customer_id,entry_type,amount,reference_type,reference_number,description)
          VALUES(customer,'credit',bill.credit_amount,'VOID_REVERSAL','VOID:' || p_invoice_number,p_reason);
        INSERT INTO public.ledger_entries(id,customer_id,type,amount,reference_type,reference_number,description,date)
          VALUES('l_' || gen_random_uuid()::text,customer,'credit',bill.credit_amount,
                 'VOID_REVERSAL','VOID:' || p_invoice_number,p_reason,now());
    END IF;
    UPDATE public.invoices SET is_voided=true,void_reason=p_reason WHERE id=bill.id;
    INSERT INTO public.activity_logs(user_id,action,entity_name,entity_id,details)
      VALUES(p_staff_id,'VOID_INVOICE','invoices',bill.id,jsonb_build_object(
          'invoice_number',p_invoice_number,'reason',p_reason,'grand_total',bill.grand_total,
          'credit_reversed',bill.credit_amount));
    RETURN jsonb_build_object('success',true,'invoice_number',p_invoice_number);
END;
$$;
