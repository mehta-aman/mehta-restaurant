import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mehta_restaurant/main.dart';
import 'package:mehta_restaurant/features/menu/menu_management_screen.dart';

void main() {
  for (final width in [320, 390, 650, 1050, 1100, 1440]) {
    testWidgets('Menu layout and search at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          child: width < 650 ? const MaterialApp(home: MenuManagementScreen()) : const MehtaRestaurantApp(),
        ),
      );
      await tester.pumpAndSettle();
      if (width >= 650) {
        await tester.tap(find.byIcon(Icons.restaurant_menu_rounded).first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Toggle Theme'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField).first, 'no-such-item');
      await tester.pumpAndSettle();
      expect(find.text('No menu items match your search.'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsWidgets);
    });
  }
}
