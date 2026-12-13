import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/main.dart';

void main() {
  for (final width in [320.0, 390.0, 1100.0]) {
    testWidgets('Dashboard at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ProviderScope(child: MehtaRestaurantApp()));
      await tester.pumpAndSettle();

      expect(find.textContaining('Welcome'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.textContaining('Welcome'),
        ),
        findsOneWidget,
      );
      final sales = tester.getTopLeft(find.byIcon(Icons.payments_outlined).first);
      final credit = tester.getTopLeft(find.byIcon(Icons.pending_actions_outlined).first);
      expect(credit.dy, width < 650 ? greaterThan(sales.dy) : equals(sales.dy));
      await tester.ensureVisible(find.text('Sales Overview'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [650.0, 800.0, 1050.0, 1440.0]) {
    testWidgets('Home opens Tables at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const ProviderScope(child: MehtaRestaurantApp()));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Toggle Theme').hitTestable(), findsOneWidget);

      await tester.tap(find.byIcon(Icons.table_restaurant_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('T01'), findsOneWidget);
    });
  }

  testWidgets('Mobile navigation bar switches to Menu and More -> Bills without overflow', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: MehtaRestaurantApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);

    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('All'), findsWidgets);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Bills & Invoices'), findsOneWidget);

    await tester.tap(find.text('Bills & Invoices'));
    await tester.pumpAndSettle();
    expect(find.text('Bills'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
