# Mehta Restaurant Management System review
12 December 2026 · Local Flutter working tree, including pending changes

The README identifies this project as MRMS. Its connection to the requested MSC project remains unconfirmed. This review covers the build, checkout, invoice and ledger persistence, payroll calculations and deployment workflow. It does not establish production behavior, security assurance or exhaustive coverage. No live services were tested. SQL references describe the checked-in migration.

## Release decision

Hold this revision until it compiles. Before relying on checkout, prove that a failed or retried sale preserves the order and produces exactly one invoice and one applicable customer debit.

## Verification

- `flutter analyze --no-pub` reported one error.
- `flutter test --no-pub -r expanded` passed 99 tests. One file failed to load. Its smoke assertion never ran.
- The remaining findings come from source review. The checks below are proposed regression tests.

Paths below use Billing for lib/features/billing/billing_dialog.dart, Provider for lib/providers/restaurant_provider.dart, Service for lib/services/supabase_service.dart and SQL for supabase/migrations/003_financial_rpcs.sql.

## Blocker

**01 · Application compilation fails.** lib/main.dart line 534 passes backgroundColor to BoxDecoration. The installed Flutter SDK expects color. This also prevents test/widget_test.dart from loading. Correct the argument and rerun both commands before assessing the smoke test.

## High priority

**02 · Checkout discards the order before confirmation.** Billing lines 903–940 and Provider lines 1416–1421 start a save without awaiting its result, decrement stock when enabled, release the table and remove the order. A failed save can leave a receipt without a durable invoice. Await confirmation or persist a recoverable pending sale. Simulate a failed save and verify order, table and stock survive a restart consistently.

**03 · Receipt and database numbers can diverge.** Provider lines 76–80 use an in-memory counter and configurable prefix. SQL lines 94–108 independently allocate an MR number. Service lines 750–767 discard the returned number. Use the committed number for receipts, ledger links and voids. Test simultaneous sales from two terminals and compare printed numbers with refreshed history.

**04 · Credit can be posted twice.** Billing lines 912–926 and Provider lines 1266–1271 initiate a separate debit while SQL lines 144–162 also write the customer ledger. Service lines 560–575 check before inserting, which can miss an in-flight transaction or a different invoice number. Actual duplication depends on timing and database constraints. Use one transaction keyed by invoice ID. Test a delayed response and retry, then verify the balance increased exactly once.

**05 · Split credit can disappear from the local ledger.** Billing lines 58, 870–874 and 912–919 calculate netCredit from payer choices but gate the debit on the ordinary credit field. Leave that field at zero and assign one split to credit. The local debit is skipped, even if the server later supplies it. Derive the displayed ledger from the confirmed result. Verify mixed payments before and after refresh.

**06 · Database failures trigger a partial alternative save.** Service lines 748–808 attempt a direct invoice upsert on any transaction exception. This does not reproduce all related writes in SQL lines 99–194. Distinguish rejection from uncertain completion and reconcile using the same sale ID. Test a rejected transaction and a timeout after commit. Neither should create partial or duplicate records.

**07 · Failed voids and deletions change displayed totals.** Provider lines 1430–1469 alter local history before receiving the server result and do not restore it on failure. Reports exclude voided sales at lib/features/reports/reports_screen.dart line 48. Apply the change on success or restore the prior state. Test failed single, bulk and clear-all operations with fixtures and verify totals remain unchanged.

## Medium priority

**08 · Quick payment buttons round away paise.** lib/models/models.dart lines 230–231 allow fractional totals. Billing lines 57, 88, 386–409 and 432 round to whole rupees despite a balance tolerance below ₹0.01. For ₹105.25, Full UPI fills ₹105 and completion stays disabled. Preserve paise through entry and confirmation. Test ₹105.25 and ₹105.75 with each method.

**09 · Split details are omitted from the primary save.** Service lines 750–766 send no payer breakdown. Only the fallback at lines 785 onward includes splits. SQL lines 99–108 omit them. Persist and reload payer details in the transaction. Verify that a ₹100 three-way split retains ₹33.33, ₹33.33 and ₹33.34 and each payment method after restart.

**10 · Deployment lacks an automated test gate.** .github/workflows/firebase-hosting-merge.yml builds and deploys on master without running analysis or tests in that job. Compilation would catch issue 01, but passing compilation alone cannot detect behavioral regressions. Require both checks before deployment and verify a deliberately failing test blocks the deploy job in a disposable branch.

## Payroll under development

No caller or test for PayrollCalculator was found in lib or test. These are calculator risks, with no demonstrated effect on live wages.

**11 · Repeated attendance rows increase pay.** lib/services/payroll_calculator.dart lines 47–99 count every matching row. Clamping unmarked days does not limit payable days. Validate one attendance record per staff member per date. Test repeated rows for the same day.

**12 · Deductions can become advances.** The rawNet and carryForwardAdvance calculations in lib/services/payroll_calculator.dart classify every shortfall as an advance. With ₹500 gross, ₹600 deductions and zero advances the result carries ₹100 as an advance. Confirm the intended treatment of unpaid deductions and test them separately from advances.

## Suggested joint review

First restore compilation and rerun the suite. Then agree on one authoritative checkout transaction and test issues 02–06 and 09 together using an isolated database. Verify history rollback and payment precision next. Decide payroll policy before connecting the calculator to staff payments.
