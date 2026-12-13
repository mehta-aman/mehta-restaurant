import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/kitchen_audio_service.dart';
import '../services/supabase_service.dart';
import 'payroll_provider.dart';

const _uuid = Uuid();

// --- 1. SETTINGS PROVIDER ---
class SettingsNotifier extends Notifier<RestaurantSettings> {
  @override
  RestaurantSettings build() => RestaurantSettings();

  Future<bool> toggleGst(bool enabled) async {
    state = state.copyWith(gstEnabled: enabled);
    ref.read(ordersProvider.notifier).applyTaxSettings(
      gstEnabled: state.gstEnabled,
      taxRate: state.taxRate,
    );
    if (SupabaseService.isInitialized) {
      return SupabaseService.saveRestaurantSettings(state);
    }
    return true;
  }

  Future<bool> toggleInventoryTracking(bool enabled) async {
    state = state.copyWith(inventoryTrackingEnabled: enabled);
    if (SupabaseService.isInitialized) {
      return SupabaseService.saveRestaurantSettings(state);
    }
    return true;
  }

  Future<bool> updateSettings({
    String? name,
    String? tagline,
    String? address,
    String? phone,
    String? email,
    String? gstin,
    double? taxRate,
    double? serviceChargeRate,
    String? invoicePrefix,
    String? upiId,
    String? upiPayeeName,
    bool? inventoryTrackingEnabled,
    String? receiptFooterNote,
    int? thermalPaperWidth,
    bool? autoPrintReceipt,
  }) async {
    state = state.copyWith(
      restaurantName: name,
      tagline: tagline,
      address: address,
      phone: phone,
      email: email,
      gstin: gstin,
      taxRate: taxRate,
      serviceChargeRate: serviceChargeRate,
      invoicePrefix: invoicePrefix,
      upiId: upiId,
      upiPayeeName: upiPayeeName,
      inventoryTrackingEnabled: inventoryTrackingEnabled,
      receiptFooterNote: receiptFooterNote,
      thermalPaperWidth: thermalPaperWidth,
      autoPrintReceipt: autoPrintReceipt,
    );
    ref.read(ordersProvider.notifier).applyTaxSettings(
      gstEnabled: state.gstEnabled,
      taxRate: state.taxRate,
    );
    if (SupabaseService.isInitialized) {
      return SupabaseService.saveRestaurantSettings(state);
    }
    return true;
  }

  Future<void> syncWithCloud() async {
    final cloudSettings = await SupabaseService.fetchRestaurantSettings();
    if (cloudSettings != null) {
      state = cloudSettings;
      ref.read(ordersProvider.notifier).applyTaxSettings(
        gstEnabled: cloudSettings.gstEnabled,
        taxRate: cloudSettings.taxRate,
      );
    }
  }

  String getNextInvoiceNumber() {
    final num = state.nextInvoiceNumber;
    state = state.copyWith(nextInvoiceNumber: num + 1);
    return '${state.invoicePrefix}${num.toString().padLeft(6, '0')}';
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, RestaurantSettings>(SettingsNotifier.new);

// --- 2. TABLES PROVIDER (10 Tables) ---
// --- 2. TABLES PROVIDER (Full CRUD, Section & Capacity Management) ---
class TablesNotifier extends Notifier<List<RestaurantTable>> {
  @override
  List<RestaurantTable> build() {
    if (SupabaseService.isInitialized) return [];

    final initialConfigs = [
      (num: 'T01', name: 'Window Booth 1', section: 'Indoor AC', cap: 4),
      (num: 'T02', name: 'Window Booth 2', section: 'Indoor AC', cap: 4),
      (num: 'T03', name: 'Main Hall Centre', section: 'Indoor AC', cap: 6),
      (num: 'T04', name: 'Family Round Table', section: 'Indoor AC', cap: 6),
      (num: 'T05', name: 'Executive Corner', section: 'Indoor AC', cap: 4),
      (num: 'T06', name: 'VIP Dining Lounge', section: 'Indoor AC', cap: 10),
      (num: 'T07', name: 'Garden Lawn Gazebo', section: 'Outdoor Lawn', cap: 6),
      (num: 'T08', name: 'Garden Lawn Corner', section: 'Outdoor Lawn', cap: 4),
      (num: 'T09', name: 'Rooftop Open Sky 1', section: 'Rooftop Terrace', cap: 4),
      (num: 'T10', name: 'Rooftop Skyline Cabana', section: 'Rooftop Terrace', cap: 6),
    ];

    return List.generate(initialConfigs.length, (index) {
      final cfg = initialConfigs[index];
      return RestaurantTable(
        id: 'tbl-$index',
        tableNumber: cfg.num,
        name: cfg.name,
        section: cfg.section,
        capacity: cfg.cap,
        status: TableState.available,
      );
    });
  }

  /// Create a new table
  ({bool success, String? error}) addTable({
    required String tableNumber,
    String? name,
    required String section,
    required int capacity,
  }) {
    final cleanNum = tableNumber.trim().toUpperCase();
    if (cleanNum.isEmpty) {
      return (success: false, error: 'Table number cannot be empty.');
    }
    if (state.any((t) => t.tableNumber.toUpperCase() == cleanNum)) {
      return (success: false, error: 'Table $cleanNum already exists! Please use a unique number.');
    }

    final newTable = RestaurantTable(
      id: 'tbl-${DateTime.now().millisecondsSinceEpoch}',
      tableNumber: cleanNum,
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : 'Table $cleanNum',
      section: section.trim().isNotEmpty ? section.trim() : 'Indoor AC',
      capacity: capacity.clamp(1, 50),
      status: TableState.available,
    );

    state = [...state, newTable];

    if (SupabaseService.isInitialized) {
      SupabaseService.updateTable(newTable);
    }

    return (success: true, error: null);
  }

  /// Update existing table name, number, section, and sitting capacity
  ({bool success, String? error}) updateTableDetails({
    required String id,
    required String newTableNumber,
    required String newName,
    required String newSection,
    required int newCapacity,
  }) {
    final cleanNum = newTableNumber.trim().toUpperCase();
    if (cleanNum.isEmpty) {
      return (success: false, error: 'Table number cannot be empty.');
    }
    if (state.any((t) => t.id != id && t.tableNumber.toUpperCase() == cleanNum)) {
      return (success: false, error: 'Another table is already using number $cleanNum.');
    }

    final index = state.indexWhere((t) => t.id == id);
    if (index == -1) {
      return (success: false, error: 'Table not found.');
    }

    final oldTable = state[index];
    final oldTableNumber = oldTable.tableNumber;

    final updated = oldTable.copyWith(
      tableNumber: cleanNum,
      name: newName.trim(),
      section: newSection.trim().isNotEmpty ? newSection.trim() : 'Indoor AC',
      capacity: newCapacity.clamp(1, 50),
    );

    state = [
      for (int i = 0; i < state.length; i++)
        if (i == index)
          updated
        else if (state[i].mergedInto == oldTableNumber)
          state[i].copyWith(mergedInto: cleanNum)
        else if (state[i].mergedTables.contains(oldTableNumber))
          state[i].copyWith(
            mergedTables: state[i].mergedTables.map((t) => t == oldTableNumber ? cleanNum : t).toList(),
          )
        else
          state[i],
    ];

    if (SupabaseService.isInitialized) {
      SupabaseService.updateTable(updated);
    }

    return (success: true, error: null);
  }

  /// Delete a table safely
  ({bool success, String? error}) deleteTable(String id) {
    final index = state.indexWhere((t) => t.id == id);
    if (index == -1) {
      return (success: false, error: 'Table not found.');
    }

    final table = state[index];

    // Safeguard 1: Do not delete if occupied or billing
    if (table.status != TableState.available || table.activeOrderId != null) {
      return (
        success: false,
        error: 'Cannot delete ${table.tableNumber} while it is occupied or has an active order. Please free the table first.'
      );
    }

    // Safeguard 2: Do not delete if merged
    if (table.isMergedMaster || table.isMergedSecondary) {
      return (
        success: false,
        error: 'Cannot delete ${table.tableNumber} while it is part of a merged table group. Unmerge it first.'
      );
    }

    state = state.where((t) => t.id != id).toList();

    if (SupabaseService.isInitialized) {
      SupabaseService.deleteTable(id);
    }

    return (success: true, error: null);
  }

  void occupyTable(String tableNumber, int guests, String orderId) {
    state = [
      for (final table in state)
        if (table.tableNumber == tableNumber)
          table.copyWith(
            status: TableState.occupied,
            guestCount: guests,
            activeOrderId: orderId,
            openedAt: table.openedAt ?? DateTime.now(),
          )
        else
          table,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.firstWhere((t) => t.tableNumber == tableNumber);
      SupabaseService.updateTable(updated);
    }
  }

  void requestBill(String tableNumber) {
    state = [
      for (final table in state)
        if (table.tableNumber == tableNumber)
          table.copyWith(status: TableState.billing)
        else
          table,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.firstWhere((t) => t.tableNumber == tableNumber);
      SupabaseService.updateTable(updated);
    }
  }

  void setTableCleaning(String tableNumber) {
    state = [
      for (final table in state)
        if (table.tableNumber == tableNumber)
          table.copyWith(status: TableState.cleaning)
        else
          table,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.firstWhere((t) => t.tableNumber == tableNumber);
      SupabaseService.updateTable(updated);
    }
  }

  void mergeTables({
    required String masterTableNumber,
    required List<String> secondaryTableNumbers,
  }) {
    state = [
      for (final table in state)
        if (table.tableNumber == masterTableNumber)
          table.copyWith(
            mergedTables: {
              ...table.mergedTables,
              ...secondaryTableNumbers,
            }.toList(),
            status: table.status == TableState.available ? TableState.occupied : table.status,
            openedAt: table.openedAt ?? DateTime.now(),
          )
        else if (secondaryTableNumbers.contains(table.tableNumber))
          table.copyWith(
            mergedInto: masterTableNumber,
            status: TableState.occupied,
            activeOrderId: null,
          )
        else
          table,
    ];
    if (SupabaseService.isInitialized) {
      for (final t in state) {
        if (t.tableNumber == masterTableNumber || secondaryTableNumbers.contains(t.tableNumber)) {
          SupabaseService.updateTable(t);
        }
      }
    }
  }

  void unmergeTable(String tableNumber) {
    final current = state.firstWhere((t) => t.tableNumber == tableNumber, orElse: () => state.first);
    if (current.isMergedMaster) {
      final secondaries = List<String>.from(current.mergedTables);
      state = [
        for (final table in state)
          if (table.tableNumber == tableNumber)
            table.copyWith(mergedTables: const [])
          else if (secondaries.contains(table.tableNumber))
            table.copyWith(
              status: TableState.available,
              guestCount: 0,
              clearActiveOrderId: true,
              clearOpenedAt: true,
              clearMergedInto: true,
              mergedTables: const [],
            )
          else
            table,
      ];
    } else if (current.isMergedSecondary) {
      final masterNum = current.mergedInto!;
      state = [
        for (final table in state)
          if (table.tableNumber == masterNum)
            table.copyWith(
              mergedTables: table.mergedTables.where((t) => t != tableNumber).toList(),
            )
          else if (table.tableNumber == tableNumber)
            table.copyWith(
              status: TableState.available,
              guestCount: 0,
              clearActiveOrderId: true,
              clearOpenedAt: true,
              clearMergedInto: true,
              mergedTables: const [],
            )
          else
            table,
      ];
    }
    if (SupabaseService.isInitialized) {
      for (final t in state) {
        SupabaseService.updateTable(t);
      }
    }
  }

  void releaseTable(String tableNumber) {
    final current = state.where((t) => t.tableNumber == tableNumber).toList();
    final secondaries = current.isNotEmpty ? current.first.mergedTables : <String>[];

    state = [
      for (final table in state)
        if (table.tableNumber == tableNumber || secondaries.contains(table.tableNumber))
          table.copyWith(
            status: TableState.available,
            guestCount: 0,
            clearActiveOrderId: true,
            clearOpenedAt: true,
            clearMergedInto: true,
            mergedTables: const [],
          )
        else
          table,
    ];
    if (SupabaseService.isInitialized) {
      for (final t in state) {
        if (t.tableNumber == tableNumber || secondaries.contains(t.tableNumber)) {
          SupabaseService.updateTable(t);
        }
      }
    }
  }

  void toggleTableEnabled(String tableNumber) {
    state = [
      for (final table in state)
        if (table.tableNumber == tableNumber)
          table.copyWith(isEnabled: !table.isEnabled)
        else
          table,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.firstWhere((t) => t.tableNumber == tableNumber);
      SupabaseService.updateTable(updated);
    }
  }

  void forceResetTable(String tableNumber) {
    releaseTable(tableNumber);
  }

  Future<void> syncWithCloud() async {
    final cloudTables = await SupabaseService.fetchTables();
    if (cloudTables != null) {
      state = cloudTables;
    }
  }
}

final tablesProvider = NotifierProvider<TablesNotifier, List<RestaurantTable>>(TablesNotifier.new);

// --- 3. DYNAMIC MENU NOTIFIER PROVIDER (Full Add/Edit/Delete/Stock Control) ---
class MenuNotifier extends Notifier<List<MenuItem>> {
  @override
  List<MenuItem> build() {
    if (SupabaseService.requiresCloud) return [];
    return [
      // Starters
      MenuItem(id: '1', name: 'Paneer Tikka', sku: 'STR-01', price: 220, category: 'Starters'),
      MenuItem(id: '2', name: 'Hara Bhara Kabab', sku: 'STR-02', price: 180, category: 'Starters'),
      MenuItem(id: '3', name: 'Veg Crispy', sku: 'STR-03', price: 190, category: 'Starters'),
      MenuItem(id: '4', name: 'Veg Spring Roll', sku: 'STR-04', price: 160, category: 'Starters'),
      MenuItem(id: '5', name: 'Crispy Corn Salt & Pepper', sku: 'STR-05', price: 170, category: 'Starters'),
      MenuItem(id: '6', name: 'Chilli Paneer Dry', sku: 'STR-06', price: 210, category: 'Starters'),

      // Main Course
      MenuItem(id: '7', name: 'Paneer Butter Masala', sku: 'MNC-01', price: 240, category: 'Main Course'),
      MenuItem(id: '8', name: 'Kadhai Paneer', sku: 'MNC-02', price: 250, category: 'Main Course'),
      MenuItem(id: '9', name: 'Shahi Paneer', sku: 'MNC-03', price: 260, category: 'Main Course'),
      MenuItem(id: '10', name: 'Dal Makhani', sku: 'MNC-04', price: 210, category: 'Main Course'),
      MenuItem(id: '11', name: 'Dal Tadka (Yellow)', sku: 'MNC-05', price: 170, category: 'Main Course'),
      MenuItem(id: '12', name: 'Mix Vegetable', sku: 'MNC-06', price: 190, category: 'Main Course'),
      MenuItem(id: '13', name: 'Chana Masala', sku: 'MNC-07', price: 180, category: 'Main Course'),
      MenuItem(id: '14', name: 'Malai Kofta', sku: 'MNC-08', price: 260, category: 'Main Course'),
      MenuItem(id: '15', name: 'Mushroom Do Pyaza', sku: 'MNC-09', price: 240, category: 'Main Course'),
      MenuItem(id: '16', name: 'Aloo Gobi Adraki', sku: 'MNC-10', price: 160, category: 'Main Course'),

      // Breads & Roti
      MenuItem(id: '17', name: 'Tandoori Roti Plain', sku: 'BRD-01', price: 15, category: 'Breads'),
      MenuItem(id: '18', name: 'Tandoori Butter Roti', sku: 'BRD-02', price: 20, category: 'Breads'),
      MenuItem(id: '19', name: 'Butter Naan', sku: 'BRD-03', price: 45, category: 'Breads'),
      MenuItem(id: '20', name: 'Garlic Naan', sku: 'BRD-04', price: 60, category: 'Breads'),
      MenuItem(id: '21', name: 'Lachha Paratha', sku: 'BRD-05', price: 40, category: 'Breads'),
      MenuItem(id: '22', name: 'Missi Roti', sku: 'BRD-06', price: 35, category: 'Breads'),

      // Rice & Biryani
      MenuItem(id: '23', name: 'Steamed Plain Rice', sku: 'RIC-01', price: 110, category: 'Rice'),
      MenuItem(id: '24', name: 'Jeera Rice', sku: 'RIC-02', price: 130, category: 'Rice'),
      MenuItem(id: '25', name: 'Veg Pulao', sku: 'RIC-03', price: 160, category: 'Rice'),
      MenuItem(id: '26', name: 'Special Veg Biryani with Raita', sku: 'RIC-04', price: 220, category: 'Rice'),

      // Desserts
      MenuItem(id: '27', name: 'Gulab Jamun (2 pcs)', sku: 'DES-01', price: 60, category: 'Desserts'),
      MenuItem(id: '28', name: 'Rasgulla (2 pcs)', sku: 'DES-02', price: 60, category: 'Desserts'),
      MenuItem(id: '29', name: 'Vanilla Ice Cream', sku: 'DES-03', price: 50, category: 'Desserts'),
      MenuItem(id: '30', name: 'Kesar Pista Kulfi', sku: 'DES-04', price: 70, category: 'Desserts'),

      // Packaged Snacks & Namkeen (Bikaji)
      MenuItem(id: '31', name: 'Bikaji Bhujia (200g)', sku: 'PKG-01', price: 65, category: 'Packaged Snacks', isPackaged: true, stockQuantity: 24, lowStockThreshold: 5),
      MenuItem(id: '32', name: 'Bikaji All-in-One (200g)', sku: 'PKG-02', price: 65, category: 'Packaged Snacks', isPackaged: true, stockQuantity: 18, lowStockThreshold: 5),
      MenuItem(id: '33', name: 'Bikaji Navratna Mixture', sku: 'PKG-03', price: 65, category: 'Packaged Snacks', isPackaged: true, stockQuantity: 4, lowStockThreshold: 5),
      MenuItem(id: '34', name: 'Parle-G Biscuit Pack', sku: 'PKG-04', price: 10, category: 'Packaged Snacks', isPackaged: true, stockQuantity: 30, lowStockThreshold: 10),
      MenuItem(id: '35', name: 'Britannia Good Day Butter', sku: 'PKG-05', price: 25, category: 'Packaged Snacks', isPackaged: true, stockQuantity: 2, lowStockThreshold: 5),

      // Beverages & Cold Drinks
      MenuItem(id: '36', name: 'Packaged Mineral Water (1L)', sku: 'BEV-01', price: 20, category: 'Beverages', isPackaged: true, stockQuantity: 48, lowStockThreshold: 12),
      MenuItem(id: '37', name: 'Thums Up (250ml Can)', sku: 'BEV-02', price: 35, category: 'Beverages', isPackaged: true, stockQuantity: 15, lowStockThreshold: 6),
      MenuItem(id: '38', name: 'Coca Cola (250ml Can)', sku: 'BEV-03', price: 35, category: 'Beverages', isPackaged: true, stockQuantity: 0, lowStockThreshold: 6, isAvailable: true),
      MenuItem(id: '39', name: 'Cold Drink Bottle (750ml)', sku: 'BEV-04', price: 50, category: 'Beverages', isPackaged: true, stockQuantity: 12, lowStockThreshold: 4),
      MenuItem(id: '40', name: 'Fresh Sweet Lassi', sku: 'BEV-05', price: 60, category: 'Beverages'),
    ];
  }

  int _revision = 0;

  Future<bool> addItem(MenuItem item) => _save(item, create: true);
  Future<bool> updateItem(MenuItem item) => _save(item, create: false);

  Future<bool> _save(MenuItem item, {required bool create}) async {
    final old = state.where((m) => m.id == item.id).firstOrNull;
    if (create != (old == null)) return false;
    final collection = ref.read(menuCollectionsProvider).where(
      (c) => c.name.trim().toLowerCase() == item.category.trim().toLowerCase(),
    ).firstOrNull;
    if (collection == null && !create) return false;
    if (SupabaseService.isInitialized) {
      if (collection == null) return false;
      final ok = await SupabaseService.saveMenuItem(
        item.copyWith(category: collection.name), create: create, collectionId: collection.id,
        includePricingMode: old?.soldByWeight == true,
      );
      if (!ok) {
        await syncWithCloud();
        return false;
      }
    }
    _revision++;
    state = [
      for (final current in state) if (current.id == item.id) item else current,
      if (create && !state.any((m) => m.id == item.id)) item,
    ];
    return true;
  }

  Future<bool> moveItemsToCollection(Set<String> ids, String collectionId) async {
    final staff = ref.read(currentStaffProvider);
    final canEdit = ref.read(rolePermissionsProvider).isCapabilityAllowed(staff.role, StaffCapability.editMenu);
    if (!canEdit || ids.isEmpty) return false;
    final target = ref.read(menuCollectionsProvider).where((c) => c.id == collectionId).firstOrNull;
    if (target == null || state.where((item) => ids.contains(item.id)).length != ids.length) {
      return false;
    }
    if (SupabaseService.isInitialized && !await SupabaseService.moveMenuItems(ids, target)) {
      await syncWithCloud();
      return false;
    }
    _revision++;
    state = [
      for (final item in state)
        if (ids.contains(item.id)) item.copyWith(category: target.name) else item,
    ];
    return true;
  }

  /// Updates the category label of all menu items belonging to [oldCategory] locally.
  void reassignCategory(String oldCategory, String newCategory) {
    final oldKey = oldCategory.trim().toLowerCase();
    final target = newCategory.trim();
    if (oldKey.isEmpty || target.isEmpty) return;
    _revision++;

    state = [
      for (final item in state)
        if (item.category.trim().toLowerCase() == oldKey)
          item.copyWith(category: target)
        else
          item,
    ];
  }

  Future<bool> deleteItem(String id) async {
    if (SupabaseService.isInitialized && !await SupabaseService.deleteMenuItem(id)) {
      await syncWithCloud();
      return !state.any((item) => item.id == id);
    }
    _revision++;
    state = state.where((item) => item.id != id).toList();
    return true;
  }

  Future<void> _persistStock(MenuItem item, {bool availabilityOnly = false}) async {
    if (!await SupabaseService.updateMenuStock(item, availabilityOnly: availabilityOnly)) {
      await syncWithCloud();
    }
  }

  void toggleAvailability(String id) {
    state = [
      for (final item in state)
        if (item.id == id)
          item.copyWith(isAvailable: !item.isAvailable)
        else
          item,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.where((it) => it.id == id).firstOrNull;
      if (updated != null) _persistStock(updated, availabilityOnly: true);
    }
  }

  void decrementStock(String menuItemId, int quantity) {
    state = [
      for (final item in state)
        if (item.id == menuItemId && item.isStockTracked)
          item.copyWith(
            stockQuantity: (item.stockQuantity - quantity).clamp(0, 99999),
            isAvailable: (item.stockQuantity - quantity) > 0,
          )
        else
          item,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.where((it) => it.id == menuItemId).firstOrNull;
      if (updated != null) _persistStock(updated);
    }
  }

  void restockItem(String menuItemId, int addQuantity) {
    state = [
      for (final item in state)
        if (item.id == menuItemId)
          item.copyWith(
            stockQuantity: (item.stockQuantity < 0 ? 0 : item.stockQuantity) + addQuantity,
            isAvailable: true,
          )
        else
          item,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.where((it) => it.id == menuItemId).firstOrNull;
      if (updated != null) _persistStock(updated);
    }
  }

  void setStock(String menuItemId, int newQuantity, {int? threshold}) {
    state = [
      for (final item in state)
        if (item.id == menuItemId)
          item.copyWith(
            stockQuantity: newQuantity,
            lowStockThreshold: threshold ?? item.lowStockThreshold,
            isAvailable: newQuantity > 0,
          )
        else
          item,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.where((it) => it.id == menuItemId).firstOrNull;
      if (updated != null) _persistStock(updated);
    }
  }

  Future<void> syncWithCloud() async {
    final revision = ++_revision;
    final cloudItems = await ref.read(menuItemsLoaderProvider)();
    if (ref.mounted && revision == _revision && cloudItems != null) {
      state = cloudItems;
    }
  }

  void setAllItems(List<MenuItem> items) {
    _revision++;
    state = items;
  }
}

final menuItemsLoaderProvider = Provider((ref) => SupabaseService.fetchMenuItems);
final menuCollectionsLoaderProvider = Provider((ref) => SupabaseService.fetchMenuCategories);

final menuProvider = NotifierProvider<MenuNotifier, List<MenuItem>>(MenuNotifier.new);

// --- 3B. MANAGEABLE MENU COLLECTIONS / CATEGORIES PROVIDER ---
class MenuCollectionsNotifier extends Notifier<List<MenuCollection>> {
  @override
  List<MenuCollection> build() {
    if (SupabaseService.requiresCloud) return [];
    const defaults = [
      'Starters',
      'Main Course',
      'Breads',
      'Rice',
      'Desserts',
      'Packaged Snacks',
      'Beverages',
    ];
    return [
      for (int i = 0; i < defaults.length; i++)
        MenuCollection(
          id: 'col_${i + 1}',
          name: defaults[i],
          displayOrder: i,
          isActive: true,
        ),
    ];
  }

  int _revision = 0;

  Future<({bool success, String? message})> _failedWrite() async {
    final reason = SupabaseService.lastCategoryError;
    await Future.wait([syncWithCloud(), ref.read(menuProvider.notifier).syncWithCloud()]);
    return (
      success: false,
      message: reason ?? 'Could not save the collection. Check the connection and try again.',
    );
  }

  Future<({bool success, String? message})> addCollection(
    String name, {
    bool isActive = true,
  }) async {
    final trimmed = name.trim();
    if (trimmed.toLowerCase() == 'all' || trimmed.startsWith('⚠️ Low Stock')) {
      return (success: false, message: 'This name is reserved for a menu filter.');
    }
    if (trimmed.isEmpty) {
      return (success: false, message: 'Collection name cannot be empty.');
    }
    if (state.any((c) => c.name.trim().toLowerCase() == trimmed.toLowerCase())) {
      return (success: false, message: 'Collection "$trimmed" already exists.');
    }

    final created = MenuCollection(
      id: _uuid.v4(),
      name: trimmed,
      displayOrder: state.length,
      isActive: isActive,
    );
    if (SupabaseService.isInitialized && !await SupabaseService.saveMenuCategory(created, create: true)) {
      return _failedWrite();
    }
    _revision++;
    if (!state.any((c)=> c.id == created.id)) state = [...state, created];
    return (success: true, message: null);
  }

  Future<({bool success, String? message})> renameCollection(
    String id,
    String newName,
  ) async {
    final trimmed = newName.trim();
    if (trimmed.toLowerCase() == 'all' || trimmed.startsWith('⚠️ Low Stock')) {
      return (success: false, message: 'This name is reserved for a menu filter.');
    }
    if (trimmed.isEmpty) {
      return (success: false, message: 'Collection name cannot be empty.');
    }

    final existing = state.where((c) => c.id == id).firstOrNull;
    if (existing == null) {
      return (success: false, message: 'Collection not found.');
    }

    final collision = state.any(
      (c) => c.id != id && c.name.trim().toLowerCase() == trimmed.toLowerCase(),
    );
    if (collision) {
      return (success: false, message: 'Another collection named "$trimmed" already exists.');
    }

    final oldName = existing.name;
    if (SupabaseService.isInitialized && !await SupabaseService.changeMenuCategory(existing, renameTo: trimmed)) {
      return _failedWrite();
    }
    _revision++;
    state = [
      for (final col in state)
        if (col.id == id) col.copyWith(name: trimmed) else col,
    ];

    // Cascade rename to all menu items belonging to the old collection
    ref.read(menuProvider.notifier).reassignCategory(oldName, trimmed);

    return (success: true, message: null);
  }

  Future<({bool success, String? message})> toggleCollectionActive(String id) async {
    final existing = state.where((c)=>c.id==id).firstOrNull;
    if (existing == null) return (success:false,message:'Collection not found.');
    final updated = existing.copyWith(isActive:!existing.isActive);
    if (SupabaseService.isInitialized && !await SupabaseService.saveMenuCategory(updated, create:false)) {
      return _failedWrite();
    }
    _revision++;
    state = [for(final c in state) if(c.id==id) c.copyWith(isActive:updated.isActive) else c];
    return (success: true, message: null);
  }

  Future<({bool success, String? message})> reorderCollections(
    int oldIndex,
    int newIndex, {
    bool adjustForRemoval = false,
  }) async {
    if (oldIndex < 0 || oldIndex >= state.length) return (success: true, message: null);
    final list = [...state];
    if (adjustForRemoval && newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= list.length) return (success: true, message: null);

    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);

    final reindexed = [
      for (int i = 0; i < list.length; i++) list[i].copyWith(displayOrder: i),
    ];
    _revision++;
    state = reindexed;

    if (SupabaseService.isInitialized && !await SupabaseService.updateMenuCategoriesOrder(reindexed)) {
      return _failedWrite();
    }
    return (success: true, message: null);
  }

  Future<({bool success, String? message})> moveCollection(String id, int delta) async {
    final idx = state.indexWhere((c) => c.id == id);
    if (idx == -1) return (success: false, message: 'Collection not found.');
    final targetIdx = idx + delta;
    if (targetIdx < 0 || targetIdx >= state.length) return (success: true, message: null);

    return reorderCollections(idx, targetIdx);
  }

  Future<({bool success, String? message})> deleteCollection(
    String id, {
    String? reassignTo,
  }) async {
    final existing = state.where((c) => c.id == id).firstOrNull;
    if (existing == null) {
      return (success: false, message: 'Collection not found.');
    }

    final itemCount = ref
        .read(menuProvider)
        .where((m) => m.category.trim().toLowerCase() == existing.name.trim().toLowerCase())
        .length;

    if (itemCount > 0 && (reassignTo == null || reassignTo.trim().isEmpty)) {
      return (
        success: false,
        message: 'Select a target collection to move $itemCount item(s) before deleting.',
      );
    }

    if (reassignTo != null && reassignTo.trim().isNotEmpty) {
      if (!state.any((c) => c.id != id && c.name == reassignTo.trim())) {
        return (success: false, message: 'Choose another existing collection.');
      }
    }
    if (SupabaseService.isInitialized && !await SupabaseService.changeMenuCategory(existing, moveTo: reassignTo?.trim())) {
      return _failedWrite();
    }
    _revision++;
    if (reassignTo != null && reassignTo.trim().isNotEmpty) {
      ref.read(menuProvider.notifier).reassignCategory(existing.name, reassignTo.trim());
    }

    final remaining = state.where((c) => c.id != id).toList();
    state = [
      for (int i = 0; i < remaining.length; i++) remaining[i].copyWith(displayOrder: i),
    ];

    return (success: true, message: null);
  }

  Future<void> syncWithCloud() async {
    final revision = ++_revision;
    final rows = await ref.read(menuCollectionsLoaderProvider)();
    if (ref.mounted && revision == _revision && rows != null) state = rows;
  }
}

final menuCollectionsProvider =
    NotifierProvider<MenuCollectionsNotifier, List<MenuCollection>>(MenuCollectionsNotifier.new);

// Only collection records define filters. Orphaned products remain recoverable by managers.
final catalogItemsProvider = Provider<List<MenuItem>>((ref) {
  final names = {
    for (final c in ref.watch(menuCollectionsProvider)) c.name.trim().toLowerCase(): c.name,
  };
  return ref.watch(menuProvider).map((item) {
    final name = names[item.category.trim().toLowerCase()] ?? '';
    return name == item.category ? item : item.copyWith(category:name);
  }).toList();
});

final salesMenuProvider = Provider<List<MenuItem>>((ref) {
  final active = {for (final c in ref.watch(menuCollectionsProvider)) if (c.isActive) c.name};
  return ref.watch(catalogItemsProvider).where((item) => active.contains(item.category)).toList();
});

final salesCategoriesProvider = Provider<List<String>>((ref) {
  final used = ref.watch(salesMenuProvider).map((m)=>m.category).toSet();
  return ['All',for(final c in ref.watch(menuCollectionsProvider)) if(c.isActive && used.contains(c.name)) c.name];
});

// --- 4. ORDERS & CART PROVIDER ---
class OrdersNotifier extends Notifier<Map<String, Order>> {
  @override
  Map<String, Order> build() => {};

  void initializeOrder(String tableNumber, {String? customerName, String? customerPhone, double taxRate = 0.0}) {
    final order = Order(
      id: _uuid.v4(),
      orderNumber: 'ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      tableNumber: tableNumber,
      items: [],
      taxRate: taxRate,
      customerName: customerName,
      customerPhone: customerPhone,
    );
    state = {...state, tableNumber: order};
  }

  String createParcelOrder({
    String? customerName,
    String? customerPhone,
    double taxRate = 0.0,
    double packagingCharge = 15.0,
  }) {
    int index = 1;
    while (state.containsKey('Parcel P-${index.toString().padLeft(2, '0')}')) {
      index++;
    }
    final parcelId = 'Parcel P-${index.toString().padLeft(2, '0')}';
    final order = Order(
      id: _uuid.v4(),
      orderNumber: 'ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      tableNumber: parcelId,
      items: [],
      packagingCharge: packagingCharge,
      isTakeaway: true,
      taxRate: taxRate,
      customerName: customerName,
      customerPhone: customerPhone,
    );
    state = {...state, parcelId: order};
    return parcelId;
  }

  void updatePackagingCharge(String tableNumber, double charge) {
    final order = state[tableNumber];
    if (order == null) return;
    state = {
      ...state,
      tableNumber: order.copyWith(packagingCharge: charge),
    };
  }

  void applyTaxSettings({required bool gstEnabled, required double taxRate}) {
    final targetRate = gstEnabled ? taxRate : 0.0;
    if (state.isEmpty) return;
    state = {
      for (final entry in state.entries)
        entry.key: entry.value.taxRate == targetRate
            ? entry.value
            : entry.value.copyWith(taxRate: targetRate),
    };
  }

  void transferOrder(String source, Order moved) {
    state = {...state}..remove(source)..[moved.tableNumber] = moved;
  }

  void addItemToOrder(String tableNumber, MenuItem menuItem, {int quantity = 1, String? notes, WeighedPortion? portion}) {
    if (menuItem.soldByWeight != (portion != null)) {
      throw ArgumentError('Weighed products require a measured portion.');
    }
    final price = portion == null ? menuItem.price : portion.paise / 100;
    final name = portion == null ? menuItem.name : '${menuItem.name} · ${portion.label}';
    final order = state[tableNumber];
    if (order == null) return;

    final existingIndex = order.items.indexWhere((it) => it.menuItemId == menuItem.id && it.notes == notes && it.name == name && it.unitPrice == price);
    List<OrderItem> updatedItems;

    if (existingIndex >= 0) {
      final existing = order.items[existingIndex];
      updatedItems = [...order.items];
      updatedItems[existingIndex] = existing.copyWith(quantity: existing.quantity + quantity);
    } else {
      updatedItems = [
        ...order.items,
        OrderItem(
          id: _uuid.v4(),
          menuItemId: menuItem.id,
          name: name,
          portion: portion,
          unitPrice: price,
          quantity: quantity,
          notes: notes,
        ),
      ];
    }

    state = {
      ...state,
      tableNumber: order.copyWith(items: updatedItems),
    };
  }

  void removeItemFromOrder(String tableNumber, String orderItemId) {
    final order = state[tableNumber];
    if (order == null) return;

    final updatedItems = order.items.where((it) => it.id != orderItemId).toList();
    state = {
      ...state,
      tableNumber: order.copyWith(items: updatedItems),
    };
  }

  void updateQuantity(String tableNumber, String orderItemId, int newQty) {
    final order = state[tableNumber];
    if (order == null) return;

    if (newQty <= 0) {
      removeItemFromOrder(tableNumber, orderItemId);
      return;
    }

    final updatedItems = order.items.map((it) {
      if (it.id == orderItemId) {
        return it.copyWith(quantity: newQty);
      }
      return it;
    }).toList();

    state = {
      ...state,
      tableNumber: order.copyWith(items: updatedItems),
    };
  }

  void updateItemNotes(String tableNumber, String orderItemId, String? notes) {
    final order = state[tableNumber];
    if (order == null) return;
    final trimmed = notes?.trim();
    final updatedItems = [
      for (final it in order.items)
        if (it.id == orderItemId)
          OrderItem(
            id: it.id,
            menuItemId: it.menuItemId,
            name: it.name,
            portion: it.portion,
            unitPrice: it.unitPrice,
            quantity: it.quantity,
            notes: (trimmed != null && trimmed.isNotEmpty) ? trimmed : null,
          )
        else
          it,
    ];
    state = {
      ...state,
      tableNumber: order.copyWith(items: updatedItems),
    };
  }

  void clearOrderItems(String tableNumber) {
    final order = state[tableNumber];
    if (order == null) return;
    state = {
      ...state,
      tableNumber: order.copyWith(items: const []),
    };
  }

  void updateCustomer(String tableNumber, String name, String phone) {
    final order = state[tableNumber];
    if (order == null) return;
    state = {
      ...state,
      tableNumber: order.copyWith(customerName: name, customerPhone: phone),
    };
  }

  void mergeOrders(String masterTableNumber, List<String> secondaryTableNumbers) {
    Order masterOrder = state[masterTableNumber] ?? Order(
      id: _uuid.v4(),
      orderNumber: 'ORD-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      tableNumber: masterTableNumber,
      items: [],
    );

    List<OrderItem> combinedItems = [...masterOrder.items];

    for (final secNum in secondaryTableNumbers) {
      final secOrder = state[secNum];
      if (secOrder != null) {
        for (final item in secOrder.items) {
          final existingIdx = combinedItems.indexWhere(
            (it) => it.menuItemId == item.menuItemId && it.notes == item.notes && it.name == item.name && it.unitPrice == item.unitPrice,
          );
          if (existingIdx >= 0) {
            final existing = combinedItems[existingIdx];
            combinedItems[existingIdx] = existing.copyWith(
              quantity: existing.quantity + item.quantity,
            );
          } else {
            combinedItems.add(item);
          }
        }
      }
    }

    final updated = Map<String, Order>.from(state);
    for (final secNum in secondaryTableNumbers) {
      updated.remove(secNum);
    }
    updated[masterTableNumber] = masterOrder.copyWith(items: combinedItems);
    state = updated;
  }

  void removeOrder(String tableNumber) {
    final updated = Map<String, Order>.from(state);
    updated.remove(tableNumber);
    state = updated;
  }
}

final ordersProvider = NotifierProvider<OrdersNotifier, Map<String, Order>>(OrdersNotifier.new);

// --- 5. KITCHEN TICKETS (KOT) PROVIDER ---
class KitchenTicketsNotifier extends Notifier<List<KitchenTicket>> {
  @override
  List<KitchenTicket> build() => [];

  String sendKot({required Order order}) {
    final kotNum = 'KOT-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}';
    final ticket = KitchenTicket(
      id: _uuid.v4(),
      kotNumber: kotNum,
      orderId: order.id,
      tableNumber: order.tableNumber,
      items: List.from(order.items),
    );
    state = [ticket, ...state];

    // Play kitchen order bell chime automatically
    KitchenAudioService.playNewOrderChime();

    if (SupabaseService.isInitialized) {
      SupabaseService.saveKitchenTicket(ticket);
    }

    return kotNum;
  }

  void toggleRush(String ticketId) {
    state = [
      for (final t in state)
        if (t.id == ticketId)
          KitchenTicket(
            id: t.id,
            kotNumber: t.kotNumber,
            orderId: t.orderId,
            tableNumber: t.tableNumber,
            items: t.items,
            status: t.status,
            timestamp: t.timestamp,
            isRush: !t.isRush,
          )
        else
          t,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.where((t) => t.id == ticketId).firstOrNull;
      if (updated != null) {
        SupabaseService.updateKitchenTicketRush(ticketId, updated.isRush);
      }
    }
  }

  void deleteTicket(String ticketId) {
    state = state.where((t) => t.id != ticketId).toList();
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteKitchenTicket(ticketId);
    }
  }

  void updateTicketStatus(String ticketId, KotState newStatus) {
    state = [
      for (final t in state)
        if (t.id == ticketId)
          KitchenTicket(
            id: t.id,
            kotNumber: t.kotNumber,
            orderId: t.orderId,
            tableNumber: t.tableNumber,
            items: t.items,
            status: newStatus,
            timestamp: t.timestamp,
            isRush: t.isRush,
          )
        else
          t,
    ];

    if (SupabaseService.isInitialized) {
      SupabaseService.updateKitchenTicketStatus(ticketId, newStatus);
    }
  }

  Future<void> syncWithCloud() async {
    final cloudTickets = await SupabaseService.fetchKitchenTickets();
    if (cloudTickets != null) {
      state = cloudTickets;
    }
  }
}

final kitchenTicketsProvider = NotifierProvider<KitchenTicketsNotifier, List<KitchenTicket>>(KitchenTicketsNotifier.new);

class KitchenAudioMutedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() {
    state = !state;
    KitchenAudioService.isMuted = state;
  }

  void setMuted(bool val) {
    state = val;
    KitchenAudioService.isMuted = val;
  }
}

final kitchenAudioMutedProvider = NotifierProvider<KitchenAudioMutedNotifier, bool>(KitchenAudioMutedNotifier.new);

// --- 6. CUSTOMER & IMMUTABLE FINANCIAL LEDGER ---
class CustomersNotifier extends Notifier<List<Customer>> {
  @override
  List<Customer> build() {
    if (SupabaseService.isInitialized) return [];
    return [
      Customer(id: 'c1', name: 'Raj Sharma', phone: '9829012345', notes: 'Monthly regular customer'),
      Customer(id: 'c2', name: 'Amit Traders (Verma Ji)', phone: '9414056789', notes: 'Staff dining account'),
      Customer(id: 'c3', name: 'Gupta Family', phone: '9783011223', notes: 'Nearby resident'),
    ];
  }

  Customer getOrCreate(String name, String phone) {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    for (final c in state) {
      if (c.phone.replaceAll(RegExp(r'\D'), '') == cleanPhone) {
        return c;
      }
    }

    final newCust = Customer(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? 'Guest Customer' : name.trim(),
      phone: phone.trim(),
    );
    state = [...state, newCust];
    if (SupabaseService.isInitialized) {
      SupabaseService.upsertCustomer(newCust);
    }
    return newCust;
  }

  Customer addCustomer({
    required String name,
    required String phone,
    String? notes,
  }) {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    for (final c in state) {
      if (cleanPhone.isNotEmpty && c.phone.replaceAll(RegExp(r'\D'), '') == cleanPhone) {
        return c;
      }
    }

    final newCust = Customer(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? 'Customer' : name.trim(),
      phone: phone.trim(),
      notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
    );
    state = [newCust, ...state];
    if (SupabaseService.isInitialized) {
      SupabaseService.upsertCustomer(newCust);
    }
    return newCust;
  }

  void updateCustomer({
    required String id,
    String? name,
    String? phone,
    String? notes,
  }) {
    state = [
      for (final c in state)
        if (c.id == id)
          c.copyWith(
            name: name?.trim().isNotEmpty == true ? name!.trim() : null,
            phone: phone?.trim().isNotEmpty == true ? phone!.trim() : null,
            notes: notes != null ? (notes.trim().isNotEmpty ? notes.trim() : null) : c.notes,
          )
        else
          c,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.firstWhere((c) => c.id == id);
      SupabaseService.upsertCustomer(updated);
    }
  }

  void deleteCustomer(String id) {
    state = state.where((c) => c.id != id).toList();
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteCustomer(id);
    }
  }

  Future<void> syncWithCloud() async {
    final cloudCustomers = await SupabaseService.fetchCustomers();
    if (cloudCustomers != null) {
      state = cloudCustomers;
    }
  }

  void setAllCustomers(List<Customer> customers) {
    state = customers;
  }
}

final customersProvider = NotifierProvider<CustomersNotifier, List<Customer>>(CustomersNotifier.new);

typedef SettlementSubmit = Future<SettlementReceipt> Function(LedgerEntry entry, String mode);

final settlementSubmitProvider = Provider<SettlementSubmit? Function()>((ref) => () {
  if (!SupabaseService.requiresCloud) return null;
  return (entry, mode) => SupabaseService.recordKhataSettlement(
    customerId: entry.customerId, amount: entry.amount, paymentMethod: mode,
    referenceNumber: entry.referenceNumber, description: entry.description,
  );
});

class LedgerNotifier extends Notifier<List<LedgerEntry>> {
  @override
  List<LedgerEntry> build() {
    if (SupabaseService.isInitialized) return [];
    return [
      LedgerEntry(
        id: 'l1',
        customerId: 'c1',
        type: LedgerType.debit,
        amount: 3850,
        referenceType: 'INVOICE',
        referenceNumber: 'MR-000001',
        description: 'Dinner Party - T06',
        date: DateTime.now().subtract(const Duration(days: 3)),
      ),
      LedgerEntry(
        id: 'l2',
        customerId: 'c1',
        type: LedgerType.credit,
        amount: 1000,
        referenceType: 'PAYMENT',
        referenceNumber: 'UPI-TXN-9021',
        description: 'UPI Settlement (GPay)',
        date: DateTime.now().subtract(const Duration(days: 1)),
      ),
      LedgerEntry(
        id: 'l3',
        customerId: 'c2',
        type: LedgerType.debit,
        amount: 12400,
        referenceType: 'INVOICE',
        referenceNumber: 'MR-000003',
        description: 'Office catering account',
        date: DateTime.now().subtract(const Duration(days: 5)),
      ),
    ];
  }

  void addEntry(LedgerEntry entry) {
    state = [entry, ...state];
    if (SupabaseService.isInitialized) {
      SupabaseService.addLedgerEntry(entry);
    }
  }

  LedgerEntry addPendingBill({
    required String customerId,
    required double amount,
    required String referenceNumber,
    required String description,
    DateTime? date,
    String referenceType = 'INVOICE',
  }) {
    final entry = LedgerEntry(
      id: _uuid.v4(),
      customerId: customerId,
      type: LedgerType.debit,
      amount: amount,
      referenceType: referenceType,
      referenceNumber: referenceNumber,
      description: description,
      date: date ?? DateTime.now(),
    );
    state = [entry, ...state];
    if (SupabaseService.isInitialized) {
      SupabaseService.addLedgerEntry(entry);
    }
    return entry;
  }

  final _saving = <String>{};
  final _uncertain = <String, LedgerEntry>{};
  int _revision = 0;

  Future<({bool success, String message, double? balance})> recordPayment({
    required String customerId,
    required double amount,
    required String paymentMode,
    String? referenceNumber,
    String? note,
    DateTime? date,
  }) async {
    ({bool success, String message, double? balance}) fail(String message) =>
        (success: false, message: message, balance: null);
    final mode = paymentMode.trim().toLowerCase().replaceAll(' ', '_');
    if (!const {'upi', 'cash', 'bank_transfer', 'cheque'}.contains(mode) ||
        !amount.isFinite || amount <= 0 || amount > 99999999.99 ||
        (amount * 100 - (amount * 100).round()).abs() > 0.000001) {
      return fail('Enter a positive payment with up to two decimal places and a valid method.');
    }
    if (!ref.read(customersProvider).any((customer) => customer.id == customerId)) {
      return fail('Customer no longer exists.');
    }
    if (!_saving.add(customerId)) return fail('Payment already in progress.');
    try {
      final pending = _uncertain[customerId];
      final supplied = referenceNumber?.trim() ?? '';
      final reference = supplied.isNotEmpty ? supplied : pending?.referenceNumber ?? 'REC-${_uuid.v4()}';
      final description = '${mode.toUpperCase().replaceAll('_', ' ')} Payment'
          '${note?.trim().isNotEmpty == true ? ' - ${note!.trim()}' : ' Received'}';
      if (pending != null && (pending.amount != amount || pending.description != description ||
          pending.referenceNumber != reference)) {
        return fail('Check pending payment ${pending.referenceNumber} before entering another.');
      }
      if (state.any((e) => e.customerId == customerId && e.referenceType == 'PAYMENT' &&
          e.referenceNumber.trim().toLowerCase() == reference.toLowerCase())) {
        return fail('Reference $reference is already recorded. Check payment history.');
      }
      if ((amount * 100).round() > (getCustomerBalance(customerId) * 100).round()) {
        return fail('Payment exceeds the outstanding balance.');
      }
      final draft = pending ?? LedgerEntry(
        id: _uuid.v4(), customerId: customerId, type: LedgerType.credit,
        amount: amount, referenceType: 'PAYMENT', referenceNumber: reference,
        description: description, date: date,
      );
      final submit = ref.read(settlementSubmitProvider)();
      LedgerEntry entry = draft;
      SettlementReceipt? receipt;
      if (submit == null && pending != null) {
        return fail('Reconnect to verify payment $reference.');
      }
      if (submit != null) {
        _uncertain[customerId] = draft;
        try {
          receipt = await submit(draft, mode);
        } catch (_) {
          return fail('Payment $reference unconfirmed. Check history before retrying.');
        }
        if (!receipt.success) {
          if (receipt.rejected) _uncertain.remove(customerId);
          return fail('${receipt.message} Reference $reference');
        }
        _uncertain.remove(customerId);
        entry = LedgerEntry(
          id: receipt.entryId!, customerId: customerId, type: LedgerType.credit,
          amount: amount, referenceType: 'PAYMENT', referenceNumber: reference,
          description: description, date: receipt.date!,
        );
      }
      _revision++;
      state = [entry, ...state.where((e) => e.id != entry.id)];
      final balance = receipt?.newBalance ?? getCustomerBalance(customerId);
      final localBalance = getCustomerBalance(customerId);
      final balanceMismatch = (balance * 100).round() != (localBalance * 100).round();
      if (balanceMismatch) await syncWithCloud();
      final finalLocalBalance = getCustomerBalance(customerId);
      final warning = (balance * 100).round() != (finalLocalBalance * 100).round()
          ? ' Refresh ledger to reconcile.'
          : '';
      final status = receipt?.replay == true ? 'Already recorded' : 'Recorded';
      return (success: true, message: '$status ₹${amount.toStringAsFixed(2)} • $reference.$warning', balance: balance);
    } finally {
      _saving.remove(customerId);
    }
  }

  void updateEntry({
    required String entryId,
    double? amount,
    String? referenceNumber,
    String? description,
    DateTime? date,
    LedgerType? type,
  }) {
    state = [
      for (final e in state)
        if (e.id == entryId)
          e.copyWith(
            amount: amount != null && amount > 0 ? amount : null,
            referenceNumber: referenceNumber?.trim().isNotEmpty == true ? referenceNumber!.trim() : null,
            description: description?.trim().isNotEmpty == true ? description!.trim() : null,
            date: date,
            type: type,
          )
        else
          e,
    ];
    if (SupabaseService.isInitialized) {
      final updated = state.firstWhere((e) => e.id == entryId, orElse: () => state.first);
      SupabaseService.updateLedgerEntry(updated);
    }
  }

  void deleteEntry(String entryId) {
    state = state.where((e) => e.id != entryId).toList();
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteLedgerEntries([entryId]);
    }
  }

  void deleteEntries(List<String> entryIds) {
    final idSet = entryIds.toSet();
    state = state.where((e) => !idSet.contains(e.id)).toList();
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteLedgerEntries(entryIds);
    }
  }

  void deleteEntriesForCustomer(String customerId) {
    state = state.where((e) => e.customerId != customerId).toList();
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteLedgerEntriesForCustomer(customerId);
    }
  }

  double getCustomerBalance(String customerId) {
    var paise = 0;
    for (final entry in state) {
      if (entry.customerId != customerId) continue;
      final value = (entry.amount * 100).round();
      paise += entry.type == LedgerType.debit ? value : -value;
    }
    return paise / 100;
  }

  List<LedgerEntry> getCustomerEntries(String customerId) {
    return state.where((entry) => entry.customerId == customerId).toList();
  }

  Future<void> syncWithCloud() async {
    final revision = ++_revision;
    final cloudEntries = await SupabaseService.fetchLedgerEntries();
    if (cloudEntries != null && revision == _revision) {
      state = cloudEntries;
      _uncertain.removeWhere((id, pending) => cloudEntries.any((entry) =>
          entry.customerId == id && entry.referenceType == 'PAYMENT' &&
          entry.referenceNumber == pending.referenceNumber && entry.amount == pending.amount));
    }
  }

  void setAllEntries(List<LedgerEntry> entries) {
    state = entries;
  }
}

final ledgerProvider = NotifierProvider<LedgerNotifier, List<LedgerEntry>>(LedgerNotifier.new);

// --- 7. INVOICES PROVIDER ---
typedef InvoiceSubmit = Future<Invoice?> Function(Invoice);

// Resolve the current connection on every checkout, including after Settings changes.
final invoiceSubmitProvider = Provider<InvoiceSubmit? Function()>((ref) =>
    () => SupabaseService.requiresCloud ? SupabaseService.finalizeInvoice : null);

final invoiceCloudProvider = Provider<bool Function()>((ref) => () => SupabaseService.requiresCloud);

class InvoicesNotifier extends Notifier<List<Invoice>> {
  @override
  List<Invoice> build() => [];

  final _pending = <String>{};

  // Only publish confirmed invoices. A cloud refresh may have seen the same sale.
  void addInvoice(Invoice invoice) {
    state = [invoice, ...state.where((item) => item.id != invoice.id)];
  }

  Future<Invoice?> checkout(Order order, Invoice draft) async {
    final table = order.tableNumber;
    final tenders = [draft.cashPaid, draft.upiPaid, draft.creditAmount];
    if (!identical(ref.read(ordersProvider)[table], order) ||
        order.items.isEmpty ||
        draft.id != order.id ||
        draft.tableNumber != table ||
        draft.grandTotal != order.grandTotal ||
        tenders.any((amount) => !amount.isFinite || amount < 0) ||
        (draft.totalPaid + draft.creditAmount - order.grandTotal).abs() >= 0.01 ||
        (draft.creditAmount > 0 &&
            ((draft.customerName ?? '').trim().isEmpty ||
             (draft.customerPhone ?? '').trim().isEmpty)) ||
        !_pending.add(order.id)) {
      return null;
    }
    try {
      final submit = ref.read(invoiceSubmitProvider)();
      Invoice? confirmed;
      if (submit == null) {
        confirmed = draft.copyWith(
          invoiceNumber: ref.read(settingsProvider.notifier).getNextInvoiceNumber(),
        );
      } else {
        try {
          confirmed = await submit(draft);
        } catch (_) {
          return null;
        }
      }
      if (confirmed == null || confirmed.id != order.id ||
          confirmed.invoiceNumber.trim().isEmpty) {
        return null;
      }
      addInvoice(confirmed);
      if (confirmed.creditAmount > 0) {
        if (submit == null) {
          final customer = ref.read(customersProvider.notifier).getOrCreate(
            confirmed.customerName!, confirmed.customerPhone!,
          );
          ref.read(ledgerProvider.notifier).addEntry(LedgerEntry(
            id: _uuid.v4(),
            customerId: customer.id,
            type: LedgerType.debit,
            amount: confirmed.creditAmount,
            referenceType: 'INVOICE',
            referenceNumber: confirmed.invoiceNumber,
            description: 'Dining bill credit • $table',
          ));
        } else {
          // The RPC already posted the debit. Never issue another client insert.
          ref.read(customersProvider.notifier).syncWithCloud();
          ref.read(ledgerProvider.notifier).syncWithCloud();
        }
      }
      if (ref.read(settingsProvider).inventoryTrackingEnabled) {
        for (final item in confirmed.items) {
          if (item.portion != null) continue;
          ref.read(menuProvider.notifier).decrementStock(item.menuItemId, item.quantity);
        }
      }
      if (identical(ref.read(ordersProvider)[table], order)) {
        if (!order.isTakeaway && !table.startsWith('Parcel')) {
          ref.read(tablesProvider.notifier).releaseTable(table);
        }
        ref.read(ordersProvider.notifier).removeOrder(table);
      }
      return confirmed;
    } finally {
      _pending.remove(order.id);
    }
  }

  Future<void> syncWithCloud() async {
    final cloudInvoices = await SupabaseService.fetchInvoices();
    if (cloudInvoices != null) {
      state = cloudInvoices;
    }
  }

  Future<bool> deleteInvoice(String id) => bulkDeleteInvoices([id]);

  Future<bool> bulkDeleteInvoices(List<String> ids) async {
    final targets = ids.toSet();
    if (targets.isEmpty || !state.map((i) => i.id).toSet().containsAll(targets)) return false;
    if (ref.read(invoiceCloudProvider)() &&
        !await SupabaseService.bulkDeleteInvoices(targets.toList())) {
      return false;
    }
    state = state.where((invoice) => !targets.contains(invoice.id)).toList();
    return true;
  }

  Future<bool> clearAllInvoices() async {
    final targets = state.map((invoice) => invoice.id).toSet();
    if (ref.read(invoiceCloudProvider)() && !await SupabaseService.clearAllInvoices()) {
      return false;
    }
    state = state.where((invoice) => !targets.contains(invoice.id)).toList();
    return true;
  }

  final _voiding = <String>{};

  Future<({bool success, String message})> voidInvoice(String invoiceNumber, String reason) async {
    final invoice = state.where((i) => i.invoiceNumber == invoiceNumber).firstOrNull;
    if (invoice == null || invoice.isVoided || reason.trim().isEmpty || !_voiding.add(invoiceNumber)) {
      return (success: false, message: 'Check the invoice status and cancellation reason.');
    }
    try {
      if (ref.read(invoiceCloudProvider)()) {
        final result = await SupabaseService.voidInvoice(invoiceNumber: invoiceNumber, reason: reason);
        if (!result.success) return result;
        if (invoice.creditAmount > 0) ref.read(ledgerProvider.notifier).syncWithCloud();
      } else if (invoice.creditAmount > 0) {
        final debits = ref.read(ledgerProvider).where((e) =>
            e.referenceType == 'INVOICE' && e.referenceNumber == invoiceNumber &&
            e.type == LedgerType.debit).toList();
        if (debits.length > 1 || (debits.isNotEmpty && debits.single.amount != invoice.creditAmount)) {
          return (success: false, message: 'Reconcile the original Khata entry before voiding.');
        }
        if (debits.isNotEmpty) {
          ref.read(ledgerProvider.notifier).addEntry(LedgerEntry(
            id: _uuid.v4(), customerId: debits.single.customerId,
            type: LedgerType.credit, amount: invoice.creditAmount,
            referenceType: 'VOID_REVERSAL', referenceNumber: 'VOID:$invoiceNumber',
            description: reason,
          ));
        }
      }
      state = [
        for (final item in state)
          if (item.id == invoice.id) item.copyWith(isVoided: true, voidReason: reason) else item,
      ];
      return (success: true, message: 'Invoice $invoiceNumber voided.');
    } finally {
      _voiding.remove(invoiceNumber);
    }
  }

}

final invoicesProvider = NotifierProvider<InvoicesNotifier, List<Invoice>>(InvoicesNotifier.new);

// --- 8. STAFF & QUICK 4-DIGIT PIN PROVIDERS ---
class StaffDirectoryNotifier extends Notifier<List<StaffMember>> {
  static const _prefsKey = 'mehta_staff_directory_v1';

  @override
  List<StaffMember> build() {
    if (!(!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      Future.microtask(_loadFromPrefs);
    }
    return const [
      StaffMember(
        id: 's1',
        name: 'Aman Mehta',
        role: StaffRole.owner,
        pin: '1234',
        avatarIcon: '👑',
        payType: StaffPayType.monthly,
        baseSalary: 0,
        hasTerminalAccess: true,
        designation: 'Owner',
      ),
      StaffMember(
        id: 's2',
        name: 'Sh. Mehta (Father)',
        role: StaffRole.manager,
        pin: '9999',
        avatarIcon: '👔',
        payType: StaffPayType.monthly,
        baseSalary: 35000,
        hasTerminalAccess: true,
        designation: 'Father / Co-Owner',
      ),
      StaffMember(
        id: 's3',
        name: 'Counter Cashier',
        role: StaffRole.cashier,
        pin: '2222',
        avatarIcon: '💳',
        payType: StaffPayType.monthly,
        baseSalary: 18000,
        overtimeHourlyRate: 90,
        hasTerminalAccess: true,
        designation: 'Manager',
      ),
      StaffMember(
        id: 's4',
        name: 'Ramesh (Waiter 1)',
        role: StaffRole.waiter,
        pin: '1001',
        avatarIcon: '🛎️',
        payType: StaffPayType.monthly,
        baseSalary: 14000,
        overtimeHourlyRate: 70,
        hasTerminalAccess: true,
        designation: 'Waiter',
      ),
      StaffMember(
        id: 's5',
        name: 'Suresh (Waiter 2)',
        role: StaffRole.waiter,
        pin: '1002',
        avatarIcon: '🛎️',
        payType: StaffPayType.monthly,
        baseSalary: 13500,
        overtimeHourlyRate: 70,
        hasTerminalAccess: false,
        designation: 'Dining Helper / Steward',
      ),
      StaffMember(
        id: 's6',
        name: 'Dinesh (Waiter 3)',
        role: StaffRole.waiter,
        pin: '1003',
        avatarIcon: '🛎️',
        payType: StaffPayType.monthly,
        baseSalary: 13500,
        overtimeHourlyRate: 70,
        hasTerminalAccess: false,
        designation: 'Dining Helper / Steward',
      ),
      StaffMember(
        id: 's7',
        name: 'Kitchen Chef 1',
        role: StaffRole.kitchen,
        pin: '3333',
        avatarIcon: '👨‍🍳',
        payType: StaffPayType.monthly,
        baseSalary: 24000,
        overtimeHourlyRate: 120,
        hasTerminalAccess: false,
        designation: 'Head Cook',
      ),
      StaffMember(
        id: 's8',
        name: 'Kitchen Helper 2',
        role: StaffRole.kitchen,
        pin: '3334',
        avatarIcon: '👨‍🍳',
        payType: StaffPayType.monthly,
        baseSalary: 15000,
        overtimeHourlyRate: 75,
        hasTerminalAccess: false,
        designation: 'Kitchen Helper',
      ),
    ];
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as List<dynamic>;
      final loaded = decoded
          .map((e) => StaffMember.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (loaded.isNotEmpty) {
        state = loaded;
      }
    } catch (_) {}
  }

  Future<void> _saveToPrefs(List<StaffMember> items) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode([for (final s in items) s.toJson()]),
      );
    } catch (_) {}
  }

  void addStaff({
    required String name,
    required StaffRole role,
    String pin = '',
    StaffPayType payType = StaffPayType.monthly,
    double baseSalary = 0.0,
    double overtimeHourlyRate = 0.0,
    String phone = '',
    bool isActive = true,
    bool hasTerminalAccess = false,
    String designation = '',
    String aadhaarNumber = '',
    String residentialAddress = '',
    String emergencyContact = '',
    String notes = '',
    DateTime? joinedAt,
  }) {
    String avatar = '🛎️';
    if (role == StaffRole.owner) avatar = '👑';
    if (role == StaffRole.manager) avatar = '👔';
    if (role == StaffRole.cashier) avatar = '💳';
    if (role == StaffRole.kitchen) avatar = '👨‍🍳';

    final newStaff = StaffMember(
      id: _uuid.v4(),
      name: name,
      role: role,
      pin: hasTerminalAccess ? pin : '',
      avatarIcon: avatar,
      payType: payType,
      baseSalary: baseSalary,
      overtimeHourlyRate: overtimeHourlyRate,
      phone: phone,
      isActive: isActive,
      joinedAt: joinedAt ?? DateTime.now(),
      hasTerminalAccess: hasTerminalAccess,
      designation: designation,
      aadhaarNumber: aadhaarNumber,
      residentialAddress: residentialAddress,
      emergencyContact: emergencyContact,
      notes: notes,
    );

    final next = [...state, newStaff];
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      SupabaseService.upsertStaffProfile(newStaff);
    }
  }

  void updateStaff(StaffMember updated) {
    final next = [
      for (final s in state)
        if (s.id == updated.id) updated else s,
    ];
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      SupabaseService.upsertStaffProfile(updated);
    }
  }

  void deleteStaff(String id) {
    final next = state.where((s) => s.id != id).toList();
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteStaffProfile(id);
    }
  }

  Future<void> syncWithCloud() async {
    final cloudStaff = await SupabaseService.fetchStaffProfiles();
    if (cloudStaff != null && cloudStaff.isNotEmpty) {
      // Preserve local compensation, PIN, and KYC fields when remote DB lacks migration 016/013 columns
      final localById = {for (final s in state) s.id: s};
      final merged = [
        for (final remote in cloudStaff)
          if (localById.containsKey(remote.id))
            remote.copyWith(
              pin: remote.pin.isNotEmpty ? remote.pin : localById[remote.id]!.pin,
              payType: remote.baseSalary > 0 ? remote.payType : localById[remote.id]!.payType,
              baseSalary: remote.baseSalary > 0 ? remote.baseSalary : localById[remote.id]!.baseSalary,
              overtimeHourlyRate: remote.overtimeHourlyRate > 0
                  ? remote.overtimeHourlyRate
                  : localById[remote.id]!.overtimeHourlyRate,
              phone: remote.phone.isNotEmpty ? remote.phone : localById[remote.id]!.phone,
              designation:
                  remote.designation.isNotEmpty ? remote.designation : localById[remote.id]!.designation,
              aadhaarNumber:
                  remote.aadhaarNumber.isNotEmpty ? remote.aadhaarNumber : localById[remote.id]!.aadhaarNumber,
              residentialAddress: remote.residentialAddress.isNotEmpty
                  ? remote.residentialAddress
                  : localById[remote.id]!.residentialAddress,
              emergencyContact: remote.emergencyContact.isNotEmpty
                  ? remote.emergencyContact
                  : localById[remote.id]!.emergencyContact,
              notes: remote.notes.isNotEmpty ? remote.notes : localById[remote.id]!.notes,
              hasTerminalAccess: remote.hasTerminalAccess && localById[remote.id]!.hasTerminalAccess,
            )
          else
            remote,
      ];
      state = merged;
      _saveToPrefs(merged);
    }
  }
}

final staffDirectoryProvider =
    NotifierProvider<StaffDirectoryNotifier, List<StaffMember>>(StaffDirectoryNotifier.new);

// Backward-compatible alias
final staffListProvider = Provider<List<StaffMember>>((ref) {
  return ref.watch(staffDirectoryProvider);
});

/// Only staff enabled for dashboard/PIN login (e.g., Owner, Father, Manager, Waiter)
final terminalStaffProvider = Provider<List<StaffMember>>((ref) {
  return ref
      .watch(staffDirectoryProvider)
      .where((s) => s.isActive && s.hasTerminalAccess)
      .toList();
});

class StaffSessionNotifier extends Notifier<StaffMember?> {
  @override
  StaffMember? build() {
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) {
      final staffList = ref.watch(staffDirectoryProvider);
      return staffList.first;
    }
    return null;
  }

  bool loginWithPin(String pin) {
    final staffList = ref.read(staffDirectoryProvider);
    final match = staffList
        .where((s) => s.isActive && s.hasTerminalAccess && s.pin.isNotEmpty && s.pin == pin)
        .firstOrNull;
    if (match != null) {
      state = match;
      return true;
    }
    return false;
  }

  void loginDirect(StaffMember staff) {
    state = staff;
  }

  void logout() {
    state = null;
  }
}

final staffSessionProvider =
    NotifierProvider<StaffSessionNotifier, StaffMember?>(StaffSessionNotifier.new);

class CurrentStaffNotifier extends Notifier<StaffMember> {
  @override
  StaffMember build() {
    final session = ref.watch(staffSessionProvider);
    if (session != null) return session;
    final staffList = ref.watch(staffDirectoryProvider);
    return staffList.first; // Default to Aman Mehta (Owner)
  }

  bool switchStaffWithPin(String pin) {
    return ref.read(staffSessionProvider.notifier).loginWithPin(pin);
  }

  void switchStaffDirect(StaffMember staff) {
    ref.read(staffSessionProvider.notifier).loginDirect(staff);
  }
}

final currentStaffProvider = NotifierProvider<CurrentStaffNotifier, StaffMember>(CurrentStaffNotifier.new);

// --- 8B. OWNER-MANAGED DASHBOARD RULES & PERMISSIONS ---
class RolePermissionsNotifier extends Notifier<RolePermissionsConfig> {
  static const _prefsKey = 'mehta_role_permissions_v1';

  @override
  RolePermissionsConfig build() {
    if (!(!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      Future.microtask(_loadFromPrefs);
    }
    return RolePermissionsConfig.defaults();
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        state = RolePermissionsConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
  }

  Future<void> _save(RolePermissionsConfig next) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
    } catch (_) {}
    if (SupabaseService.isInitialized) {
      await SupabaseService.saveRolePermissions(next);
    }
  }

  Future<void> toggleModule(StaffRole role, DashboardModule module, bool enabled) async {
    final next = state.withModuleToggled(role, module, enabled);
    state = next;
    await _save(next);
  }

  Future<void> toggleCapability(StaffRole role, StaffCapability capability, bool enabled) async {
    final next = state.withCapabilityToggled(role, capability, enabled);
    state = next;
    await _save(next);
  }

  Future<void> resetRoleToDefault(StaffRole role) async {
    if (role == StaffRole.owner) return;
    final def = RolePermissionsConfig.defaults().rulesFor(role);
    final nextMap = Map<StaffRole, RoleRuleSet>.from(state.rulesByRole);
    nextMap[role] = def;
    final next = RolePermissionsConfig(rulesByRole: nextMap);
    state = next;
    await _save(next);
  }

  Future<void> resetAllDefaults() async {
    final next = RolePermissionsConfig.defaults();
    state = next;
    await _save(next);
  }

  Future<void> syncWithCloud() async {
    final cloud = await SupabaseService.fetchRolePermissions();
    if (cloud != null) {
      state = cloud;
      if (!(!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_prefsKey, jsonEncode(cloud.toJson()));
        } catch (_) {}
      }
    }
  }
}

final rolePermissionsProvider =
    NotifierProvider<RolePermissionsNotifier, RolePermissionsConfig>(RolePermissionsNotifier.new);

// --- 8C. GUEST CALL WAITER BELL ALERTS ---
class WaiterCallsNotifier extends Notifier<List<WaiterCall>> {
  static const _prefsKey = 'mehta_waiter_calls_v1';

  @override
  List<WaiterCall> build() {
    if (!(!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'))) {
      Future.microtask(_loadFromPrefs);
    }
    return const [];
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as List<dynamic>;
      final loaded = decoded
          .map((e) => WaiterCall.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((c) => c.status != WaiterCallStatus.completed)
          .toList();
      if (loaded.isNotEmpty) {
        state = loaded;
      }
    } catch (_) {}
  }

  Future<void> _saveToPrefs(List<WaiterCall> calls) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode([for (final c in calls.take(25)) c.toJson()]),
      );
    } catch (_) {}
  }

  Future<WaiterCall> ringWaiter({
    required String tableNumber,
    String tableName = '',
    String section = '',
    String reason = 'Need Waiter',
  }) async {
    final call = WaiterCall(
      id: _uuid.v4(),
      tableNumber: tableNumber,
      tableName: tableName,
      section: section,
      reason: reason.trim().isEmpty ? 'Need Waiter' : reason.trim(),
      status: WaiterCallStatus.pending,
      createdAt: DateTime.now(),
    );

    // Replace older pending calls from the same table so dashboards stay clean & focused
    final filtered = state
        .where((c) => !(c.tableNumber == tableNumber && c.status == WaiterCallStatus.pending))
        .toList();
    final next = [call, ...filtered];
    state = next;
    await _saveToPrefs(next);

    if (SupabaseService.isInitialized) {
      await SupabaseService.upsertWaiterCall(call);
    }
    return call;
  }

  Future<void> acknowledgeCall(String callId, {required String staffName}) async {
    WaiterCall? updated;
    final next = [
      for (final c in state)
        if (c.id == callId)
          updated = c.copyWith(
            status: WaiterCallStatus.acknowledged,
            acknowledgedBy: staffName,
            acknowledgedAt: DateTime.now(),
          )
        else
          c,
    ];
    state = next;
    await _saveToPrefs(next);
    if (updated != null && SupabaseService.isInitialized) {
      await SupabaseService.upsertWaiterCall(updated);
    }
  }

  Future<void> completeCall(String callId) async {
    WaiterCall? updated;
    final next = [
      for (final c in state)
        if (c.id == callId)
          updated = c.copyWith(status: WaiterCallStatus.completed)
        else
          c,
    ];
    state = next.where((c) => c.status != WaiterCallStatus.completed).toList();
    await _saveToPrefs(state);
    if (updated != null && SupabaseService.isInitialized) {
      await SupabaseService.upsertWaiterCall(updated);
    }
  }

  Future<void> syncWithCloud() async {
    final cloud = await SupabaseService.fetchWaiterCalls();
    if (cloud != null) {
      final active = cloud.where((c) => c.status != WaiterCallStatus.completed).toList();
      final cutoff = DateTime.now().subtract(const Duration(seconds: 12));
      final cloudIds = active.map((c) => c.id).toSet();
      final recentLocal = state
          .where((c) => !cloudIds.contains(c.id) && c.createdAt.isAfter(cutoff))
          .toList();
      final merged = [...recentLocal, ...active];
      merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      state = merged;
      await _saveToPrefs(merged);
    }
  }
}

final waiterCallsProvider =
    NotifierProvider<WaiterCallsNotifier, List<WaiterCall>>(WaiterCallsNotifier.new);

final pendingWaiterCallsProvider = Provider<List<WaiterCall>>((ref) {
  return ref.watch(waiterCallsProvider).where((c) => c.isPending).toList();
});

// --- 9. SUPABASE CLOUD CONNECTION STATUS & GLOBAL SYNC ---
class SupabaseConnectionNotifier extends Notifier<bool> {
  @override
  bool build() => SupabaseService.isInitialized;

  void setConnected(bool connected) {
    state = connected;
  }
}

final supabaseConnectionProvider =
    NotifierProvider<SupabaseConnectionNotifier, bool>(SupabaseConnectionNotifier.new);

Future<void> syncAllCloudData(WidgetRef ref) async {
  if (!SupabaseService.isInitialized) return;
  await Future.wait([
    ref.read(settingsProvider.notifier).syncWithCloud(),
    ref.read(rolePermissionsProvider.notifier).syncWithCloud(),
    ref.read(menuProvider.notifier).syncWithCloud(),
    ref.read(menuCollectionsProvider.notifier).syncWithCloud(),
    ref.read(customersProvider.notifier).syncWithCloud(),
    ref.read(ledgerProvider.notifier).syncWithCloud(),
    ref.read(tablesProvider.notifier).syncWithCloud(),
    ref.read(kitchenTicketsProvider.notifier).syncWithCloud(),
    ref.read(waiterCallsProvider.notifier).syncWithCloud(),
    ref.read(invoicesProvider.notifier).syncWithCloud(),
    ref.read(staffDirectoryProvider.notifier).syncWithCloud(),
    ref.read(attendanceProvider.notifier).syncWithCloud(),
    ref.read(payrollAdjustmentsProvider.notifier).syncWithCloud(),
    ref.read(payrollRunsProvider.notifier).syncWithCloud(),
  ]);
}
