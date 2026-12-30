import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/suppliers/ledger.dart';
import 'package:mehta_restaurant/features/suppliers/report_pdf.dart';
import 'package:mehta_restaurant/features/suppliers/report_screen.dart';
import 'package:mehta_restaurant/features/suppliers/supplier_report.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Entry vendor(String id, String name, List<String> groups) => {
    'kind': 'vendor',
    'id': id,
    'vendor': id,
    'name': name,
    'phone': '9000000000',
    'groups': groups,
  };
  Entry bill(String id, String vendor, String date, int amount) => {
    'kind': 'bill',
    'id': id,
    'vendor': vendor,
    'date': date,
    'amount': amount,
    'name': id,
  };
  final data = <Entry>[
    vendor('a', 'Sharma Dairy', ['Milk / Dairy', 'Grocery']),
    vendor('b', 'Market Traders', ['Grocery']),
    vendor('c', 'Gupta Dairy', ['Milk / Dairy']),
    vendor('d', 'Dal Depot', ['Dal']),
    bill('old', 'a', '2025-12-22', 100000),
    bill('new', 'a', '2026-01-01', 50000),
    bill('last', 'b', '2026-01-31', 75000),
    bill('next', 'b', '2026-02-01', 30000),
    bill('prior', 'c', '2025-12-30', 60000),
    bill('wrong', 'c', '2026-01-11', 12000),
    {'kind': 'void', 'target': 'wrong'},
    {
      'kind': 'payment',
      'id': 'p',
      'bill': 'old',
      'date': '2025-12-26',
      'amount': 20000,
    },
    {
      'kind': 'account_payment',
      'id': 'r',
      'vendor': 'a',
      'date': '2026-01-31',
      'amount': 100000,
      'method': 'UPI',
    },
    for (final id in ['old', 'new'])
      {
        'kind': 'payment',
        'bill': id,
        'id': 'r$id',
        'date': '2026-01-31',
        'accountPayment': 'r',
        'amount': id == 'old' ? 80000 : 20000,
      },
  ];
  final book = SupplierBook(data);
  SupplierReport january(SupplierBook b) =>
      SupplierReport(b, start: '2026-01-01', end: '2026-01-31');
  test('Category totals reconcile to statements, even with split receipts and inactive accounts', () {
    final report = january(book);
    expect(report.count, 4);
    expect(report.total.values, [140000, 125000, 100000, 165000]);
    expect(report.groups.first.total.values, [140000, 50000, 100000, 90000]);
    for (final row in report.groups.expand((g) => g.rows)) {
      final s = book.statement(row.vendor, report.end, report.start);
      expect(row.amounts.values, [s.opening, s.billed, s.paid, s.pending]);
    }
  });
  test('Generate a multi-page category PDF', () async {
    final report = january(
      SupplierBook([
        ...data,
        for (var i = 1; i < 24; i++) ...[
          vendor('v$i', 'Wholesale Foods $i', ['Grocery']),
          bill('invoice$i', 'v$i', '2026-01-10', i * 10000),
        ],
      ]),
    );
    final pdf = await supplierReportPdf(report, 'Mehta Restaurant');
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    const file = String.fromEnvironment('REPORT_SAMPLE');
    if (file.isNotEmpty) await File(file).writeAsBytes(pdf);
  });
  testWidgets('Small-screen category expansion and date controls', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 800);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: SupplierReportScreen(book: book, restaurant: 'Mehta Restaurant'),
      ),
    );
    await t.tap(find.text('This month'));
    await t.pumpAndSettle();
    expect(find.text('All dates'), findsOneWidget);
    final group = find.text('Milk / Dairy (2)');
    await t.ensureVisible(group);
    await t.tap(group);
    await t.pumpAndSettle();
    expect(find.text('Sharma Dairy'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
