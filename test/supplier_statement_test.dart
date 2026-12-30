import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/suppliers/ledger.dart';
import 'package:mehta_restaurant/features/suppliers/statement_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final vendor = {
    'kind': 'vendor',
    'id': 'v',
    'vendor': 'v',
    'name': 'Sharma Dairy',
    'phone': '9000000000',
    'group': 'Milk / Dairy',
  };
  Entry bill(String id, String date) => {
    'kind': 'bill',
    'vendor': 'v',
    'name': 'INV-$id',
    'id': id,
    'date': date,
    'amount': 120000,
    'items': [
      {
        'name': 'Fresh milk',
        'quantity': '20',
        'unit': 'L',
        'rate': 6000,
        'amount': 120000,
      },
    ],
  };
  final entries = <Entry>[
    vendor,
    bill('102', '2026-01-05'),
    bill('101', '2026-01-01'),
    {
      'kind': 'payment',
      'bill': '101',
      'date': '2026-01-02',
      'amount': 30000,
      'id': 'p',
      'method': 'Cash',
    },
    {
      'kind': 'edit_payment',
      'target': 'p',
      'bill': '101',
      'date': '2026-01-02',
      'amount': 40000,
      'id': 'e',
      'method': 'Cash',
    },
    {
      'kind': 'account_payment',
      'vendor': 'v',
      'id': 'r',
      'date': '2026-01-05',
      'amount': 100000,
      'method': 'UPI',
      'note': 'Ref 789',
    },
    for (final id in ['101', '102'])
      {
        'kind': 'payment',
        'id': 'p$id',
        'date': '2026-01-05',
        'accountPayment': 'r',
        'bill': id,
        'amount': id == '101' ? 80000 : 20000,
      },
    bill('103', '2026-01-06'),
    {'kind': 'void', 'target': '103'},
    {'kind': 'payment', 'bill': '102', 'id': 'cancelled', 'amount': 1234},
    {'kind': 'void', 'target': 'cancelled'},
    {...bill('104', '2026-01-08'), 'vendor': 'other'},
  ];
  test(
    'Statement orders purchases, counts split receipts once and reconciles',
    () {
      final book = SupplierBook(entries);
      final s = book.statement(vendor, '2026-03-01');
      expect(s.lines.map((l) => l.pending), [120000, 80000, 200000, 100000]);
      expect(s.lines.last.details.length, 3);
      expect(s.pending, book.balance('v'));
      expect(s.paid, 140000);
      expect(s.text, isNot(contains('INV-103')));
      expect(s.text, contains('Ref 789'));
    },
  );
  test('Inclusive dates, prior balances and later transactions', () {
    final book = SupplierBook(entries);
    final single = book.statement(vendor, '2026-01-05', '2026-01-05');
    expect(single.opening, 80000);
    expect(single.lines.map((l) => l.pending), [200000, 100000]);
    expect(single.billed, 120000);
    expect(single.paid, 100000);
    expect(single.pending, 100000);
    final range = book.statement(vendor, '2026-01-04', '2026-01-02');
    expect(range.opening, 120000);
    expect(range.paid, 40000);
    expect(range.billed, 0);
    expect(range.pending, 80000);
    expect(range.lines.single.date, '2026-01-02');
    final empty = book.statement(vendor, '2026-01-04', '2026-01-03');
    expect(empty.lines, isEmpty);
    expect(empty.opening, 80000);
    expect(empty.pending, empty.opening);
    expect(
      () => book.statement(vendor, '2026-01-01', '2026-01-03'),
      throwsArgumentError,
    );
  });
  test('Multi-page supplier PDF', () async {
    final book = SupplierBook([
      ...entries,
      for (int i = 110; i < 150; i++) bill('$i', '2026-02-01'),
    ]);
    final pdf = await statementPdf(
      book.statement(vendor, '2026-02-01', '2026-01-02'),
      'Mehta Restaurant',
    );
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    const sample = String.fromEnvironment('STATEMENT_SAMPLE');
    if (sample.isNotEmpty) {
      await File(sample).writeAsBytes(pdf);
    }
  });
}
