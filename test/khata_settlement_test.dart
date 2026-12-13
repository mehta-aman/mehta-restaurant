import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/accounts/accounts_screen.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';
import 'package:mehta_restaurant/services/ai/ai_action_service.dart';
import 'package:mehta_restaurant/services/ai/ai_confirmation_manager.dart';
import 'package:mehta_restaurant/services/ai/ai_tool_registry.dart';
import 'package:mehta_restaurant/services/supabase_service.dart';

void main() {
  late ProviderContainer container;
  late LedgerNotifier ledger;
  SettlementSubmit? submit;
  const staff = StaffMember(
    id: 'staff-cashier',
    name: 'Cashier',
    role: StaffRole.cashier,
    pin: '3456',
  );

  setUp(() {
    submit = null;
    container = ProviderContainer(
      overrides: [settlementSubmitProvider.overrideWithValue(() => submit)],
    );
    addTearDown(container.dispose);
    ledger = container.read(ledgerProvider.notifier);
    AiToolRegistry.initialize();
    AiConfirmationManager.clearAll();
  });

  Future<bool> pay(double amount, [String? reference]) async =>
      (await ledger.recordPayment(
        customerId: 'c1',
        amount: amount,
        paymentMode: 'UPI',
        referenceNumber: reference,
      )).success;

  test('amounts and references validated before posting', () async {
    for (final amount in [
      0.0,
      -1.0,
      double.infinity,
      double.nan,
      0.001,
      2850.01,
    ]) {
      expect(await pay(amount), isFalse);
    }
    expect(await pay(0.1, 'receipt'), isTrue);
    expect(await pay(0.1, ' RECEIPT '), isFalse);
    expect(await pay(0.2), isTrue);
    expect(ledger.getCustomerBalance('c1'), 2849.70);
    expect(await pay(2849.70), isTrue);
    expect(ledger.getCustomerBalance('c1'), 0);
  });

  test('overlapping submissions cannot reduce balance twice', () async {
    final delayed = Completer<SettlementReceipt>();
    submit = (_, mode) => delayed.future;
    final first = pay(100);
    expect(await pay(100), isFalse);
    expect(ledger.getCustomerBalance('c1'), 2850);
    delayed.complete(
      SettlementReceipt(
        entryId: 'db-1',
        date: DateTime.now(),
        newBalance: 2750,
      ),
    );
    expect(await first, isTrue);
    expect(ledger.getCustomerEntries('c1').first.id, 'db-1');
    expect(ledger.getCustomerBalance('c1'), 2750);
  });

  test(
    'timeout retries keep original reference and reconcile replay once',
    () async {
      final references = <String>[];
      submit = (entry, mode) async {
        references.add(entry.referenceNumber);
        if (references.length == 1) throw TimeoutException('reply lost');
        return SettlementReceipt(
          entryId: 'db-2',
          date: DateTime.now(),
          newBalance: 2750,
          replay: true,
        );
      };
      expect(await pay(100), isFalse);
      expect(await pay(150), isFalse);
      expect(ledger.getCustomerBalance('c1'), 2850);
      expect(await pay(100), isTrue);
      expect(references.length, 2);
      expect(references.first, references.last);
      expect(ledger.getCustomerBalance('c1'), 2750);
    },
  );

  test('AI refuses overpayment and stale confirmation', () async {
    Future<dynamic> prepare(double amount) => AiActionService.prepareAction(
      toolName: 'prepare_payment',
      arguments: {'customer_name_or_id': 'c1', 'amount': amount},
      staff: staff,
      ref: container,
    );
    expect((await prepare(3000)).success, isFalse);
    final preview = await prepare(100);
    await pay(50);
    final result = await AiActionService.executeConfirmedAction(
      confirmationToken: preview.confirmationToken.token,
      staff: staff,
      ref: container,
    );
    expect(result.success, isFalse);
    expect(ledger.getCustomerBalance('c1'), 2800);
  });

  for (final accepted in [false, true]) {
    test('AI reports confirmed payment result accepted=$accepted', () async {
      submit = (_, mode) async => accepted
          ? SettlementReceipt(
              entryId: 'db-3',
              date: DateTime.now(),
              newBalance: 2750,
            )
          : const SettlementReceipt.failure('Rejected', rejected: true);
      final preview = await AiActionService.prepareAction(
        toolName: 'prepare_payment',
        arguments: {'customer_name_or_id': 'c1', 'amount': 100},
        staff: staff,
        ref: container,
      );
      final result = await AiActionService.executeConfirmedAction(
        confirmationToken: preview.confirmationToken!.token,
        staff: staff,
        ref: container,
      );
      expect(result.success, accepted);
      expect(ledger.getCustomerBalance('c1'), accepted ? 2750 : 2850);
    });
  }

  testWidgets('rejected payment stays open and preserves amount', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    submit = (_, mode) async =>
        const SettlementReceipt.failure('Rejected', rejected: true);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record Payment / Settlement'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Amount Received (₹) *'),
      '100',
    );
    await tester.tap(find.text('Save Settlement'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rejected'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(ledger.getCustomerBalance('c1'), 2850);
  });
  testWidgets(
    'batch excludes earlier credits and caps settlement at outstanding dues',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: AccountsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settle Selected'));
      await tester.pumpAndSettle();
      expect(find.text('Settle 1 Selected Bills'), findsOneWidget);
      expect(find.text('2850.00'), findsOneWidget);
      await tester.tap(find.text('Confirm Batch Settlement'));
      await tester.pumpAndSettle();
      expect(ledger.getCustomerBalance('c1'), 0);
      expect(find.text('Settle Selected'), findsNothing);
    },
  );

  testWidgets('Full Settlement buttons prefill and submit exact outstanding balance', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    double? submittedAmount;
    submit = (entry, mode) async {
      submittedAmount = entry.amount;
      return SettlementReceipt(
        entryId: 'db-full-1',
        date: DateTime.now(),
        newBalance: 0,
      );
    };
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: AccountsScreen())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settle Full (₹2850.00)'));
    await tester.pumpAndSettle();
    expect(find.text('2850.00'), findsOneWidget);

    await tester.tap(find.text('Save Settlement'));
    await tester.pumpAndSettle();

    expect(submittedAmount, 2850.0);
    expect(ledger.getCustomerBalance('c1'), 0);
    expect(find.text('Settle Full (₹2850.00)'), findsNothing);
  });
}
