import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/billing/billing_dialog.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';
import 'package:mehta_restaurant/services/supabase_service.dart';

void main() {
  late ProviderContainer container;
  late Order order;
  late Invoice draft;
  late InvoicesNotifier invoices;
  InvoiceSubmit? submit;

  int stock() => container
      .read(menuProvider)
      .firstWhere((m) => m.id == 'tea-test')
      .stockQuantity;
  TableState status() => container
      .read(tablesProvider)
      .firstWhere((t) => t.tableNumber == 'T01')
      .status;

  setUp(() {
    submit = null;
    container = ProviderContainer(
      overrides: [invoiceSubmitProvider.overrideWithValue(() => submit)],
    );
    addTearDown(container.dispose);
    final tea = MenuItem(
      id: 'tea-test',
      name: 'Tea',
      sku: 'tea-test',
      category: 'Drinks',
      price: 25,
      stockQuantity: 5,
    );
    container.read(menuProvider.notifier).addItem(tea);
    container.read(settingsProvider.notifier).toggleInventoryTracking(true);
    container.read(ordersProvider.notifier)
      ..initializeOrder('T01')
      ..addItemToOrder('T01', tea);
    order = container.read(ordersProvider)['T01']!;
    container.read(tablesProvider.notifier).occupyTable('T01', 2, order.id);
    invoices = container.read(invoicesProvider.notifier);
    draft = Invoice(
      id: order.id,
      invoiceNumber: '',
      tableNumber: 'T01',
      items: order.items,
      subtotal: 25,
      taxAmount: 0,
      grandTotal: 25,
      upiPaid: 25,
      cashPaid: 0,
      creditAmount: 0,
    );
  });

  test(
    'timeout keeps order and inventory, retry reuses key and server number',
    () async {
      final keys = <String>[];
      final counter = container.read(settingsProvider).nextInvoiceNumber;
      submit = (sale) async {
        keys.add(sale.id);
        if (keys.length == 1) throw TimeoutException('lost reply');
        return sale.copyWith(invoiceNumber: 'MR-009999');
      };
      expect(await invoices.checkout(order, draft), isNull);
      expect(container.read(invoicesProvider), isEmpty);
      expect(container.read(ordersProvider)['T01'], same(order));
      expect(stock(), 5);
      expect(status(), TableState.occupied);
      expect(
        (await invoices.checkout(order, draft))?.invoiceNumber,
        'MR-009999',
      );
      expect(keys, [order.id, order.id]);
      expect(container.read(settingsProvider).nextInvoiceNumber, counter);
      expect(
        container.read(invoicesProvider).single.invoiceNumber,
        'MR-009999',
      );
      expect(container.read(ordersProvider), isEmpty);
      expect(stock(), 4);
      expect(status(), TableState.available);
      expect(await invoices.checkout(order, draft), isNull);
      expect(stock(), 4);
    },
  );

  test('parallel submission blocked and replacement order preserved', () async {
    final pending = Completer<Invoice?>();
    submit = (_) => pending.future;
    final first = invoices.checkout(order, draft);
    expect(await invoices.checkout(order, draft), isNull);
    expect(stock(), 5);
    container.read(ordersProvider.notifier).initializeOrder('T01');
    final replacement = container.read(ordersProvider)['T01'];
    pending.complete(draft.copyWith(invoiceNumber: 'MR-002000'));
    await first;
    expect(container.read(ordersProvider)['T01'], same(replacement));
    expect(status(), TableState.occupied);
  });

  test('local checkout increments the counter exactly once', () async {
    final counter = container.read(settingsProvider).nextInvoiceNumber;
    expect(await invoices.checkout(order, draft), isNotNull);
    expect(await invoices.checkout(order, draft), isNull);
    expect(container.read(settingsProvider).nextInvoiceNumber, counter + 1);
  });

  test('only a matching successful RPC response confirms a sale', () {
    final data = <String, dynamic>{
      'success': true,
      'invoice_id': order.id,
      'grand_total': 25,
      'invoice_number': 'MR-900000',
      'created_at': '2026-12-12T12:00:00Z',
    };
    expect(
      SupabaseService.parseInvoiceConfirmation(draft, data)?.invoiceNumber,
      'MR-900000',
    );
    for (final invalid in [
      null,
      false,
      {...data, 'success': false},
      {...data, 'invoice_id': 'other'},
      {...data, 'grand_total': 26},
      {...data, 'invoice_number': ''},
      {...data, 'created_at': 'invalid'},
    ]) {
      expect(SupabaseService.parseInvoiceConfirmation(draft, invalid), isNull);
    }
  });

  for (final cloud in [false, true]) {
    test(
      'credit posts locally only in standalone mode (cloud=$cloud)',
      () async {
        if (cloud) {
          submit = (sale) async => sale.copyWith(invoiceNumber: 'MR-003000');
        }
        final before = container.read(ledgerProvider).length;
        final credit = Invoice(
          id: order.id,
          invoiceNumber: '',
          tableNumber: 'T01',
          items: order.items,
          subtotal: 25,
          taxAmount: 0,
          grandTotal: 25,
          customerName: 'Test',
          customerPhone: '0000000000',
          upiPaid: 10,
          cashPaid: 0,
          creditAmount: 15,
        );
        final result = await invoices.checkout(order, credit);
        expect(result, isNotNull);
        final ledger = container.read(ledgerProvider);
        expect(ledger.length, before + (cloud ? 0 : 1));
        if (!cloud) {
          expect(ledger.first.amount, 15);
          expect(ledger.first.referenceNumber, result!.invoiceNumber);
        }
      },
    );
  }

  testWidgets(
    'failed checkout returns to the billing form without closing the order',
    (tester) async {
      final pending = Completer<Invoice?>();
      submit = (_) => pending.future;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: BillingDialog(order: order)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Complete & Print Bill'));
      await tester.tap(find.text('Complete & Print Bill'));
      await tester.pump();
      expect(find.text('Confirming invoice…'), findsOneWidget);
      pending.complete(null);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to billing'));
      await tester.pumpAndSettle();
      expect(find.text('Complete & Print Bill'), findsOneWidget);
      expect(container.read(ordersProvider)['T01'], same(order));
    },
  );
}
