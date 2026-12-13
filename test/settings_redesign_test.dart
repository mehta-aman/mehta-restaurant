import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/settings/settings_screen.dart';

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
}
