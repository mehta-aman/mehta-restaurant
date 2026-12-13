import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/menu/digital_menu_screen.dart';
import 'package:mehta_restaurant/features/menu/manage_collections_dialog.dart';
import 'package:mehta_restaurant/features/menu/menu_management_screen.dart';
import 'package:mehta_restaurant/features/orders/order_screen.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MenuCollectionsNotifier Unit Tests', () {
    test('Seeds default collections matching initial menu categories', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final collections = container.read(menuCollectionsProvider);
      expect(collections.length, equals(7));
      expect(collections.first.name, equals('Starters'));
      expect(collections.every((c) => c.isActive), isTrue);
    });

    test('addCollection creates collection and rejects empty or duplicate names', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(menuCollectionsProvider.notifier);

      final emptyRes = await notifier.addCollection('   ');
      expect(emptyRes.success, isFalse);

      final dupRes = await notifier.addCollection('starters');
      expect(dupRes.success, isFalse);

      final okRes = await notifier.addCollection('Thalis');
      expect(okRes.success, isTrue);

      final collections = container.read(menuCollectionsProvider);
      expect(collections.any((c) => c.name == 'Thalis'), isTrue);
    });

    test('renameCollection updates collection name and cascades to all menu items', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(menuCollectionsProvider.notifier);

      final startersCol = container.read(menuCollectionsProvider).firstWhere((c) => c.name == 'Starters');
      final initialStarterCount =
          container.read(menuProvider).where((m) => m.category == 'Starters').length;
      expect(initialStarterCount, greaterThan(0));

      final res = await notifier.renameCollection(startersCol.id, 'Appetizers');
      expect(res.success, isTrue);

      expect(container.read(menuCollectionsProvider).any((c) => c.name == 'Appetizers'), isTrue);
      expect(container.read(menuCollectionsProvider).any((c) => c.name == 'Starters'), isFalse);

      final menuAfter = container.read(menuProvider);
      expect(menuAfter.where((m) => m.category == 'Starters').length, equals(0));
      expect(menuAfter.where((m) => m.category == 'Appetizers').length, equals(initialStarterCount));
    });

    test('toggleCollectionActive and moveCollection update visibility and displayOrder', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(menuCollectionsProvider.notifier);

      final second = container.read(menuCollectionsProvider)[1];
      await notifier.toggleCollectionActive(second.id);
      expect(
        container.read(menuCollectionsProvider).firstWhere((c) => c.id == second.id).isActive,
        isFalse,
      );

      await notifier.moveCollection(second.id, -1);
      final reordered = container.read(menuCollectionsProvider);
      expect(reordered[0].id, equals(second.id));
      expect(reordered[0].displayOrder, equals(0));
      expect(reordered[1].displayOrder, equals(1));
    });

    test('deleteCollection requires target collection when non-empty and reassigns items', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(menuCollectionsProvider.notifier);

      final breads = container.read(menuCollectionsProvider).firstWhere((c) => c.name == 'Breads');
      final breadItemCount = container.read(menuProvider).where((m) => m.category == 'Breads').length;
      final mainCountBefore =
          container.read(menuProvider).where((m) => m.category == 'Main Course').length;

      final failRes = await notifier.deleteCollection(breads.id);
      expect(failRes.success, isFalse);

      final okRes = await notifier.deleteCollection(breads.id, reassignTo: 'Main Course');
      expect(okRes.success, isTrue);

      expect(container.read(menuCollectionsProvider).any((c) => c.id == breads.id), isFalse);
      expect(container.read(menuProvider).where((m) => m.category == 'Breads'), isEmpty);
      expect(
        container.read(menuProvider).where((m) => m.category == 'Main Course').length,
        equals(mainCountBefore + breadItemCount),
      );
    });
  });

  group('Menu Collections UI & Visibility Tests', () {
    testWidgets('Owner can open ManageCollectionsDialog and create a new collection', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: MenuManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Collections'), findsOneWidget);
      await tester.tap(find.text('Collections'));
      await tester.pumpAndSettle();

      expect(find.byType(ManageCollectionsDialog), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'New Collection Name'),
        'Special Thalis',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.text('Special Thalis'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Newly created empty collection is immediately selectable in filter bar
      expect(find.widgetWithText(ChoiceChip, 'Special Thalis'), findsOneWidget);
    });

    testWidgets('Owner can create a new collection inline from Add Menu Item dialog', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: MenuManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Menu Item'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'New'));
      await tester.pumpAndSettle();

      expect(find.text('New Menu Collection'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Collection Name'),
        'Sweets',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: find.byType(AlertDialog), matching: find.text('Sweets')),
        findsOneWidget,
      );
      expect(find.widgetWithText(ChoiceChip, 'Sweets'), findsOneWidget);
    });

    testWidgets('Waiter cannot open ManageCollectionsDialog without manager PIN', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final waiter = container.read(staffDirectoryProvider).firstWhere((s) => s.role == StaffRole.waiter);
      container.read(staffSessionProvider.notifier).loginDirect(waiter);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: MenuManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Collections'));
      await tester.pumpAndSettle();

      expect(find.byType(ManageCollectionsDialog), findsNothing);
      expect(find.textContaining('Manager PIN required to manage collections'), findsOneWidget);
    });

    testWidgets('Hidden collections are excluded from OrderScreen and DigitalMenuScreen', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final dessertsCol =
          container.read(menuCollectionsProvider).firstWhere((c) => c.name == 'Desserts');
      await container.read(menuCollectionsProvider.notifier).toggleCollectionActive(dessertsCol.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: OrderScreen(tableNumber: 'T01'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'Desserts'), findsNothing);
      expect(find.text('Gulab Jamun (2 pcs)'), findsNothing);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: DigitalMenuScreen(tableNumber: 'T01'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'Desserts'), findsNothing);
      expect(find.text('Gulab Jamun (2 pcs)'), findsNothing);
    });

    testWidgets('Owner can rescue an unassigned item by selecting a collection in Edit Item dialog', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final cloudContainer = ProviderContainer(
        overrides: [
          menuCollectionsLoaderProvider.overrideWithValue(
            () async => [const MenuCollection(id: 'c_desserts', name: 'Desserts', displayOrder: 0)],
          ),
          menuItemsLoaderProvider.overrideWithValue(
            () async => [
              MenuItem(
                id: 'orphan_1',
                name: 'Kesar Jalebi',
                sku: 'ORPH-01',
                price: 120,
                category: 'Sweets',
              ),
            ],
          ),
        ],
      );
      addTearDown(cloudContainer.dispose);
      await cloudContainer.read(menuCollectionsProvider.notifier).syncWithCloud();
      await cloudContainer.read(menuProvider.notifier).syncWithCloud();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: cloudContainer,
          child: const MaterialApp(
            home: MenuManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unassigned (1)'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit Item'));
      await tester.pumpAndSettle();

      expect(
        find.text('Unassigned — choose or create a collection to restore this item to POS.'),
        findsOneWidget,
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desserts').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Unassigned (1)'), findsNothing);
      expect(cloudContainer.read(menuProvider).single.category, equals('Desserts'));
    });

    testWidgets('Inline collection creation displays validation error inside Add Menu Item dialog', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: MenuManagementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Menu Item'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'New'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Collection Name'),
        'All',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('This name is reserved for a menu filter.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Owner can quickly rename a menu item from mobile card', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: MenuManagementScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Rename Item Name').first);
      await tester.pumpAndSettle();

      expect(find.text('Rename Menu Item'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Item / Dish Name'),
        'Special Paneer Tikka',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save Name'));
      await tester.pumpAndSettle();

      expect(find.text('Special Paneer Tikka'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
