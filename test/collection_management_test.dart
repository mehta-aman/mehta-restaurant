import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/menu/menu_management_screen.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';

void main() {
  for (final width in [320, 1200]) {
    testWidgets('Manage and move collection items at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), width == 320 ? 568 : 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: MenuManagementScreen()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.first);
        await tester.pumpAndSettle();
        await tester.tap(f.first);
        await tester.pumpAndSettle();
      }

      await tap(find.widgetWithText(ChoiceChip, 'Starters'));
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tap(width == 320 ? find.byTooltip('Manage Collections') : find.text('Collections'));
      await tap(find.byTooltip('Rename Collection'));
      await tester.enterText(find.widgetWithText(TextField, 'Collection Name'), 'Appetizers');
      await tap(find.text('Rename'));
      await tap(find.byTooltip('Manage Appetizers'));
      await tap(find.text('Delete Collection'));
      expect(
        tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Move Items & Delete')).onPressed,
        isNull,
      );
      await tap(find.text('Cancel'));
      await tap(find.text('Done'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Appetizers')).selected, isTrue);
      await tap(find.text('Move items here'));
      await tester.enterText(find.widgetWithText(TextField, 'Search items, SKU or collection'), 'BEV-');
      await tester.pumpAndSettle();
      await tap(find.byType(CheckboxListTile).at(0));
      await tap(find.byType(CheckboxListTile).at(1));
      await tap(find.text('Move (2)'));
      expect(
        container
            .read(menuProvider)
            .where((m) => m.category == 'Appetizers' && m.sku.startsWith('BEV-'))
            .length,
        2,
      );
    });
  }
}
