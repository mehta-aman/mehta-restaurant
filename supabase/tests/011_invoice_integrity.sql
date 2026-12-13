BEGIN;
DO $$
DECLARE
    payers JSONB := '[{"amount":33.33,"payment_mode":"UPI","is_paid":true},{"amount":33.33,"payment_mode":"Cash","is_paid":true},{"amount":33.34,"payment_mode":"Credit","is_paid":false}]';
    result JSONB;
    bill_no TEXT;
BEGIN
    FOR i IN 1..2 LOOP
        result := finalize_split_invoice('test-split-011','test-table',100,0,100,33.33,33.33,33.34,
            'Test split','0000000011',NULL,'[]',NULL,NULL,payers,'3 payers');
        ASSERT result->>'success'='true';
        bill_no := result->>'invoice_number';
    END LOOP;
    ASSERT (SELECT splits FROM invoices WHERE id='test-split-011')=payers;
    ASSERT (SELECT count(*) FROM payments WHERE invoice_id='test-split-011')=3;
    BEGIN
        PERFORM finalize_split_invoice('test-split-011','test-table',100,0,100,33.33,33.33,33.34,
            'Test split','0000000011',NULL,'[]',NULL,NULL,jsonb_set(payers,'{0,label}','"changed"'),'3 payers');
        ASSERT false, 'changed split accepted';
    EXCEPTION WHEN raise_exception THEN NULL;
    END;
    PERFORM void_invoice_transaction(bill_no,'Test');
    PERFORM void_invoice_transaction(bill_no,'Retry');
    ASSERT (SELECT count(*) FROM ledger_entries WHERE reference_number='VOID:' || bill_no)=1;
    ASSERT (SELECT count(*) FROM customer_ledger WHERE reference_number='VOID:' || bill_no)=1;
    ASSERT (SELECT void_reason FROM invoices WHERE id='test-split-011')='Test';
END;
$$;
ROLLBACK;
