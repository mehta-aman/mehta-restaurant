import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';
import 'package:mehta_restaurant/features/menu/menu_management_screen.dart';
import 'package:mehta_restaurant/features/menu/digital_menu_screen.dart';
import 'package:mehta_restaurant/features/orders/order_screen.dart';

void main() {
  test('An older fetch cannot restore deleted items or collections', () async {
    final items = Completer<List<MenuItem>?>();
    final cats = Completer<List<MenuCollection>?>();
    final c = ProviderContainer(
      overrides: [
        menuItemsLoaderProvider.overrideWithValue(() => items.future),
        menuCollectionsLoaderProvider.overrideWithValue(() => cats.future),
      ],
    );
    addTearDown(c.dispose);
    final before = c.read(menuProvider);
    final collections = c.read(menuCollectionsProvider);
    final menu = c.read(menuProvider.notifier);
    final groups = c.read(menuCollectionsProvider.notifier);
    final refresh = Future.wait([menu.syncWithCloud(), groups.syncWithCloud()]);
    expect(await menu.deleteItem(before.first.id), isTrue);
    expect(
      (await groups.deleteCollection(collections.first.id, reassignTo: collections.last.name)).success,
      isTrue,
    );
    items.complete(before);
    cats.complete(collections);
    await refresh;
    expect(c.read(menuProvider).any((m) => m.id == before.first.id), isFalse);
    expect(c.read(menuCollectionsProvider).any((g) => g.id == collections.first.id), isFalse);
    expect(await menu.updateItem(before.first), isFalse);
    expect(c.read(salesCategoriesProvider), isNot(contains(collections.first.name)));
  });

  testWidgets('Cloud deletion clears the active filter, item editor and sales menus', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 850);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    var groups = [const MenuCollection(id: 'cat', name: 'Sweets', displayOrder: 0)];
    var items = [MenuItem(id: 'item', name: 'Test sweet', sku: 'TS', price: 50, category: 'Sweets')];
    final c = ProviderContainer(
      overrides: [
        menuItemsLoaderProvider.overrideWithValue(() async => items),
        menuCollectionsLoaderProvider.overrideWithValue(() async => groups),
      ],
    );
    addTearDown(c.dispose);
    Future<void> refresh() async {
      await c.read(menuProvider.notifier).syncWithCloud();
      await c.read(menuCollectionsProvider.notifier).syncWithCloud();
      await t.pumpAndSettle();
    }

    Future<void> show(Widget screen) async {
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(key: UniqueKey(), home: screen),
        ),
      );
      await t.pumpAndSettle();
    }

    await refresh();
    await show(const MenuManagementScreen());
    await t.tap(find.widgetWithText(ChoiceChip, 'Sweets'));
    await t.pumpAndSettle();
    groups = [];
    await refresh();
    expect(find.text('Sweets'), findsNothing);
    expect(find.text('Unassigned (1)'), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All')).selected, isTrue);
    for (final screen in [const OrderScreen(tableNumber: 'T01'), const DigitalMenuScreen()]) {
      await show(screen);
      expect(find.text('Sweets'), findsNothing);
      expect(find.text('Test sweet'), findsNothing);
    }
    await show(const MenuManagementScreen());
    await t.tap(find.byTooltip('Edit Item'));
    await t.pumpAndSettle();
    expect(find.text('Sweets'), findsNothing);
    items = [];
    await refresh();
    expect(find.text('Test sweet'), findsNothing);
    expect(find.text('This item was removed.'), findsOneWidget);
    expect(c.read(menuProvider), isEmpty);
    expect(c.read(menuCollectionsProvider), isEmpty);
  });
}
