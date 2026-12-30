import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mehta_restaurant/features/suppliers/contact_import.dart';
import 'package:mehta_restaurant/features/suppliers/ledger.dart';
import 'package:mehta_restaurant/features/suppliers/suppliers_screen.dart';

void main() {
  test('Quantities are rounded per line and totals checked', () {
    expect(lineAmount('2.5', 1501), 3753);
    expect(lineAmount('0.001', 500), 1);
    expect(lineAmount('0.0001', 1000), 0);
    final item = {
      'name': 'Rice',
      'unit': 'kg',
      'quantity': '2.5',
      'rate': 1501,
      'amount': 3753,
    };
    expect(
      validateProducts({
        'items': [item],
        'amount': 3752,
      }, true),
      isNotNull,
    );
    expect(
      validateProducts({
        'items': [item],
        'amount': 3753,
      }, true),
      isNull,
    );
  });

  test('Paise, duplicate references, partial payment, correction and void', () {
    expect(paise('12.3'), 1230);
    expect(paise('1,250.50'), 125050);
    expect(paise('1.001'), 0);
    expect(paise('-50'), 0);

    final v = {
      'kind': 'vendor',
      'id': 'v-ev',
      'vendor': 'v',
      'name': 'Sharma Traders',
      'phone': '9876543210',
      'groups': ['Dal', 'Grocery'],
      'group': 'Dal',
      'note': '',
    };
    final b = {
      'kind': 'bill',
      'vendor': 'v',
      'id': 'b',
      'name': 'A',
      'date': '2026-05-01',
      'amount': 1001,
      'note': '',
    };
    final p = {
      'kind': 'payment',
      'bill': 'b',
      'id': 'p',
      'amount': 501,
      'method': 'Cash',
      'date': '2026-05-02',
      'note': '',
    };
    final book = SupplierBook([v, b, p]);
    expect(book.balance('v'), 500);
    expect(book.validate(b, today: '2026-05-10'), isNotNull);
    expect(book.validate(p, today: '2026-05-10'), isNotNull);
    expect(book.validate({...p, 'amount': 500}, today: '2026-05-10'), isNull);
    expect(
      book.validate({
        'kind': 'void',
        'target': 'b',
        'note': 'Wrong entry',
      }, today: '2026-05-10'),
      isNotNull,
    );
    expect(
      book.validate({'kind': 'void', 'target': 'p', 'note': '  '}),
      isNotNull,
    );
    expect(
      book.validate({'kind': 'payment', 'bill': 'missing', 'amount': 10}),
      isNotNull,
    );
    final reversed = SupplierBook([
      v,
      b,
      p,
      {'kind': 'void', 'target': 'p', 'note': 'Reversed'},
    ]);
    expect(reversed.balance('v'), 1001);
    expect(
      reversed.validate({
        'kind': 'payment',
        'bill': 'b',
        'amount': 100,
        'method': 'UPI',
        'date': '2026-05-03',
      }, today: '2026-05-10'),
      isNull,
    );
    final voidedBill = SupplierBook([
      ...reversed.entries,
      {'kind': 'void', 'target': 'b', 'note': 'Duplicate'},
    ]);
    expect(voidedBill.balance('v'), 0);
    expect(
      voidedBill.validate({
        'kind': 'payment',
        'bill': 'b',
        'amount': 100,
        'method': 'Cash',
        'date': '2026-05-03',
      }, today: '2026-05-10'),
      isNotNull,
    );
  });

  test('Multi-category suppliers, rename, smart delete, legacy fallback, and statement', () {
    final legacyVendor = {
      'kind': 'vendor',
      'id': 'v1-ev',
      'vendor': 'v1',
      'name': 'Old Dairy',
      'phone': '9000000001',
      'group': 'Milk / Dairy',
      'note': '',
    };
    final multiVendor = {
      'kind': 'vendor',
      'id': 'v2-ev',
      'vendor': 'v2',
      'name': 'Combo Depot',
      'phone': '9000000002',
      'groups': ['Dal', 'Grocery', 'Besan'],
      'group': 'Dal',
      'note': 'Ask for Ramesh',
    };
    final overdueBill = {
      'kind': 'bill',
      'id': 'b1',
      'vendor': 'v2',
      'name': 'INV-101',
      'date': '2026-04-01',
      'due': '2026-04-10',
      'amount': 250000,
      'note': 'Bulk order',
    };
    final book = SupplierBook([legacyVendor, multiVendor, overdueBill]);

    // Legacy single-category vendor works seamlessly
    expect(book.vendorCategories(book.vendors['v1']!), ['Milk / Dairy']);
    // Multi-category vendor appears under every assigned category
    expect(book.members('Dal').map((v) => v['vendor']), contains('v2'));
    expect(book.members('Grocery').map((v) => v['vendor']), contains('v2'));
    expect(book.members('Besan').map((v) => v['vendor']), contains('v2'));
    // Exclusive vs shared detection
    expect(book.exclusiveMembers('Dal'), isEmpty);
    expect(book.exclusiveMembers('Milk / Dairy').length, 1);
    // Overdue and pending per category
    expect(book.overdueBalance('v2', '2026-05-01'), 250000);
    expect(book.pendingForCategory('Grocery'), 250000);
    // Deleting Dal needs NO destination because v2 also has Grocery & Besan
    expect(
      book.validate({'kind': 'delete', 'old': 'Dal', 'name': null}),
      isNull,
    );
    // Deleting Milk / Dairy REQUIRES a destination because v1 only uses it
    expect(
      book.validate({'kind': 'delete', 'old': 'Milk / Dairy', 'name': null}),
      isNotNull,
    );
    // Reject vendor with zero categories
    expect(
      book.validate({
        'kind': 'vendor',
        'vendor': 'v3',
        'name': 'Empty Cat',
        'phone': '9000000003',
        'groups': <String>[],
      }),
      isNotNull,
    );
    // Reject duplicate vendor (same name + normalized phone)
    expect(
      book.validate({
        'kind': 'vendor',
        'vendor': 'v3',
        'name': 'Combo Depot',
        'phone': '90000 00002',
        'groups': ['Dal'],
      }),
      isNotNull,
    );
    expect(
      book.validate({
        'kind': 'vendor',
        'vendor': 'v3',
        'name': 'combo depot',
        'phone': '90000-00002',
        'groups': ['Dal'],
      }),
      isNotNull,
    );

    // Rename & delete preserve remaining categories for multi-category vendor
    final updated = SupplierBook([
      ...book.entries,
      {'kind': 'rename', 'old': 'Besan', 'name': 'Flour & Besan'},
      {'kind': 'delete', 'old': 'Dal', 'name': null},
      {'kind': 'delete', 'old': 'Milk / Dairy', 'name': 'Grocery'},
    ]);
    expect(updated.vendorCategories(updated.vendors['v2']!), [
      'Grocery',
      'Flour & Besan',
    ]);
    expect(updated.vendorCategories(updated.vendors['v1']!), ['Grocery']);
    expect(updated.balance('v2'), 250000);

    // Statement text includes all categories and overdue status
    final statement = updated.statementText(
      updated.vendors['v2']!,
      '2026-05-01',
    );
    expect(statement, contains('Grocery, Flour & Besan'));
    expect(statement, contains('INV-101'));
    expect(statement, contains('Overdue'));
  });

  test(
    'Oldest eligible balance first with ties, partial payments and voids',
    () {
      Entry bill(String id, String date) => {
        'kind': 'bill',
        'vendor': 'v',
        'name': id,
        'id': id,
        'amount': 500,
        'date': date,
      };
      final book = SupplierBook([
        bill('later', '2025-02-01'),
        bill('one', '2025-01-01'),
        bill('two', '2025-01-01'),
        bill('cancelled', '2024-01-01'),
        {'kind': 'void', 'target': 'cancelled'},
        {'kind': 'payment', 'id': 'p', 'bill': 'one', 'amount': 150},
        {
          'kind': 'edit_bill',
          'id': 'edit',
          'target': 'one',
          'vendor': 'v',
          'amount': 500,
          'date': '2025-01-01',
        },
      ]);
      expect(book.eligible('v', '2025-01-01'), 850);
      expect(
        book
            .allocate('v', '2025-02-01', 600)
            .map((a) => (a.bill['id'], a.amount)),
        [('one', 350), ('two', 250)],
      );
    },
  );

  test('Reallocation preserves bill payments and excludes other suppliers', () {
    final book = SupplierBook([
      for (final id in ['a', 'b', 'c'])
        {
          'id': id,
          'kind': 'bill',
          'vendor': id == 'c' ? 'other' : 'v',
          'date': id == 'b' ? '2025-02-01' : '2025-01-01',
          'amount': 1000,
        },
      {'id': 'fixed', 'kind': 'payment', 'bill': 'a', 'amount': 400},
      {
        'id': 'group',
        'kind': 'account_payment',
        'vendor': 'v',
        'date': '2025-02-01',
        'amount': 500,
        'method': 'UPI',
      },
      {
        'id': 'part',
        'kind': 'payment',
        'bill': 'a',
        'accountPayment': 'group',
        'amount': 500,
      },
      {
        'id': 'second',
        'kind': 'account_payment',
        'vendor': 'other',
        'date': '2025-01-01',
        'amount': 300,
      },
      {
        'id': 'other-part',
        'kind': 'payment',
        'bill': 'c',
        'accountPayment': 'second',
        'amount': 300,
      },
    ]);
    final change = {
      'kind': 'edit_account_payment',
      'target': 'group',
      'vendor': 'v',
      'date': '2025-02-01',
      'amount': 750,
    };
    expect(book.redistribution(change)!.map((p) => (p['bill'], p['amount'])), [
      ('a', 600),
      ('b', 150),
    ]);
    expect(book.redistribution({...change, 'date': '2025-01-01'}), isNull);
    expect(book.redistribution({...change, 'vendor': 'other'}), isNull);
    expect(
      book.validate({'kind': 'void', 'target': 'part', 'note': 'test'}),
      isNotNull,
    );
  });

  testWidgets('Direct supplier payment splits across bills on mobile', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    await t.pumpWidget(const MaterialApp(home: SuppliersScreen(staffId: 's1')));
    await t.pumpAndSettle();

    Future<void> tap(String text) async {
      final f = find.text(text).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Future<void> fill(int index, String text) => t.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextFormField),
          )
          .at(index),
      text,
    );

    await tap('New supplier');
    await fill(0, 'Market');
    await fill(1, '9876543210');
    await tap('Save');
    for (final ref in ['A', 'B']) {
      await tap('Add bill');
      await fill(0, ref);
      await fill(1, '500');
      await tap('Save');
    }
    await tap('Pay supplier');
    await fill(0, '1001');
    await t.pumpAndSettle();
    expect(find.text('Payment exceeds the eligible balance.'), findsOneWidget);
    await fill(0, '650');
    await t.pumpAndSettle();
    expect(find.text('Supplier pending after save  ₹350.00'), findsOneWidget);
    await tap('Cash');
    await tap('UPI');
    await tap('Save');
    final book = await SupplierStore('s1').load();
    final bills = book.bills.values.toList();
    expect(book.pending(bills.first), 0);
    expect(book.pending(bills.last), 35000);
    expect(book.balance(book.vendors.keys.single), 35000);
    final parts = book.payments.values.expand((v) => v);
    expect(parts.map((p) => p['accountPayment']).toSet().length, 1);
    expect(parts.every((p) => p['method'] == 'UPI'), true);
    await tap('Pay supplier');
    await tap('Full ₹350.00');
    await tap('Save');
    expect(
      (await SupplierStore('s1').load()).balance(book.vendors.keys.single),
      0,
    );
    await tap('₹650.00 · UPI');
    await tap('Edit direct payment');
    await fill(0, '300');
    await t.pumpAndSettle();
    expect(find.text('Supplier pending after save  ₹350.00'), findsOneWidget);
    await tap('Save');
    final revised = await SupplierStore('s1').load();
    final vendor = book.vendors.keys.single;
    expect(revised.accountReceipts(vendor).length, 2);
    expect(revised.pending(bills.first), 0);
    expect(revised.pending(bills.last), 35000);
    expect(revised.directParts(vendor).map((p) => p['amount']), [
      30000,
      20000,
      15000,
    ]);
    await tap('Delete direct payment');
    await fill(0, 'Duplicate');
    await tap('Delete');
    final deleted = await SupplierStore('s1').load();
    expect(deleted.accountReceipts(vendor).single['amount'], 35000);
    expect(deleted.pending(bills.first), 15000);
    expect(deleted.pending(bills.last), 50000);
    expect(deleted.balance(vendor), 65000);
    await t.scrollUntilVisible(
      find.text('View statement'),
      -180,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('View statement'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Supplier statement'), findsOneWidget);
    expect(find.text('Share on WhatsApp'), findsOneWidget);
    await t.tap(find.text('Last month'));
    await t.pump();
    expect(find.text('All dates'), findsOneWidget);
    expect(find.text('No transactions in this period.'), findsOneWidget);
    await t.tap(find.text('All dates'));
    await t.pump();
    await t.scrollUntilVisible(
      find.text('Closing balance  ₹650.00'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Direct payment · Cash'), findsOneWidget);
  });
  testWidgets('Supplier products and multi-item purchase on mobile', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    await t.pumpWidget(const MaterialApp(home: SuppliersScreen(staffId: 's1')));
    await t.pumpAndSettle();

    Future<void> tap(String text) async {
      final f = find.text(text).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Future<void> fill(int index, String text) => t.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextFormField),
          )
          .at(index),
      text,
    );

    await tap('New supplier');
    await fill(0, 'Farm');
    await fill(1, '9876543210');
    await tap('Add product');
    await fill(2, 'Buffalo milk');
    await fill(3, 'L');
    await fill(4, '60.50');
    await tap('Save');
    await tap('Add bill');
    await fill(0, 'F1');
    await tap('Buffalo milk');
    await fill(2, '2.5');
    await tap('Add item');
    await fill(5, 'Paneer');
    await fill(6, '1');
    await fill(7, 'kg');
    await fill(8, '300');
    await t.pumpAndSettle();
    expect(find.text('Bill total  ₹451.25'), findsOneWidget);
    await fill(9, '500');
    await t.pumpAndSettle();
    expect(find.text('Payment exceeds the bill total.'), findsOneWidget);
    await fill(9, '200');
    await t.pumpAndSettle();
    expect(find.text('Bill pending  ₹251.25'), findsOneWidget);
    await tap('Cash');
    await tap('UPI');
    await tap('Save');
    await tap('F1 · Part paid');
    final saved = await SupplierStore('s1').load();
    expect(saved.balance(saved.vendors.keys.single), 25125);
    expect(saved.payments.values.single.single['method'], 'UPI');
    Future<int> balance() async =>
        (await SupplierStore('s1').load()).balance(saved.vendors.keys.single);
    await tap('Edit bill');
    await fill(8, '350');
    await tap('Save');
    expect(await balance(), 30125);
    await tap('Edit payment');
    await fill(0, '250');
    await tap('Save');
    expect(await balance(), 25125);
    await tap('Delete payment');
    await fill(0, 'Entered wrong amount');
    await tap('Delete');
    expect(await balance(), 50125);
    await tap('Record payment');
    await fill(0, '250');
    await tap('Save');
    expect(await balance(), 25125);
    await tap('Add bill');
    await fill(0, 'F2');
    await fill(1, '100');
    await t.pumpAndSettle();
    expect(find.text('Supplier pending after save  ₹351.25'), findsOneWidget);
    await tap('Pay in full');
    expect(find.text('Supplier pending after save  ₹251.25'), findsOneWidget);
    await tap('Save');
    final after = await SupplierStore('s1').load();
    expect(after.balance(saved.vendors.keys.single), 25125);
    expect(after.payments.length, 2);
    expect(itemsOf(saved.bills.values.single).length, 2);
    expect(productsOf(saved.vendors.values.single).single['rate'], 6050);
    await tap('F2 · Paid');
    await tap('Delete bill');
    await fill(0, 'Duplicate');
    await tap('Delete');
    final deleted = await SupplierStore('s1').load();
    final f2 = deleted.bills.values.firstWhere((b) => b['name'] == 'F2');
    expect(deleted.active(f2), false);
    expect(deleted.paid(f2), 0);
    expect(await balance(), 25125);
    if (find.text('Delete bill').evaluate().isEmpty) {
      await tap('F1 · Part paid');
    }
    await tap('Delete bill');
    await fill(0, 'Cancelled purchase');
    await tap('Delete');
    expect(await balance(), 0);
  });
  testWidgets(
    'Create multi-category supplier, bill, partial and full payment on mobile',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      await t.pumpWidget(
        const MaterialApp(home: SuppliersScreen(staffId: 's1')),
      );
      await t.pumpAndSettle();

      Future<void> tap(String text) async {
        final f = find.text(text).first;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Future<void> fill(int index, String text) => t.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextFormField),
            )
            .at(index),
        text,
      );

      await tap('New category');
      await fill(0, 'Produce');
      await tap('Save');

      await tap('Produce');
      await tap('New supplier');
      await fill(0, 'Market');
      await fill(1, '9876543210');

      // Select a second category inside the supplier dialog (multi-category!)
      final groceryChip = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Grocery'),
      );
      await t.ensureVisible(groceryChip);
      await t.pumpAndSettle();
      await t.tap(groceryChip);
      await t.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      await tap('Save');
      await tap('Add bill');
      await fill(0, 'A1');
      await fill(1, '500.50');
      await tap('Save');

      await tap('A1 · Pending');
      await tap('Record payment');
      await fill(0, '200');
      await tap('Save');
      expect(find.text('A1 · Part paid'), findsOneWidget);

      // One-tap Full prefill pays remaining ₹300.50
      await tap('Record payment');
      await tap('Full ₹300.50');
      await tap('Save');
      expect(find.text('A1 · Paid'), findsOneWidget);

      final saved = await SupplierStore('s1').load();
      final vendor = saved.vendors.values.single;
      expect(
        saved.vendorCategories(vendor),
        containsAll(['Produce', 'Grocery']),
      );
      expect(vendor['phone'], '9876543210');
      expect(saved.balance(vendor['vendor'] as String), 0);

      // Navigate back and verify Market appears under both Produce and Grocery
      await t.tap(find.byIcon(Icons.arrow_back));
      await t.pumpAndSettle();
      await tap('Produce');
      expect(find.text('Market'), findsOneWidget);
      await tap('Grocery');
      expect(find.text('Market'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Manage starter categories with exclusive and shared suppliers', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    final store = SupplierStore('s1');
    await store.load(
      add: {
        'kind': 'vendor',
        'id': 'v',
        'vendor': 'v',
        'groups': ['Dal'],
        'group': 'Dal',
        'name': 'Market',
        'phone': '9876543210',
        'note': '',
      },
      revision: 0,
    );
    await store.load(
      add: {
        'kind': 'vendor',
        'id': 'v2',
        'vendor': 'v2',
        'groups': ['Gajak', 'Grocery'],
        'group': 'Gajak',
        'name': 'Sweets Hub',
        'phone': '9876543211',
        'note': '',
      },
      revision: 1,
    );
    await store.load(
      add: {
        'kind': 'bill',
        'id': 'b',
        'vendor': 'v',
        'name': 'B-1',
        'date': isoDay(DateTime.now()),
        'amount': 500,
        'note': '',
      },
      revision: 2,
    );

    await t.pumpWidget(const MaterialApp(home: SuppliersScreen(staffId: 's1')));
    await t.pumpAndSettle();

    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Manage categories'));
    await tap(find.byTooltip('Rename Dal'));
    await t.enterText(find.byType(TextFormField), 'Pulses');
    await tap(find.text('Save'));
    expect(
      (await store.load()).vendorCategories((await store.load()).vendors['v']!),
      ['Pulses'],
    );

    // Deleting exclusive category Pulses requires selecting destination
    await tap(find.byTooltip('Delete Pulses'));
    await tap(find.text('Delete'));
    expect(find.text('Select a category'), findsOneWidget);
    await tap(find.byType(DropdownButtonFormField<String>));
    await tap(find.text('Grocery').last);
    await tap(find.text('Delete'));

    // Deleting Gajak (only used by multi-category Sweets Hub) needs NO destination dropdown
    await tap(find.byTooltip('Delete Gajak'));
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    await tap(find.text('Delete'));

    final saved = await store.load();
    expect(saved.groups, isNot(contains('Dal')));
    expect(saved.groups, isNot(contains('Pulses')));
    expect(saved.groups, isNot(contains('Gajak')));
    expect(saved.vendorCategories(saved.vendors['v']!), ['Grocery']);
    expect(saved.vendorCategories(saved.vendors['v2']!), ['Grocery']);
    expect(saved.balance('v'), 500);
    expect(t.takeException(), isNull);
  });

  test('Parse vCard (folded lines, quoted-printable, ORG/ADR, dedupe) and CSV/paste text', () {
    const vcf = '''
BEGIN:VCARD
VERSION:3.0
FN:Sharma Dairy
ORG:Sharma Milk Co
TEL;TYPE=WORK:011-2345-6789
TEL;TYPE=CELL:+91 98765 43210
ADR;TYPE=WORK:;;Main Bazaar;Delhi;;110001
END:VCARD
BEGIN:VCARD
VERSION:2.1
N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=E0=A4=B0=E0=A4=BE=E0=A4=AE;=E0=A4=97=E0=A5=81=E0=A4=AA=E0=A5=8D=E0=A4=A4=E0=A4=BE;;;
TEL;CELL:98111-22233
END:VCARD
BEGIN:VCARD
VERSION:3.0
FN:Sharma Dairy
TEL:+919876543210
END:VCARD
BEGIN:VCARD
VERSION:3.0
FN:No Phone Contact
END:VCARD
''';
    final parsed = parseContactsText(vcf);
    expect(parsed.length, 2);
    expect(parsed[0].name, 'Sharma Dairy');
    expect(parsed[0].phone, '+919876543210');
    expect(parsed[0].note, contains('Sharma Milk Co'));
    expect(parsed[0].note, contains('Main Bazaar'));
    expect(parsed[1].name, 'गुप्ता राम');
    expect(parsed[1].phone, '9811122233');

    const lines = '''
Gupta Traders, 98111 22233
9899988877, Fresh Fruits, Azadpur Mandi
Cold Drinks Co - 9700011122
Invalid Line Without Phone
''';
    final fromText = parseContactsText(lines);
    expect(fromText.length, 3);
    expect(fromText[0].name, 'Gupta Traders');
    expect(fromText[0].phone, '9811122233');
    expect(fromText[1].name, 'Fresh Fruits');
    expect(fromText[1].phone, '9899988877');
    expect(fromText[1].note, 'Azadpur Mandi');
    expect(fromText[2].name, 'Cold Drinks Co');
    expect(fromText[2].phone, '9700011122');
  });

  testWidgets(
    'Bulk import contacts with multi-category and duplicate skipping',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      final store = SupplierStore('s1');
      await store.load(
        add: {
          'kind': 'vendor',
          'id': 'existing',
          'vendor': 'existing',
          'groups': ['Dal'],
          'group': 'Dal',
          'name': 'Sharma Dairy',
          'phone': '9876543210',
          'note': '',
        },
        revision: 0,
      );

      await t.pumpWidget(
        const MaterialApp(home: SuppliersScreen(staffId: 's1')),
      );
      await t.pumpAndSettle();

      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Import contacts'));
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Sharma Dairy, 9876543210\nGupta Mart, 9811122233\nMehta Oils, 9822233344',
      );
      await tap(find.text('Read contacts'));

      expect(find.textContaining('Already added'), findsOneWidget);
      expect(find.text('Import 2'), findsOneWidget);

      // Assign a second category in bulk
      await tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Grocery'),
        ),
      );
      await tap(find.text('Import 2'));

      expect(find.text('Imported 2 suppliers.'), findsOneWidget);
      final saved = await store.load();
      expect(saved.vendors.length, 3);
      final gupta = saved.vendors.values.firstWhere(
        (v) => v['name'] == 'Gupta Mart',
      );
      expect(
        saved.vendorCategories(gupta),
        containsAll(['Milk / Dairy', 'Grocery']),
      );
      expect(t.takeException(), isNull);
    },
  );
}
