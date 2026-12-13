import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/accounts/accounts_screen.dart';
import 'package:mehta_restaurant/features/billing/billing_dialog.dart';
import 'package:mehta_restaurant/features/menu/digital_menu_screen.dart';
import 'package:mehta_restaurant/features/orders/order_screen.dart';
import 'package:mehta_restaurant/features/settings/settings_screen.dart';
import 'package:mehta_restaurant/main.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('SettingsScreen switches all 5 categories cleanly at ${size.width}x${size.height}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Default: Store & Brand
      expect(find.text('Store Identity & Brand'), findsOneWidget);
      expect(find.text('Appearance Mode'), findsOneWidget);

      // Billing & UPI
      await tester.ensureVisible(find.text('Billing & UPI'));
      await tester.tap(find.text('Billing & UPI'));
      await tester.pumpAndSettle();
      expect(find.text('Goods & Services Tax (GST)'), findsOneWidget);
      expect(find.text('UPI Digital Payments'), findsOneWidget);

      // Save Changes button works
      await tester.tap(find.text(size.width < 560 ? 'Save' : 'Save Changes'));
      await tester.pumpAndSettle();
      expect(find.text('Settings saved & synced.'), findsOneWidget);

      // Tables & QR
      await tester.ensureVisible(find.text('Tables & QR'));
      await tester.tap(find.text('Tables & QR'));
      await tester.pumpAndSettle();
      expect(find.text('Dining Tables & Floor Zones'), findsOneWidget);

      // Kitchen & Stock
      await tester.ensureVisible(find.text('Kitchen & Stock'));
      await tester.tap(find.text('Kitchen & Stock'));
      await tester.pumpAndSettle();
      expect(find.text('Live Inventory & Stock Tracking'), findsOneWidget);
      expect(find.text('Kitchen Display Audio Alerts (KDS)'), findsOneWidget);

      // Cloud Database
      await tester.ensureVisible(find.text('Cloud Database'));
      await tester.tap(find.text('Cloud Database'));
      await tester.pumpAndSettle();
      expect(find.text('Supabase Cloud Sync'), findsOneWidget);
    });
  }

  testWidgets('Toggling GST off turns off GST calculation in Cart and BillingDialog', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(settingsProvider.notifier).toggleGst(true);
    final paneer = MenuItem(
      id: 'm1',
      name: 'Special Thali',
      sku: 'THL-01',
      category: 'Main Course',
      price: 123,
    );
    container.read(ordersProvider.notifier)
      ..initializeOrder('T01', taxRate: 5.0)
      ..addItemToOrder('T01', paneer);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: OrderScreen(tableNumber: 'T01')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GST (5.0%)'), findsOneWidget);
    expect(find.text('₹129.15'), findsWidgets);

    await container.read(settingsProvider.notifier).toggleGst(false);
    await tester.pumpAndSettle();

    expect(find.text('GST (5.0%)'), findsNothing);
    expect(find.text('₹129.15'), findsNothing);
    expect(find.text('₹123.00'), findsWidgets);

    final orderWithStaleRate = Order(
      id: 'ord-stale',
      orderNumber: 'ORD-201',
      tableNumber: 'T02',
      taxRate: 5.0,
      items: [
        OrderItem(
          id: 'oi-1',
          menuItemId: 'm1',
          name: 'Special Thali',
          unitPrice: 123,
          quantity: 1,
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: BillingDialog(order: orderWithStaleRate))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GST (5.0%):'), findsNothing);
    expect(find.text('₹123.00'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Customers mobile view displays full pending bill description and date cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(ledgerProvider.notifier).addPendingBill(
          customerId: 'c1',
          amount: 450,
          referenceNumber: 'BILL-8899',
          description: '2x Paneer Tikka, 4x Butter Naan, 1x Masala Chaas (Special Family Order)',
          date: DateTime(2026, 11, 22, 20, 15),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Raj Sharma'));
    await tester.pumpAndSettle();

    expect(find.textContaining('2x Paneer Tikka, 4x Butter Naan, 1x Masala Chaas'), findsOneWidget);
    expect(find.textContaining('22 Nov 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DigitalMenuScreen shows dynamic settings and supports switching tables cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(settingsProvider.notifier).updateSettings(
          name: 'Mehta Heritage Kitchen',
          phone: '+91 99999 88888',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DigitalMenuScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mehta Heritage Kitchen'), findsOneWidget);
    expect(find.text('+91 99999 88888'), findsOneWidget);
    expect(find.text('All Tables Menu'), findsOneWidget);

    await tester.tap(find.text('All Tables Menu'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('T01').first);
    await tester.pumpAndSettle();

    expect(find.text('Table T01'), findsOneWidget);
    expect(find.text('Call Waiter'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Owner dashboard rules control Waiter tabs and Guest Call Waiter rings dashboard', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    // Owner enables Bills tab for Waiter, keeps Settings disabled
    await container.read(rolePermissionsProvider.notifier).toggleModule(
          StaffRole.waiter,
          DashboardModule.bills,
          true,
        );
    container.read(staffSessionProvider.notifier).loginWithPin('1001'); // Waiter

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MainNavigationShell()),
      ),
    );
    await tester.pumpAndSettle();

    // Waiter should see Tables, Orders, Bills, Menu, and NOT Staff/Settings
    expect(find.text('Tables'), findsWidgets);
    expect(find.text('Bills'), findsWidgets);
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Ask AI'), findsNothing);

    // Guest calls waiter on Table T03
    await container.read(waiterCallsProvider.notifier).ringWaiter(
          tableNumber: 'T03',
          tableName: 'Main Hall Centre',
          section: 'Indoor AC',
          reason: 'Ready to Order',
        );
    await tester.pumpAndSettle();

    // Dashboard displays clear Table T03 alert & Send Waiter CTA
    expect(find.text('TABLE T03 IS CALLING WAITER!'), findsOneWidget);
    expect(find.text('Send Waiter'), findsOneWidget);

    await tester.tap(find.text('Send Waiter'));
    await tester.pumpAndSettle();

    // Pending banner dismisses and call is marked acknowledged
    expect(find.text('TABLE T03 IS CALLING WAITER!'), findsNothing);
    final call = container.read(waiterCallsProvider).first;
    expect(call.status, WaiterCallStatus.acknowledged);
    expect(call.acknowledgedBy, contains('Ramesh'));
    expect(tester.takeException(), isNull);
  });
}
