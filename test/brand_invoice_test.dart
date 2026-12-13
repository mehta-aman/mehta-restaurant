import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/core/brand_logo.dart';
import 'package:mehta_restaurant/core/theme.dart';
import 'package:mehta_restaurant/features/billing/billing_dialog.dart';
import 'package:mehta_restaurant/features/reports/reports_screen.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';
import 'package:mehta_restaurant/services/export_service.dart';

void main() {
  final invoice = Invoice(
    id: 'sale',
    invoiceNumber: 'SALE-1',
    tableNumber: 'T01',
    items: [],
    subtotal: 105.25,
    taxAmount: 0,
    grandTotal: 105.25,
    cashPaid: 105.25,
    upiPaid: 0,
    creditAmount: 0,
  );
  testWidgets('original Mehta RGBA logo is bundled and used', (tester) async {
    final bytes = await rootBundle.load(AppConstants.logoAssetPath);
    expect(bytes.getUint32(16), 4000);
    expect(bytes.getUint32(20), 3342);
    expect(bytes.getUint8(25), 6);
    await tester.pumpWidget(const MaterialApp(home: BrandLogo()));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.semanticLabel, AppConstants.appName);
    expect(image.fit, BoxFit.contain);
  });
  test('unavailable cloud keeps invoice state intact', () async {
    final c = ProviderContainer(
      overrides: [invoiceCloudProvider.overrideWithValue(() => true)],
    );
    addTearDown(c.dispose);
    final bills = c.read(invoicesProvider.notifier)..addInvoice(invoice);
    expect(await bills.deleteInvoice(invoice.id), false);
    expect(await bills.bulkDeleteInvoices([invoice.id]), false);
    expect(await bills.clearAllInvoices(), false);
    expect(
      (await bills.voidInvoice(invoice.invoiceNumber, 'test')).success,
      false,
    );
    expect(c.read(invoicesProvider).single, same(invoice));
  });
  test('voided sales excluded from CSV totals and count', () {
    final csv = ExportService.generateDailySalesCsv(
      invoices: [
        invoice,
        invoice.copyWith(invoiceNumber: 'VOID-1', isVoided: true),
      ],
      date: DateTime.now(),
    );
    expect(csv, isNot(contains('VOID-1')));
    expect(csv, contains('1 Bills'));
    expect(csv, isNot(contains('210.50')));
  });
  testWidgets('all quick payment methods preserve paise', (tester) async {
    final order = Order(
      id: 'order',
      orderNumber: 'A',
      tableNumber: 'T01',
      items: [
        OrderItem(
          id: 'test',
          menuItemId: 'tea',
          name: 'Tea',
          unitPrice: 105.25,
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: BillingDialog(order: order)),
        ),
      ),
    );
    for (final label in ['Exact Cash', 'Full Credit', 'Full UPI']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .where((f) => f.controller?.text == '105.25'),
        hasLength(1),
      );
    }
  });
  for (final dark in [false, true]) {
    testWidgets('reports render actual amounts in both palettes dark=$dark', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(invoicesProvider.notifier).addInvoice(invoice);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: const ReportsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('105.25'), findsWidgets);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('+12%'), findsNothing);
    });
  }
}
