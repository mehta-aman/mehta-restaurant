-- Run in a disposable database with migration 010 installed.
BEGIN;
INSERT INTO customers (id, name, phone) VALUES ('test-khata-010','Test settlement','0000010010');
INSERT INTO ledger_entries (id,customer_id,type,amount,reference_type,reference_number,description)
VALUES ('khata-opening-010','test-khata-010','debit',100.25,'OPENING_BALANCE','OPEN-10','Test');
ALTER TABLE payments ADD CONSTRAINT khata_failure_fixture
  CHECK (reference_number IS DISTINCT FROM 'KHATA-FAIL-010') NOT VALID;
DO $$
DECLARE
  c CONSTANT text := 'test-khata-010';
  a jsonb;
  b jsonb;
BEGIN
  BEGIN
    PERFORM record_khata_settlement_v2(c,1,'cash','KHATA-FAIL-010','Cash');
    ASSERT false, 'fixture did not reject the payment';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  ASSERT NOT EXISTS (SELECT 1 FROM ledger_entries WHERE customer_id=c AND type='credit');
  ASSERT NOT EXISTS (SELECT 1 FROM customer_ledger WHERE customer_id=c);
  a := record_khata_settlement_v2(c,25.05,'bank_transfer','TX-1','Bank transfer');
  b := record_khata_settlement_v2(c,25.05,'bank_transfer','TX-1','Bank transfer');
  ASSERT a->>'entry_id' = b->>'entry_id' AND (b->>'idempotent_replay')::boolean;
  ASSERT (b->>'new_balance')::numeric = 75.20;
  ASSERT (SELECT count(*) FROM payments WHERE customer_id=c AND method='bank_transfer') = 1;
  ASSERT (SELECT count(*) FROM customer_ledger WHERE customer_id=c) = 1;
  ASSERT (SELECT count(*) FROM ledger_entries WHERE customer_id=c AND type='credit') = 1;
  ASSERT (SELECT count(*) FROM activity_logs WHERE entity_id=c) = 1;
  BEGIN
    PERFORM record_khata_settlement_v2(c,30,'bank_transfer','tx-1','Bank transfer');
    ASSERT false, 'conflicting reference accepted';
  EXCEPTION WHEN raise_exception THEN NULL;
  END;
  BEGIN
    PERFORM record_khata_settlement_v2(c,75.21,'cash','TX-2','Cash');
    ASSERT false, 'overpayment accepted';
  EXCEPTION WHEN raise_exception THEN NULL;
  END;
  a := record_khata_settlement_v2(c,75.20,'upi','TX-2','UPI');
  ASSERT (a->>'new_balance')::numeric = 0;
  ASSERT (SELECT count(*) FROM payments WHERE customer_id=c) = 2;
END;
$$;
ROLLBACK;
