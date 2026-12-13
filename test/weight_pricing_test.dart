import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mehta_restaurant/features/menu/menu_management_screen.dart';
import 'package:mehta_restaurant/features/orders/order_screen.dart';
import 'package:mehta_restaurant/features/orders/weight_dialog.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';

void main() {
  final sweet = MenuItem(
    id: 'sweet',
    name: 'Kaju Katli',
    sku: 'KK',
    price: 800,
    category: 'Desserts',
    soldByWeight: true,
  );
  test('Paise rounding, decimal kilograms and invalid input', () {
    expect(WeighedPortion.parse('250', '799.99')!.paise, 20000);
    expect(WeighedPortion.parse('.125', '100.04', kilograms: true)!.paise, 1251);
    expect(WeighedPortion.parse('1.125', '400', kilograms: true)!.grams, 1125);
    for (final input in ['0', '-1', 'NaN', 'Infinity', '1.2', 'abc', '']) {
      expect(WeighedPortion.parse(input, '500'), isNull);
    }
    expect(WeighedPortion.parse('1', '0.01'), isNull);
    expect(WeighedPortion.parse('500', '0.555'), isNull);
  });
  test('Portion weights and rates survive merge and checkout', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final orders = c.read(ordersProvider.notifier);
    orders.initializeOrder('T01');
    orders.initializeOrder('T02');
    for (final grams in ['250', '250', '500']) {
      orders.addItemToOrder('T01', sweet, portion: WeighedPortion.parse(grams, '800'));
    }
    orders.addItemToOrder('T02', sweet, portion: WeighedPortion.parse('250', '900'));
    orders.mergeOrders('T01', ['T02']);
    final order = c.read(ordersProvider)['T01']!;
    expect(order.items.length, 3);
    expect(order.items.first.quantity, 2);
    expect(order.grandTotal, 1025);
    final invoice = await c
        .read(invoicesProvider.notifier)
        .checkout(
          order,
          Invoice(
            id: order.id,
            invoiceNumber: '',
            tableNumber: 'T01',
            items: order.items,
            subtotal: 1025,
            taxAmount: 0,
            grandTotal: 1025,
            cashPaid: 1025,
            upiPaid: 0,
            creditAmount: 0,
          ),
        );
    expect(invoice!.items.last.name, contains('250 g @ ₹900.00/kg'));
    expect(invoice.items.first.portion!.grams, 250);
  });
  testWidgets('Create weighed product, select portion and override rate for one order', (t) async {
    t.view.physicalSize = const Size(1280, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    Future<void> show(Widget screen) async {
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(key: UniqueKey(), home: screen),
        ),
      );
      await t.pumpAndSettle();
    }

    Future<void> tap(String text) async {
      await t.ensureVisible(find.text(text).first);
      await t.pumpAndSettle();
      await t.tap(find.text(text).first);
      await t.pumpAndSettle();
    }

    await show(const MenuManagementScreen());
    await tap('Add Menu Item');
    await t.enterText(find.widgetWithText(TextField, 'Item / Dish Name'), 'Kaju Katli');
    await tap('Sell by weight');
    await t.enterText(find.widgetWithText(TextField, '₹ per kg'), '800');
    await tap('Add Item');
    final item = c.read(menuProvider).last;
    expect(item.soldByWeight, isTrue);
    c.read(menuProvider.notifier).setAllItems([item]);
    await show(const OrderScreen(tableNumber: 'T01'));
    await tap('Kaju Katli');
    await tap('250 g');
    await t.enterText(find.widgetWithText(TextField, 'Price per kg'), '900');
    await t.pumpAndSettle();
    expect(find.textContaining('₹225.00'), findsOneWidget);
    await tap('Add to order');
    expect(c.read(ordersProvider)['T01']!.subtotal, 225);
    expect(c.read(menuProvider).single.price, 800);
  });
  testWidgets('Read-only rate and small phone dialog', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WeightDialog(item: sweet, canEditRate: false)),
      ),
    );
    expect(t.widget<TextField>(find.widgetWithText(TextField, 'Price per kg')).readOnly, isTrue);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add to order')).onPressed, isNull);
  });
}
