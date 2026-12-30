import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';
import 'ai/ai_models.dart';

class SettlementReceipt {
  final String? entryId;
  final DateTime? date;
  final double? newBalance;
  final String? message;
  final bool replay;
  final bool rejected;
  bool get success => message == null;

  const SettlementReceipt({required String this.entryId, required DateTime this.date,
    required double this.newBalance, this.replay = false}) : message = null, rejected = false;

  const SettlementReceipt.failure(String this.message, {this.rejected = false})
      : entryId = null, date = null, newBalance = null, replay = false;
}

class SupabaseService {
  static SupabaseClient? _client;
  static bool _configurationError = false;
  static String? lastCategoryError;
  static String? lastMenuError;
  static String? lastSettingsError;
  static const String _prefExtSettingsKey = 'mehta_settings_ext';
  static Future<dynamic> supplierLedger(Map<String, dynamic> params) =>
      _client!.rpc('supplier_ledger', params: params);

  static bool get requiresCloud => isInitialized || _configurationError;
  static bool get isInitialized => _client != null;

  static bool _isMissingRpc(PostgrestException e) => e.code == 'PGRST202' || e.code == '42883';

  static String _formatCategoryError(Object e, String action) {
    if (e is PostgrestException) {
      final msg = e.message;
      final lower = msg.toLowerCase();
      if (e.code == '42501' || lower.contains('row-level security') || lower.contains('permission denied')) {
        return 'Database blocked "$action" (missing SQL migration 014 / 009). '
            'Open Settings → Cloud Database → SQL Schema & Setup Guide and run the Collection Fix SQL in Supabase.';
      }
      if (_isMissingRpc(e)) {
        return 'Database collection RPC missing (migration 014 / 009). '
            'Run the Collection Fix SQL from Settings → Cloud Database in Supabase.';
      }
      if (e.code == '23505' || lower.contains('duplicate key')) {
        return 'A collection with that name already exists.';
      }
      return 'Could not $action: $msg';
    }
    return 'Could not $action. Check your connection and try again.';
  }

  // Compile-time environment configuration (--dart-define or --dart-define-from-file)
  static const String _envUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static String supabaseUrl = _envUrl;
  static String supabaseAnonKey = _envAnonKey;

  static const String _prefUrlKey = 'mehta_supabase_url';
  static const String _prefAnonKey = 'mehta_supabase_anon_key';

  /// Auto-initialize from stored SharedPreferences or --dart-define on app startup.
  /// Fails safely to offline local mode when credentials are not configured.
  static Future<bool> initFromPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var url = prefs.getString(_prefUrlKey)?.trim() ?? '';
      var anonKey = prefs.getString(_prefAnonKey)?.trim() ?? '';

      // If preferences are empty, fall back to compile-time environment variables
      if (url.isEmpty || anonKey.isEmpty) {
        url = _envUrl.trim();
        anonKey = _envAnonKey.trim();
      }

      if (url.isNotEmpty && anonKey.isNotEmpty) {
        final host = Uri.tryParse(url)?.host ?? 'configured-host';
        debugPrint('Configured Supabase credentials detected for $host. Initializing...');
        return await initialize(url: url, anonKey: anonKey);
      } else {
        debugPrint('No Supabase credentials configured. Running securely in standalone Local Mode.');
      }
    } catch (e) {
      _configurationError = true;
      debugPrint('Error reading Supabase preferences: $e');
    }
    return false;
  }

  /// Initialize Supabase client if valid URL and key are provided
  static Future<bool> initialize({required String url, required String anonKey}) async {
    _configurationError = true;
    final cleanUrl = url.trim();
    final cleanKey = anonKey.trim();

    if (cleanUrl.isEmpty || cleanKey.isEmpty) {
      debugPrint('Supabase credentials empty. Operating in standalone Local Mode.');
      _client = null;
      _configurationError = cleanUrl.isNotEmpty || cleanKey.isNotEmpty;
      supabaseUrl = '';
      supabaseAnonKey = '';
      return false;
    }

    try {
      try {
        await Supabase.initialize(
          url: cleanUrl,
          // ignore: deprecated_member_use
          anonKey: cleanKey,
        );
        _client = Supabase.instance.client;
      } catch (e) {
        // If Supabase was already initialized previously in this runtime, use direct SupabaseClient
        _client = SupabaseClient(cleanUrl, cleanKey);
      }

      _configurationError = false;
      supabaseUrl = cleanUrl;
      supabaseAnonKey = cleanKey;
      final host = Uri.tryParse(cleanUrl)?.host ?? cleanUrl;
      debugPrint('Supabase successfully initialized for: $host');
      return true;
    } catch (e) {
      debugPrint('Supabase initialization error: $e');
      _client = null;
      return false;
    }
  }

  /// Save credentials to SharedPreferences and initialize connection
  static Future<bool> saveAndInitialize({required String url, required String anonKey}) async {
    final cleanUrl = url.trim();
    final cleanKey = anonKey.trim();

    final success = await initialize(url: cleanUrl, anonKey: cleanKey);
    if (success) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefUrlKey, cleanUrl);
        await prefs.setString(_prefAnonKey, cleanKey);
      } catch (e) {
        debugPrint('Error saving Supabase preferences: $e');
      }
    }
    return success;
  }

  /// Disconnect and reset to local in-memory fallback mode
  static Future<void> disconnect() async {
    _configurationError = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefUrlKey);
      await prefs.remove(_prefAnonKey);
    } catch (e) {
      debugPrint('Error clearing Supabase preferences: $e');
    }
    _client = null;
    supabaseUrl = _envUrl;
    supabaseAnonKey = _envAnonKey;
  }

  /// Test connection with provided or existing credentials
  static Future<({bool success, String message})> testConnection({String? url, String? anonKey}) async {
    final testUrl = (url ?? supabaseUrl).trim();
    final testKey = (anonKey ?? supabaseAnonKey).trim();

    if (testUrl.isEmpty || testKey.isEmpty) {
      return (success: false, message: 'Please enter both the Supabase URL and Anon Key.');
    }

    try {
      final client = SupabaseClient(testUrl, testKey);
      // Query settings table to verify schema
      final res = await client.from('restaurant_settings').select('restaurant_name').limit(1);
      return (
        success: true,
        message: 'Connected successfully! Found ${res.length} restaurant profile row(s).'
      );
    } on PostgrestException catch (e) {
      if (e.code == '42P01') {
        return (
          success: false,
          message: 'Connected to Supabase, but schema tables are missing. Please execute "supabase_schema.sql" in your Supabase SQL Editor.'
        );
      }
      return (success: false, message: 'Supabase Database Error: ${e.message} (Code: ${e.code})');
    } catch (e) {
      return (success: false, message: 'Connection failed: $e');
    }
  }

  // --- 1. RESTAURANT SETTINGS (Cloud Sync) ---
  static Future<Map<String, dynamic>> _loadLocalExtSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefExtSettingsKey);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  static Future<void> _saveLocalExtSettings(RestaurantSettings s) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefExtSettingsKey,
        jsonEncode({
          'tagline': s.tagline,
          'email': s.email,
          'service_charge_rate': s.serviceChargeRate,
          'receipt_footer_note': s.receiptFooterNote,
          'thermal_paper_width': s.thermalPaperWidth,
          'auto_print_receipt': s.autoPrintReceipt,
        }),
      );
    } catch (_) {}
  }

  static Future<RestaurantSettings?> fetchRestaurantSettings() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('restaurant_settings')
          .select()
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (data == null) return null;
      final localExt = await _loadLocalExtSettings();

      return RestaurantSettings(
        id: data['id']?.toString() ?? '',
        restaurantName: data['restaurant_name']?.toString() ?? 'Mehta Restaurant',
        tagline: data['tagline']?.toString() ??
            localExt['tagline']?.toString() ??
            'Since 1955 • Pure Veg Restaurant & Sweets',
        address: data['address']?.toString() ?? 'Main Road, Station Road Market',
        phone: data['phone']?.toString() ?? '+91 98290 12345',
        email: data['email']?.toString() ?? localExt['email']?.toString() ?? '',
        gstin: data['gstin']?.toString() ?? '',
        gstEnabled: data['gst_enabled'] as bool? ?? false,
        taxRate: (data['tax_rate'] as num?)?.toDouble() ?? 5.0,
        serviceChargeRate: (data['service_charge_rate'] as num?)?.toDouble() ??
            (localExt['service_charge_rate'] as num?)?.toDouble() ??
            0.0,
        invoicePrefix: data['invoice_prefix']?.toString() ?? 'MR-',
        nextInvoiceNumber: (data['next_invoice_number'] as num?)?.toInt() ?? 1001,
        upiId: data['upi_id']?.toString() ?? 'mehtarestaurant@okhdfcbank',
        upiPayeeName: data['upi_payee_name']?.toString() ?? 'Mehta Restaurant',
        inventoryTrackingEnabled: data['inventory_tracking_enabled'] as bool? ?? false,
        receiptFooterNote: data['receipt_footer_note']?.toString() ??
            localExt['receipt_footer_note']?.toString() ??
            'Thank you! Visit Again.',
        thermalPaperWidth: (data['thermal_paper_width'] as num?)?.toInt() ??
            (localExt['thermal_paper_width'] as num?)?.toInt() ??
            80,
        autoPrintReceipt: data['auto_print_receipt'] as bool? ??
            (localExt['auto_print_receipt'] as bool? ?? false),
      );
    } catch (e) {
      debugPrint('Error fetching settings from Supabase: $e');
      return null;
    }
  }

  static Future<bool> saveRestaurantSettings(RestaurantSettings s) async {
    await _saveLocalExtSettings(s);
    if (!isInitialized) return false;
    lastSettingsError = null;
    try {
      // 1. Try RPC save_restaurant_settings first
      try {
        await _client!.rpc('save_restaurant_settings', params: {
          'p_restaurant_name': s.restaurantName,
          'p_address': s.address,
          'p_phone': s.phone,
          'p_gstin': s.gstin,
          'p_gst_enabled': s.gstEnabled,
          'p_tax_rate': s.taxRate,
          'p_invoice_prefix': s.invoicePrefix,
          'p_next_invoice_number': s.nextInvoiceNumber,
          'p_upi_id': s.upiId,
          'p_upi_payee_name': s.upiPayeeName,
          'p_inventory_tracking_enabled': s.inventoryTrackingEnabled,
          'p_tagline': s.tagline,
          'p_email': s.email,
          'p_receipt_footer_note': s.receiptFooterNote,
          'p_thermal_paper_width': s.thermalPaperWidth,
          'p_service_charge_rate': s.serviceChargeRate,
          'p_auto_print_receipt': s.autoPrintReceipt,
        });
        return true;
      } catch (rpcErr) {
        debugPrint('save_restaurant_settings RPC fallback to direct update: $rpcErr');
      }

      final coreRow = <String, dynamic>{
        'restaurant_name': s.restaurantName,
        'address': s.address,
        'phone': s.phone,
        'gstin': s.gstin,
        'gst_enabled': s.gstEnabled,
        'tax_rate': s.taxRate,
        'invoice_prefix': s.invoicePrefix,
        'next_invoice_number': s.nextInvoiceNumber,
        'upi_id': s.upiId,
        'upi_payee_name': s.upiPayeeName,
        'inventory_tracking_enabled': s.inventoryTrackingEnabled,
        'updated_at': DateTime.now().toIso8601String(),
      };

      final fullRow = <String, dynamic>{
        ...coreRow,
        'tagline': s.tagline,
        'email': s.email,
        'service_charge_rate': s.serviceChargeRate,
        'receipt_footer_note': s.receiptFooterNote,
        'thermal_paper_width': s.thermalPaperWidth,
        'auto_print_receipt': s.autoPrintReceipt,
      };

      Future<void> writeRow(Map<String, dynamic> payload) async {
        String? targetId = s.id.isNotEmpty ? s.id : null;
        if (targetId == null) {
          final latest = await _client!
              .from('restaurant_settings')
              .select('id')
              .order('updated_at', ascending: false)
              .limit(1)
              .maybeSingle();
          targetId = latest?['id']?.toString();
        }
        if (targetId != null && targetId.isNotEmpty) {
          await _client!.from('restaurant_settings').update(payload).eq('id', targetId);
        } else {
          await _client!.from('restaurant_settings').insert(payload);
        }
      }

      try {
        await writeRow(fullRow);
      } on PostgrestException catch (e) {
        if (e.code == '42703' || e.code == 'PGRST204') {
          await writeRow(coreRow);
        } else {
          rethrow;
        }
      }
      return true;
    } on PostgrestException catch (e) {
      lastSettingsError = e.message;
      debugPrint('Error saving settings to Supabase: $e');
      return false;
    } catch (e) {
      lastSettingsError = e.toString();
      debugPrint('Error saving settings to Supabase: $e');
      return false;
    }
  }

  // --- 2. MENU ITEMS (Cloud Sync) ---
  static Future<List<MenuItem>?> fetchMenuItems() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!.from('menu_items').select().order('category');
      final List<MenuItem> items = [];
      for (final row in data) {
        items.add(
          MenuItem(
            id: row['id']?.toString() ?? '',
            sku: row['sku']?.toString() ?? '',
            name: row['name']?.toString() ?? '',
            category: row['category']?.toString() ?? 'Main Course',
            price: (row['price'] as num?)?.toDouble() ?? 0.0,
            isVeg: row['is_veg'] as bool? ?? true,
            isAvailable: row['is_available'] as bool? ?? true,
            soldByWeight: row['sold_by_weight'] == true,
            isPackaged: row['is_packaged'] as bool? ?? false,
            stockQuantity: (row['stock_quantity'] as num?)?.toInt() ?? 0,
            lowStockThreshold: (row['low_stock_threshold'] as num?)?.toInt() ?? 5,
            description: row['description']?.toString(),
            imageUrl: row['image_url']?.toString(),
          ),
        );
      }
      return items;
    } catch (e) {
      debugPrint('Error fetching menu from Supabase: $e');
      return null;
    }
  }

  static Future<bool> saveMenuItem(MenuItem item, {required bool create, required String collectionId, bool includePricingMode = false}) async {
    if (!isInitialized) return false;
    lastMenuError = null;
    try {
      final values = <String,dynamic>{
        if (create) 'id': item.id,
        'category_id': collectionId,
        'sku': item.sku,
        'name': item.name,
        'category': item.category,
        'price': item.price,
        'is_veg': item.isVeg,
        'is_available': item.isAvailable,
        if (item.soldByWeight || includePricingMode) 'sold_by_weight': item.soldByWeight,
        'is_packaged': item.isPackaged,
        'stock_quantity': item.stockQuantity,
        'low_stock_threshold': item.lowStockThreshold,
        'description': item.description,
        'image_url': item.imageUrl,
        'updated_at': DateTime.now().toIso8601String(),
      };
      final table = _client!.from('menu_items');
      final rows = create
          ? await table.insert(values).select('id')
          : await table.update(values).eq('id',item.id).select('id');
      if (rows.length != 1) {
        lastMenuError = 'Menu item could not be updated in the database.';
        return false;
      }
      return true;
    } catch (e) {
      lastMenuError = e is PostgrestException ? e.message : e.toString();
      debugPrint('Error saving menu item: $e');
      return false;
    }
  }

  // Stock and availability writes must never recreate items or restore an old category.
  static Future<bool> updateMenuStock(MenuItem item, {bool availabilityOnly = false}) async {
    if (!isInitialized) return false;
    try {
      final rows = await _client!.from('menu_items').update({
        'is_available': item.isAvailable,
        if (!availabilityOnly) 'stock_quantity': item.stockQuantity,
        if (!availabilityOnly) 'low_stock_threshold': item.lowStockThreshold,
      }).eq('id',item.id).select('id');
      return rows.length == 1;
    } catch (e) {
      debugPrint('Error updating menu stock: $e');
      return false;
    }
  }

  static Future<bool> moveMenuItems(Set<String> ids, MenuCollection category) async {
    if (!isInitialized || ids.isEmpty) return false;
    try {
      final rows = await _client!.from('menu_items').update({
        'category': category.name,
        'category_id': category.id,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).inFilter('id', ids.toList()).select('id');
      return rows.length == ids.length;
    } catch (e) {
      debugPrint('Could not move menu items: $e');
      return false;
    }
  }

  static Future<bool> deleteMenuItem(String id) async {
    if (!isInitialized) return false;
    try {
      final rows = await _client!.from('menu_items').delete().eq('id', id).select('id');
      return rows.length == 1;
    } catch (e) {
      debugPrint('Error deleting menu item: $e');
      return false;
    }
  }

  // --- 2B. MENU COLLECTIONS / CATEGORIES (Cloud Sync) ---
  static Future<List<MenuCollection>?> fetchMenuCategories() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('menu_categories')
          .select()
          .order('display_order', ascending: true)
          .order('name', ascending: true);
      final List<MenuCollection> categories = [];
      for (final row in data) {
        categories.add(
          MenuCollection(
            id: row['id']?.toString() ?? '',
            name: row['name']?.toString() ?? '',
            displayOrder: (row['display_order'] as num?)?.toInt() ?? 0,
            isActive: row['is_active'] as bool? ?? true,
          ),
        );
      }
      return categories;
    } catch (e) {
      debugPrint('Error fetching menu categories from Supabase: $e');
      return null;
    }
  }

  static Future<bool> saveMenuCategory(MenuCollection collection, {required bool create}) async {
    if (!isInitialized) return false;
    lastCategoryError = null;
    try {
      final table = _client!.from('menu_categories');
      final rows = create
          ? await table.insert({
              'id': collection.id, 'name': collection.name,
              'display_order': collection.displayOrder, 'is_active': collection.isActive,
            }).select('id')
          : await table.update({'is_active': collection.isActive}).eq('id', collection.id).select('id');
      if (rows.length != 1) {
        lastCategoryError = create
            ? 'Collection could not be created in the database.'
            : 'Collection was not found or permission was denied.';
        return false;
      }
      return true;
    } catch (e) {
      lastCategoryError = _formatCategoryError(e, create ? 'create collection' : 'update collection');
      debugPrint('Could not save collection: $e');
      return false;
    }
  }

  static Future<bool> updateMenuCategoriesOrder(List<MenuCollection> collections) async {
    if (!isInitialized) return false;
    lastCategoryError = null;
    try {
      final results = await Future.wait([
        for (final col in collections)
          _client!.from('menu_categories').update({'display_order':col.displayOrder})
            .eq('id', col.id).select('id'),
      ]);
      if (!results.every((rows) => rows.length == 1)) {
        lastCategoryError = 'Could not save the new collection order.';
        return false;
      }
      return true;
    } catch (e) {
      lastCategoryError = _formatCategoryError(e, 'reorder collections');
      debugPrint('Could not reorder collections: $e');
      return false;
    }
  }

  static Future<List<String>> _findMatchingMenuItemIds(MenuCollection collection) async {
    final oldKey = collection.name.trim().toLowerCase();
    final rows = await _client!.from('menu_items').select('id, category, category_id');
    return [
      for (final row in rows)
        if (row['category_id']?.toString() == collection.id ||
            (row['category']?.toString().trim().toLowerCase() ?? '') == oldKey)
          if (row['id']?.toString() case final id? when id.isNotEmpty) id,
    ];
  }

  static Future<bool> _changeMenuCategoryFallback(
    MenuCollection collection, {
    String? renameTo,
    String? moveTo,
  }) async {
    final action = renameTo != null ? 'rename collection' : 'delete collection';
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final itemIds = await _findMatchingMenuItemIds(collection);

      if (renameTo != null) {
        final newName = renameTo.trim();
        final updated = await _client!
            .from('menu_categories')
            .update({'name': newName})
            .eq('id', collection.id)
            .select('id');
        if (updated.length != 1) {
          lastCategoryError = 'Collection "${collection.name}" was not found in the database.';
          return false;
        }
        if (itemIds.isNotEmpty) {
          try {
            await _client!.from('menu_items').update({
              'category': newName,
              'category_id': collection.id,
              'updated_at': nowIso,
            }).inFilter('id', itemIds);
          } catch (e) {
            try {
              await _client!.from('menu_categories').update({'name': collection.name}).eq('id', collection.id);
            } catch (_) {}
            rethrow;
          }
        }
        return true;
      }

      if (moveTo != null && moveTo.trim().isNotEmpty) {
        final targetName = moveTo.trim();
        final allCats = await _client!.from('menu_categories').select('id, name');
        final targetRow = allCats
            .where((r) => (r['name']?.toString().trim().toLowerCase() ?? '') == targetName.toLowerCase())
            .firstOrNull;
        final resolvedName = targetRow?['name']?.toString() ?? targetName;
        final resolvedId = targetRow?['id']?.toString();
        if (itemIds.isNotEmpty) {
          await _client!.from('menu_items').update({
            'category': resolvedName,
            'category_id': ?resolvedId,
            'updated_at': nowIso,
          }).inFilter('id', itemIds);
        }
      } else if (itemIds.isNotEmpty) {
        await _client!.from('menu_items').update({
          'category_id': null,
          'updated_at': nowIso,
        }).inFilter('id', itemIds);
      }

      final deleted = await _client!
          .from('menu_categories')
          .delete()
          .eq('id', collection.id)
          .select('id');
      if (deleted.isEmpty) {
        final remaining = await _client!
            .from('menu_categories')
            .select('id')
            .eq('id', collection.id)
            .maybeSingle();
        if (remaining != null) {
          lastCategoryError =
              'Database blocked "$action" (missing SQL migration 014 / 009). '
              'Open Settings → Cloud Database → SQL Schema & Setup Guide and run the Collection Fix SQL in Supabase.';
          return false;
        }
      }
      return true;
    } catch (e) {
      lastCategoryError = _formatCategoryError(e, action);
      debugPrint('Could not change menu collection via fallback: $e');
      return false;
    }
  }

  static Future<bool> changeMenuCategory(MenuCollection collection, {String? renameTo, String? moveTo}) async {
    if (!isInitialized) return false;
    lastCategoryError = null;
    try {
      final result = await _client!.rpc(
        renameTo != null ? 'rename_menu_category' : 'delete_menu_category_and_reassign',
        params: {
          'p_category_id': collection.id,
          'p_old_name': collection.name,
          if (renameTo != null) 'p_new_name': renameTo else 'p_target_category': moveTo,
        },
      );
      if (result is Map && result['success'] == true) {
        return true;
      }
      lastCategoryError = (result is Map ? result['message']?.toString() : null) ??
          'Could not update the collection.';
      return false;
    } on PostgrestException catch (e) {
      if (_isMissingRpc(e)) {
        return _changeMenuCategoryFallback(collection, renameTo: renameTo, moveTo: moveTo);
      }
      lastCategoryError = _formatCategoryError(
        e,
        renameTo != null ? 'rename collection' : 'delete collection',
      );
      debugPrint('Could not change menu collection: $e');
      return false;
    } catch (e) {
      lastCategoryError = _formatCategoryError(
        e,
        renameTo != null ? 'rename collection' : 'delete collection',
      );
      debugPrint('Could not change menu collection: $e');
      return false;
    }
  }

  // --- 3. CUSTOMERS (Cloud Sync) ---
  static Future<List<Customer>?> fetchCustomers() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!.from('customers').select().order('name');
      final List<Customer> customers = [];
      for (final row in data) {
        customers.add(
          Customer(
            id: row['id']?.toString() ?? '',
            name: row['name']?.toString() ?? '',
            phone: row['phone']?.toString() ?? '',
            notes: row['notes']?.toString(),
          ),
        );
      }
      return customers;
    } catch (e) {
      debugPrint('Error fetching customers from Supabase: $e');
      return null;
    }
  }

  static Future<bool> upsertCustomer(Customer customer) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('customers').upsert({
        'id': customer.id,
        'name': customer.name,
        'phone': customer.phone,
        'notes': customer.notes,
        'updated_at': DateTime.now().toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('Error upserting customer: $e');
      return false;
    }
  }

  static Future<bool> deleteCustomer(String id) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('customers').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleting customer: $e');
      return false;
    }
  }

  // --- 4. LEDGER ENTRIES (Cloud Sync) ---
  static Future<List<LedgerEntry>?> fetchLedgerEntries() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!.from('ledger_entries').select().order('date', ascending: false);
      final List<LedgerEntry> entries = [];
      for (final row in data) {
        entries.add(
          LedgerEntry(
            id: row['id']?.toString() ?? '',
            customerId: row['customer_id']?.toString() ?? '',
            type: row['type'] == 'credit' ? LedgerType.credit : LedgerType.debit,
            amount: (row['amount'] as num?)?.toDouble() ?? 0.0,
            referenceType: row['reference_type']?.toString() ?? 'INVOICE',
            referenceNumber: row['reference_number']?.toString() ?? '',
            description: row['description']?.toString() ?? '',
            date: DateTime.tryParse(row['date']?.toString() ?? '') ?? DateTime.now(),
          ),
        );
      }
      return entries;
    } catch (e) {
      debugPrint('Error fetching ledger from Supabase: $e');
      return null;
    }
  }

  static Future<bool> addLedgerEntry(LedgerEntry entry) async {
    if (!isInitialized) return false;
    try {
      // Settlements must use recordKhataSettlement, never a single-table insert.
      if (entry.referenceType == 'PAYMENT') return false;

      if (entry.referenceType == 'INVOICE') {
        try {
          final existing = await _client!
              .from('ledger_entries')
              .select('id')
              .eq('customer_id', entry.customerId)
              .eq('reference_number', entry.referenceNumber)
              .limit(1);
          if (existing.isNotEmpty) {
            debugPrint('Ledger entry for ${entry.referenceNumber} already recorded by RPC. Skipping duplicate.');
            return true;
          }
        } catch (_) {}
      }

      await _client!.from('ledger_entries').insert({
        'id': entry.id,
        'customer_id': entry.customerId,
        'type': entry.type == LedgerType.credit ? 'credit' : 'debit',
        'amount': entry.amount,
        'reference_type': entry.referenceType,
        'reference_number': entry.referenceNumber,
        'description': entry.description,
        'date': entry.date.toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('Error adding ledger entry: $e');
      return false;
    }
  }

  static Future<bool> updateLedgerEntry(LedgerEntry entry) async {
    if (!isInitialized) return false;
    try {
      try {
        final res = await _client!.rpc('update_ledger_record', params: {
          'p_id': entry.id,
          'p_amount': entry.amount,
          'p_type': entry.type == LedgerType.credit ? 'credit' : 'debit',
          'p_reference_type': entry.referenceType,
          'p_reference_number': entry.referenceNumber,
          'p_description': entry.description,
          'p_date': entry.date.toIso8601String(),
        });
        if (res != null) return true;
      } catch (_) {}

      await _client!.from('ledger_entries').update({
        'amount': entry.amount,
        'type': entry.type == LedgerType.credit ? 'credit' : 'debit',
        'reference_type': entry.referenceType,
        'reference_number': entry.referenceNumber,
        'description': entry.description,
        'date': entry.date.toIso8601String(),
      }).eq('id', entry.id);
      return true;
    } catch (e) {
      debugPrint('Error updating ledger entry in Supabase: $e');
      return false;
    }
  }

  static Future<bool> deleteLedgerEntries(List<String> ids) async {
    if (!isInitialized || ids.isEmpty) return false;
    try {
      try {
        final res = await _client!.rpc('delete_ledger_records', params: {'p_ids': ids});
        if (res != null) return true;
      } catch (_) {}

      await _client!.from('ledger_entries').delete().filter('id', 'in', ids);
      return true;
    } catch (e) {
      debugPrint('Error deleting ledger entries: $e');
      return false;
    }
  }

  static Future<bool> deleteLedgerEntriesForCustomer(String customerId) async {
    if (!isInitialized) return false;
    try {
      try {
        final res = await _client!.rpc('delete_customer_ledger_records', params: {'p_customer_id': customerId});
        if (res != null) return true;
      } catch (_) {}

      await _client!.from('ledger_entries').delete().eq('customer_id', customerId);
      return true;
    } catch (e) {
      debugPrint('Error deleting customer ledger entries: $e');
      return false;
    }
  }

  // --- 5. TABLES (Cloud Sync) ---
  static Future<List<RestaurantTable>?> fetchTables() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!.from('tables').select().order('table_number');
      final List<RestaurantTable> tables = [];
      for (final row in data) {
        TableState state = TableState.available;
        final st = row['status']?.toString();
        if (st == 'occupied') state = TableState.occupied;
        if (st == 'billed' || st == 'billing') state = TableState.billing;
        if (st == 'cleaning') state = TableState.cleaning;

        tables.add(
          RestaurantTable(
            id: row['id']?.toString() ?? '',
            tableNumber: row['table_number']?.toString() ?? '',
            name: row['name']?.toString() ?? '',
            section: row['section']?.toString() ?? 'Indoor AC',
            capacity: (row['capacity'] as num?)?.toInt() ?? 6,
            status: state,
            guestCount: (row['guest_count'] as num?)?.toInt() ?? 0,
            activeOrderId: row['active_order_id']?.toString(),
            mergedInto: row['merged_into']?.toString(),
          ),
        );
      }
      return tables;
    } catch (e) {
      debugPrint('Error fetching tables from Supabase: $e');
      return null;
    }
  }

  static Future<bool> updateTable(RestaurantTable table) async {
    if (!isInitialized) return false;
    try {
      String statusStr = 'available';
      if (table.status == TableState.occupied) statusStr = 'occupied';
      if (table.status == TableState.billing) statusStr = 'billed';
      if (table.status == TableState.cleaning) statusStr = 'cleaning';

      final Map<String, dynamic> row = {
        'id': table.id,
        'table_number': table.tableNumber,
        'name': table.name,
        'section': table.section,
        'capacity': table.capacity,
        'status': statusStr,
        'guest_count': table.guestCount,
        'active_order_id': table.activeOrderId,
        'merged_into': table.mergedInto,
        'updated_at': DateTime.now().toIso8601String(),
      };

      try {
        await _client!.from('tables').upsert(row);
      } catch (err) {
        // Fallback without name & section if columns don't exist yet in Supabase schema
        row.remove('name');
        row.remove('section');
        await _client!.from('tables').upsert(row);
      }
      return true;
    } catch (e) {
      debugPrint('Error updating table in Supabase: $e');
      return false;
    }
  }

  static Future<bool> deleteTable(String id) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('tables').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleting table from Supabase: $e');
      return false;
    }
  }

  // --- 6. INVOICES & ORDERS (Atomic RPC & Cloud Storage) ---
  static Future<bool> saveInvoice(Invoice invoice) async =>
      await finalizeInvoice(invoice) != null;

  // Never substitute a direct insert for a failed financial transaction.
  static Future<Invoice?> finalizeInvoice(Invoice invoice) async {
    final client = _client;
    if (client == null) return null;
    try {
      final itemsJson = invoice.items.map((it) => {
        'menu_item_id': it.menuItemId,
        'name': it.name,
        'unit_price': it.unitPrice,
        if (it.portion != null) ...{
          'weight_grams': it.portion!.grams,
          'paise_per_kg': it.portion!.paisePerKg,
        },
        'quantity': it.quantity,
        'notes': it.notes,
      }).toList();

      final response = await client.rpc(
          invoice.isSplitBill ? 'finalize_split_invoice' : 'finalize_invoice_transaction', params: {
          if (invoice.isSplitBill) ...{
            'p_splits': invoice.splits!.map((split) => {
              'id': split.id, 'label': split.label, 'amount': split.amount,
              'payment_mode': split.paymentMode, 'is_paid': split.isPaid,
              'customer_name': split.customerName, 'customer_phone': split.customerPhone,
            }).toList(),
            'p_split_summary': invoice.splitSummary,
          },
          'p_idempotency_key': invoice.id,
          'p_table_number': invoice.tableNumber,
          'p_subtotal': invoice.subtotal,
          'p_tax_amount': invoice.taxAmount,
          'p_grand_total': invoice.grandTotal,
          'p_cash_paid': invoice.cashPaid,
          'p_upi_paid': invoice.upiPaid,
          'p_credit_amount': invoice.creditAmount,
          'p_customer_name': invoice.customerName,
          'p_customer_phone': invoice.customerPhone,
          'p_customer_id': null,
          'p_staff_id': null,
          'p_upi_reference': null,
          'p_items': itemsJson,
      }).timeout(const Duration(seconds: 20));
      final committed = parseInvoiceConfirmation(invoice, response);
      if (committed == null) return null;
      if (response['idempotent_replay'] == true) {
        // A retry may have different tenders even when its total is unchanged.
        final row = await client.from('invoices').select()
            .eq('id', invoice.id).single().timeout(const Duration(seconds: 10));
        final items = row['items'];
        if ((!invoice.isSplitBill && row['splits'] != null) ||
            row['invoice_number'] != committed.invoiceNumber ||
            row['table_number'] != invoice.tableNumber ||
            row['is_voided'] == true ||
            row['customer_name'] != invoice.customerName ||
            row['customer_phone'] != invoice.customerPhone ||
            !_sameMoney(row['cash_paid'], invoice.cashPaid) ||
            !_sameMoney(row['upi_paid'], invoice.upiPaid) ||
            !_sameMoney(row['credit_amount'], invoice.creditAmount) ||
            items is! List || items.length != itemsJson.length) {
          return null;
        }
        for (var i = 0; i < items.length; i++) {
          if (items[i] is! Map || !mapEquals(Map<String, dynamic>.from(items[i]), itemsJson[i])) {
            return null;
          }
        }
      }
      return committed;
    } catch (error) {
      debugPrint('Invoice confirmation unavailable: ${error.runtimeType}');
      return null;
    }
  }

  static bool _sameMoney(dynamic value, double expected) =>
      value is num && value.isFinite && (value * 100).round() == (expected * 100).round();

  static Invoice? parseInvoiceConfirmation(Invoice draft, dynamic response) {
    if (response is! Map || response['success'] != true ||
        response['invoice_id'] != draft.id ||
        !_sameMoney(response['grand_total'], draft.grandTotal)) {
      return null;
    }
    final number = response['invoice_number'];
    if (number is! String || number.trim().isEmpty) return null;
    final timestamp = DateTime.tryParse(response['created_at'].toString());
    if (timestamp == null) return null;
    return draft.copyWith(invoiceNumber: number.trim(), issuedAt: timestamp.toLocal());
  }

  static Future<List<Invoice>?> fetchInvoices() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('invoices')
          .select()
          .order('created_at', ascending: false);

      final List<Invoice> result = [];
      for (final row in data) {
        final itemsRaw = row['items'];
        final List<OrderItem> items = [];
        if (itemsRaw is List) {
          for (final it in itemsRaw) {
            if (it is Map) {
              items.add(OrderItem(
                id: it['id']?.toString() ?? it['menu_item_id']?.toString() ?? 'it_${DateTime.now().microsecondsSinceEpoch}',
                menuItemId: it['menu_item_id']?.toString() ?? '',
                name: it['name']?.toString() ?? '',
                portion: it['paise_per_kg'] is num
                    ? WeighedPortion.parse(it['weight_grams'].toString(), ((it['paise_per_kg'] as num) / 100).toStringAsFixed(2))
                    : null,
                unitPrice: (it['unit_price'] as num?)?.toDouble() ?? 0.0,
                quantity: (it['quantity'] as num?)?.toInt() ?? 1,
                notes: it['notes']?.toString(),
              ));
            }
          }
        }

        List<PayerSplit>? splits;
        final splitsRaw = row['splits'];
        if (splitsRaw is List && splitsRaw.isNotEmpty) {
          splits = [];
          for (final sp in splitsRaw) {
            if (sp is Map) {
              splits.add(PayerSplit(
                id: sp['id']?.toString() ?? 'sp_${DateTime.now().microsecondsSinceEpoch}',
                label: sp['label']?.toString() ?? 'Payer',
                amount: (sp['amount'] as num?)?.toDouble() ?? 0.0,
                paymentMode: sp['payment_mode']?.toString() ?? 'UPI',
                isPaid: sp['is_paid'] as bool? ?? true,
                customerName: sp['customer_name']?.toString(),
                customerPhone: sp['customer_phone']?.toString(),
              ));
            }
          }
        }

        final issuedAt = DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now();
        final isVoided = row['is_voided'] as bool? ?? false;
        final voidReason = row['void_reason']?.toString();

        result.add(Invoice(
          id: row['id']?.toString() ?? '',
          invoiceNumber: row['invoice_number']?.toString() ?? '',
          tableNumber: row['table_number']?.toString() ?? '',
          customerName: row['customer_name']?.toString(),
          customerPhone: row['customer_phone']?.toString(),
          items: items,
          subtotal: (row['subtotal'] as num?)?.toDouble() ?? 0.0,
          taxAmount: (row['tax_amount'] as num?)?.toDouble() ?? 0.0,
          grandTotal: (row['grand_total'] as num?)?.toDouble() ?? 0.0,
          cashPaid: (row['cash_paid'] as num?)?.toDouble() ?? 0.0,
          upiPaid: (row['upi_paid'] as num?)?.toDouble() ?? 0.0,
          creditAmount: (row['credit_amount'] as num?)?.toDouble() ?? 0.0,
          issuedAt: issuedAt,
          splits: splits,
          splitSummary: row['split_summary']?.toString(),
          isVoided: isVoided,
          voidReason: voidReason,
        ));
      }
      return result;
    } catch (e) {
      debugPrint('Error fetching invoices from Supabase: $e');
      return null;
    }
  }

  static Future<bool> deleteInvoice(String id) => bulkDeleteInvoices([id]);

  static Future<bool> bulkDeleteInvoices(List<String> ids) async {
    if (!isInitialized || ids.isEmpty) return false;
    try {
      final result = await _client!.rpc('delete_invoice_records', params: {
        'p_ids': ids.toSet().toList(),
      }).timeout(const Duration(seconds: 20));
      return result is Map && result['success'] == true &&
          result['deleted_count'] == ids.toSet().length;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> clearAllInvoices() async {
    if (!isInitialized) return false;
    try {
      final result = await _client!.rpc('clear_all_invoice_records')
          .timeout(const Duration(seconds: 20));
      return result is Map && result['success'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Atomic Khata Settlement RPC (Records repayment and updates ledger)
  static Future<SettlementReceipt> recordKhataSettlement({
    required String customerId,
    required double amount,
    String paymentMethod = 'cash',
    String? referenceNumber,
    String description = 'Khata Repayment',
  }) async {
    final client = _client;
    if (client == null) return const SettlementReceipt.failure('Supabase offline');
    final reference = referenceNumber?.trim() ?? '';
    if (reference.isEmpty) return const SettlementReceipt.failure('Missing payment reference');
    try {
      final res = await client.rpc('record_khata_settlement_v2', params: {
        'p_customer_id': customerId,
        'p_amount': amount,
        'p_payment_method': paymentMethod,
        'p_reference_number': reference,
        'p_description': description,
      }).timeout(const Duration(seconds: 20));
      final parsed = _parseSettlementReceipt(res, customerId: customerId, amount: amount, reference: reference);
      if (parsed != null) return parsed;
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' || error.code == '42883') {
        return _recordKhataSettlementLegacyRpc(
          client,
          customerId: customerId,
          amount: amount,
          paymentMethod: paymentMethod,
          reference: reference,
          description: description,
        );
      }
      if (error.code == 'P0001') {
        return SettlementReceipt.failure(
          error.message.trim().isNotEmpty
              ? error.message
              : 'Payment rejected. Check the balance and reference.',
          rejected: true,
        );
      }
    } catch (error) {
      debugPrint('Settlement confirmation unavailable: ${error.runtimeType}');
    }
    return const SettlementReceipt.failure('Payment unconfirmed. Check history before retrying.');
  }

  static SettlementReceipt? _parseSettlementReceipt(
    dynamic res, {
    required String customerId,
    required double amount,
    required String reference,
  }) {
    if (res is Map &&
        res['success'] == true &&
        res['customer_id'] == customerId &&
        res['reference_number']?.toString().toLowerCase() == reference.toLowerCase() &&
        _sameMoney(res['amount_settled'], amount) &&
        res['new_balance'] is num &&
        res['entry_id'] is String &&
        (res['entry_id'] as String).isNotEmpty) {
      final date = DateTime.tryParse(res['date'].toString());
      final balance = (res['new_balance'] as num).toDouble();
      if (date != null && balance.isFinite) {
        return SettlementReceipt(
          entryId: res['entry_id'] as String,
          date: date.toLocal(),
          newBalance: balance,
          replay: res['idempotent_replay'] == true,
        );
      }
    }
    return null;
  }

  static int _sumLedgerBalancePaise(List<dynamic> rows) {
    var paise = 0;
    for (final row in rows) {
      final amt = ((row['amount'] as num?)?.toDouble() ?? 0.0) * 100;
      final rounded = amt.round();
      paise += (row['type']?.toString() == 'debit') ? rounded : -rounded;
    }
    return paise;
  }

  /// Fallback when migration 010 (`record_khata_settlement_v2`) is not yet applied
  /// and the database exposes the original `record_khata_settlement` RPC.
  static Future<SettlementReceipt> _recordKhataSettlementLegacyRpc(
    SupabaseClient client, {
    required String customerId,
    required double amount,
    required String paymentMethod,
    required String reference,
    required String description,
  }) async {
    try {
      final existingRows = await client
          .from('ledger_entries')
          .select('id, type, amount, reference_type, reference_number, description, date')
          .eq('customer_id', customerId)
          .timeout(const Duration(seconds: 15));

      final balancePaise = _sumLedgerBalancePaise(existingRows);
      final amountPaise = (amount * 100).round();

      for (final row in existingRows) {
        final refType = row['reference_type']?.toString() ?? '';
        final refNum = row['reference_number']?.toString().trim().toLowerCase() ?? '';
        if (refType == 'PAYMENT' && refNum == reference.toLowerCase()) {
          final rowAmt = (((row['amount'] as num?)?.toDouble() ?? 0.0) * 100).round();
          final rowDesc = row['description']?.toString();
          final rowDate = DateTime.tryParse(row['date']?.toString() ?? '')?.toLocal();
          final rowId = row['id']?.toString() ?? '';
          if (row['type'] == 'credit' &&
              rowAmt == amountPaise &&
              rowDesc == description &&
              rowId.isNotEmpty &&
              rowDate != null) {
            return SettlementReceipt(
              entryId: rowId,
              date: rowDate,
              newBalance: balancePaise / 100,
              replay: true,
            );
          }
          return const SettlementReceipt.failure('Conflicting payment reference.', rejected: true);
        }
      }

      if (amountPaise > balancePaise) {
        return const SettlementReceipt.failure('Payment exceeds outstanding balance.', rejected: true);
      }

      final res = await client.rpc('record_khata_settlement', params: {
        'p_customer_id': customerId,
        'p_amount': amount,
        'p_payment_method': paymentMethod,
        'p_reference_number': reference,
        'p_description': description,
        'p_staff_id': null,
      }).timeout(const Duration(seconds: 20));

      final fullParsed = _parseSettlementReceipt(
        res,
        customerId: customerId,
        amount: amount,
        reference: reference,
      );
      if (fullParsed != null) return fullParsed;

      if (res is Map &&
          res['success'] == true &&
          res['customer_id'] == customerId &&
          res['reference_number']?.toString().toLowerCase() == reference.toLowerCase() &&
          _sameMoney(res['amount_settled'], amount)) {
        final afterRows = await client
            .from('ledger_entries')
            .select('id, type, amount, reference_type, reference_number, date')
            .eq('customer_id', customerId)
            .timeout(const Duration(seconds: 15));
        final inserted = afterRows
            .where(
              (r) =>
                  r['reference_type']?.toString() == 'PAYMENT' &&
                  (r['reference_number']?.toString().trim().toLowerCase() ?? '') ==
                      reference.toLowerCase(),
            )
            .lastOrNull;
        final insertedId = inserted?['id']?.toString() ?? '';
        final insertedDate = DateTime.tryParse(inserted?['date']?.toString() ?? '')?.toLocal();
        final newBalance = _sumLedgerBalancePaise(afterRows) / 100;
        if (insertedId.isNotEmpty && insertedDate != null && newBalance.isFinite) {
          return SettlementReceipt(
            entryId: insertedId,
            date: insertedDate,
            newBalance: newBalance,
          );
        }
      }
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' || error.code == '42883') {
        return const SettlementReceipt.failure('Settlement service unavailable. Check migration 010.', rejected: true);
      }
      if (error.code == 'P0001') {
        return SettlementReceipt.failure(
          error.message.trim().isNotEmpty
              ? error.message
              : 'Payment rejected. Check the balance and reference.',
          rejected: true,
        );
      }
    } catch (error) {
      debugPrint('Legacy settlement fallback unavailable: ${error.runtimeType}');
    }
    return const SettlementReceipt.failure('Payment unconfirmed. Check history before retrying.');
  }

  /// Server-Enforced PIN Verification with 5-Attempt / 5-Minute Terminal Lockout
  static Future<({
    bool success,
    bool locked,
    String message,
    int? remainingAttempts,
    int? retryAfterSeconds,
    Map<String, dynamic>? staff,
  })> verifyStaffPin({
    required String pin,
    String terminalId = 'default_terminal',
  }) async {
    if (!isInitialized) {
      return (
        success: false,
        locked: false,
        message: 'Supabase offline - using local verification',
        remainingAttempts: null,
        retryAfterSeconds: null,
        staff: null,
      );
    }
    try {
      final res = await _client!.rpc('verify_staff_pin', params: {
        'p_terminal_id': terminalId,
        'p_pin': pin,
      });
      if (res is Map) {
        final success = res['success'] == true;
        final locked = res['locked'] == true;
        final message = res['message']?.toString() ?? (success ? 'Authentication successful' : 'Incorrect PIN');
        final attemptsRemaining = (res['attempts_remaining'] as num?)?.toInt();
        final retryAfter = (res['retry_after_seconds'] as num?)?.toInt();
        final staffData = res['staff'] is Map ? Map<String, dynamic>.from(res['staff'] as Map) : null;
        return (
          success: success,
          locked: locked,
          message: message,
          remainingAttempts: attemptsRemaining,
          retryAfterSeconds: retryAfter,
          staff: staffData,
        );
      }
      return (
        success: false,
        locked: false,
        message: 'Invalid response from server',
        remainingAttempts: null,
        retryAfterSeconds: null,
        staff: null,
      );
    } catch (e) {
      debugPrint('Error verifying staff PIN via Supabase RPC: $e');
      return (
        success: false,
        locked: false,
        message: 'Verification failed: $e',
        remainingAttempts: null,
        retryAfterSeconds: null,
        staff: null,
      );
    }
  }

  /// Void Invoice RPC (Restricted to Owner/Manager, reverses Khata credit if issued)
  static Future<({bool success, String message})> voidInvoice({
    required String invoiceNumber,
    required String reason,
  }) async {
    if (!isInitialized) return (success: false, message: 'Supabase offline');
    try {
      final res = await _client!.rpc('void_invoice_transaction', params: {
        'p_invoice_number': invoiceNumber,
        'p_reason': reason,
      });
      if (res is Map && res['success'] == true) {
        return (success: true, message: res['message']?.toString() ?? 'Invoice voided successfully');
      }
      return (success: false, message: 'Void RPC failed');
    } catch (e) {
      return (success: false, message: 'Void not confirmed. Refresh invoice history.');
    }
  }

  // --- 7. KITCHEN TICKETS & KDS (Cloud Sync) ---
  static Future<List<KitchenTicket>?> fetchKitchenTickets() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('kitchen_tickets')
          .select()
          .order('created_at', ascending: true);
      final List<KitchenTicket> tickets = [];
      for (final row in data) {
        final itemsList = (row['items'] as List<dynamic>?) ?? [];
        final items = itemsList.map((it) => OrderItem(
          id: it['id']?.toString() ?? 'item_${DateTime.now().microsecondsSinceEpoch}',
          menuItemId: it['menu_item_id']?.toString() ?? '',
          name: it['name']?.toString() ?? '',
          portion: it['paise_per_kg'] is num
              ? WeighedPortion.parse(it['weight_grams'].toString(), ((it['paise_per_kg'] as num) / 100).toStringAsFixed(2))
              : null,
          unitPrice: (it['unit_price'] as num?)?.toDouble() ?? 0.0,
          quantity: (it['quantity'] as num?)?.toInt() ?? 1,
          notes: it['notes']?.toString(),
        )).toList();

        KotState status = KotState.newTicket;
        final st = row['status']?.toString();
        if (st == 'preparing') status = KotState.preparing;
        if (st == 'ready') status = KotState.ready;
        if (st == 'served') status = KotState.served;

        tickets.add(KitchenTicket(
          id: row['id']?.toString() ?? '',
          kotNumber: row['kot_number']?.toString() ?? '',
          orderId: row['order_id']?.toString() ?? '',
          tableNumber: row['table_number']?.toString() ?? '',
          items: items,
          status: status,
          isRush: row['is_rush'] as bool? ?? false,
          timestamp: DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now(),
        ));
      }
      return tickets;
    } catch (e) {
      debugPrint('Error fetching kitchen tickets from Supabase: $e');
      return null;
    }
  }

  static Future<bool> saveKitchenTicket(KitchenTicket ticket) async {
    if (!isInitialized) return false;
    try {
      final itemsJson = ticket.items.map((it) => {
        'menu_item_id': it.menuItemId,
        'name': it.name,
        'unit_price': it.unitPrice,
        if (it.portion != null) ...{
          'weight_grams': it.portion!.grams,
          'paise_per_kg': it.portion!.paisePerKg,
        },
        'quantity': it.quantity,
        'notes': it.notes,
      }).toList();

      await _client!.from('kitchen_tickets').upsert({
        'id': ticket.id,
        'kot_number': ticket.kotNumber,
        'order_id': ticket.orderId,
        'table_number': ticket.tableNumber,
        'status': ticket.status.name,
        'is_rush': ticket.isRush,
        'items': itemsJson,
        'created_at': ticket.timestamp.toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('Error saving kitchen ticket to Supabase: $e');
      return false;
    }
  }

  static Future<bool> updateKitchenTicketStatus(String ticketId, KotState status) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('kitchen_tickets').update({
        'status': status.name,
      }).eq('id', ticketId);
      return true;
    } catch (e) {
      debugPrint('Error updating ticket status in Supabase: $e');
      return false;
    }
  }

  static Future<bool> updateKitchenTicketRush(String ticketId, bool isRush) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('kitchen_tickets').update({
        'is_rush': isRush,
      }).eq('id', ticketId);
      return true;
    } catch (e) {
      debugPrint('Error updating ticket rush in Supabase: $e');
      return false;
    }
  }

  static Future<bool> deleteKitchenTicket(String ticketId) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('kitchen_tickets').delete().eq('id', ticketId);
      return true;
    } catch (e) {
      debugPrint('Error deleting ticket in Supabase: $e');
      return false;
    }
  }

  // --- 8. STAFF PROFILES (Cloud Sync & Management) ---
  static Future<List<StaffMember>?> fetchStaffProfiles() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!.from('staff_profiles').select().order('staff_code');
      final List<StaffMember> list = [];
      for (final row in data) {
        StaffRole role = StaffRole.waiter;
        final roleStr = row['role']?.toString().toLowerCase();
        if (roleStr == 'owner') role = StaffRole.owner;
        if (roleStr == 'manager') role = StaffRole.manager;
        if (roleStr == 'cashier') role = StaffRole.cashier;
        if (roleStr == 'kitchen') role = StaffRole.kitchen;

        final payTypeStr = row['pay_type']?.toString().toLowerCase() ?? 'monthly';
        final payType = StaffPayType.values.firstWhere(
          (p) => p.name == payTypeStr,
          orElse: () => StaffPayType.monthly,
        );

        list.add(
          StaffMember(
            id: row['staff_code']?.toString() ?? row['id']?.toString() ?? '',
            name: row['full_name']?.toString() ?? 'Staff Member',
            role: role,
            pin: '',
            avatarIcon: row['avatar_icon']?.toString() ?? '👤',
            payType: payType,
            baseSalary: ((row['base_salary'] ?? 0) as num).toDouble(),
            overtimeHourlyRate: ((row['overtime_hourly_rate'] ?? 0) as num).toDouble(),
            phone: row['phone']?.toString() ?? '',
            isActive: (row['is_active'] ?? true) as bool,
            joinedAt: row['joined_at'] != null ? DateTime.tryParse(row['joined_at'].toString()) : null,
            hasTerminalAccess: (row['has_terminal_access'] ?? true) as bool,
            designation: row['designation']?.toString() ?? '',
            aadhaarNumber: row['aadhaar_number']?.toString() ?? '',
            residentialAddress: row['residential_address']?.toString() ?? '',
            emergencyContact: row['emergency_contact']?.toString() ?? '',
            notes: row['notes']?.toString() ?? '',
          ),
        );
      }
      return list;
    } catch (e) {
      debugPrint('Error fetching staff profiles from Supabase: $e');
      return null;
    }
  }

  static Future<bool> upsertStaffProfile(StaffMember staff) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_profiles').upsert({
        'id': staff.id,
        'full_name': staff.name,
        'role': staff.role.name,
        'avatar_icon': staff.avatarIcon,
        'phone': staff.phone,
        'is_active': staff.isActive,
        'pay_type': staff.payType.name,
        'base_salary': staff.baseSalary,
        'overtime_hourly_rate': staff.overtimeHourlyRate,
        'joined_at': staff.joinedAt?.toIso8601String(),
        'has_terminal_access': staff.hasTerminalAccess,
        'designation': staff.designation,
        'aadhaar_number': staff.aadhaarNumber,
        'residential_address': staff.residentialAddress,
        'emergency_contact': staff.emergencyContact,
        'notes': staff.notes,
        'updated_at': DateTime.now().toIso8601String(),
      });
      return true;
    } catch (e) {
      // Fallback if migration 016 / 013 columns are not yet applied on remote DB
      try {
        await _client!.from('staff_profiles').upsert({
          'id': staff.id,
          'full_name': staff.name,
          'role': staff.role.name,
          'avatar_icon': staff.avatarIcon,
          'phone': staff.phone,
          'is_active': staff.isActive,
          'pay_type': staff.payType.name,
          'base_salary': staff.baseSalary,
          'overtime_hourly_rate': staff.overtimeHourlyRate,
          'joined_at': staff.joinedAt?.toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        return true;
      } catch (_) {
        try {
          await _client!.from('staff_profiles').upsert({
            'id': staff.id,
            'full_name': staff.name,
            'role': staff.role.name,
            'avatar_icon': staff.avatarIcon,
            'is_active': staff.isActive,
            'updated_at': DateTime.now().toIso8601String(),
          });
          return true;
        } catch (inner) {
          debugPrint('Error saving staff profile to Supabase: $inner');
          return false;
        }
      }
    }
  }

  static Future<bool> deleteStaffProfile(String id) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_profiles').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleting staff profile from Supabase: $e');
      return false;
    }
  }

  // --- 8B. STAFF PAYROLL (ATTENDANCE, ADJUSTMENTS & MONTHLY RUNS) ---
  static Future<List<StaffAttendanceRecord>?> fetchStaffAttendance() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('staff_attendance')
          .select()
          .order('attendance_date', ascending: false);
      return [
        for (final row in data)
          StaffAttendanceRecord.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } catch (e) {
      debugPrint('Staff attendance table unavailable or fetch failed: $e');
      return null;
    }
  }

  static Future<bool> upsertStaffAttendance(StaffAttendanceRecord record) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_attendance').upsert({
        'id': record.id,
        'staff_id': record.staffId,
        'attendance_date': record.dateKey,
        'status': record.status.name,
        'shift_name': record.shiftName,
        'hours_worked': record.hoursWorked,
        'overtime_hours': record.overtimeHours,
        'notes': record.notes,
        'marked_by': record.markedBy,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'staff_id,attendance_date');
      return true;
    } catch (e) {
      debugPrint('Error saving staff attendance to Supabase: $e');
      return false;
    }
  }

  static Future<bool> deleteStaffAttendance(String id) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_attendance').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleting staff attendance in Supabase: $e');
      return false;
    }
  }

  static Future<List<StaffAdjustment>?> fetchStaffAdjustments() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('staff_adjustments')
          .select()
          .order('adjustment_date', ascending: false);
      return [
        for (final row in data)
          StaffAdjustment.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } catch (e) {
      debugPrint('Staff adjustments table unavailable or fetch failed: $e');
      return null;
    }
  }

  static Future<bool> upsertStaffAdjustment(StaffAdjustment adj) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_adjustments').upsert({
        'id': adj.id,
        'staff_id': adj.staffId,
        'adjustment_type': adj.type.name,
        'amount': adj.amount,
        'adjustment_date': adj.date.toIso8601String(),
        'reason': adj.reason,
        'payment_mode': adj.paymentMode.name,
        'is_settled': adj.isSettled,
        'settled_in_payroll_id': adj.settledInPayrollId,
        'updated_at': DateTime.now().toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('Error saving staff adjustment to Supabase: $e');
      return false;
    }
  }

  static Future<bool> deleteStaffAdjustment(String id) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_adjustments').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleting staff adjustment in Supabase: $e');
      return false;
    }
  }

  static Future<List<StaffPayrollEntry>?> fetchPayrollRuns() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('staff_payroll_runs')
          .select()
          .order('period_month', ascending: false);
      return [
        for (final row in data)
          StaffPayrollEntry.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } catch (e) {
      debugPrint('Staff payroll runs table unavailable or fetch failed: $e');
      return null;
    }
  }

  static Future<bool> upsertPayrollRun(StaffPayrollEntry entry) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('staff_payroll_runs').upsert({
        'id': entry.id,
        'staff_id': entry.staffId,
        'staff_name': entry.staffName,
        'staff_role': entry.staffRole.name,
        'period_month': entry.periodMonth,
        'pay_type': entry.payType.name,
        'base_salary': entry.baseSalary,
        'total_days_in_period': entry.totalDaysInPeriod,
        'present_days': entry.presentDays,
        'half_days': entry.halfDays,
        'absent_days': entry.absentDays,
        'paid_leave_days': entry.paidLeaveDays,
        'week_off_days': entry.weekOffDays,
        'unmarked_days': entry.unmarkedDays,
        'total_hours_worked': entry.totalHoursWorked,
        'overtime_hours': entry.overtimeHours,
        'earned_base_pay': entry.earnedBasePay,
        'overtime_pay': entry.overtimePay,
        'bonus_amount': entry.bonusAmount,
        'gross_pay': entry.grossPay,
        'advance_recovery': entry.advanceRecovery,
        'deduction_amount': entry.deductionAmount,
        'net_pay': entry.netPay,
        'carry_forward_advance': entry.carryForwardAdvance,
        'status': entry.status.name,
        'payment_mode': entry.paymentMode.name,
        'paid_at': entry.paidAt?.toIso8601String(),
        'paid_by': entry.paidBy,
        'transaction_ref': entry.transactionRef,
        'notes': entry.notes,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'staff_id,period_month');
      return true;
    } catch (e) {
      debugPrint('Error saving payroll run to Supabase: $e');
      return false;
    }
  }

  // --- 9. REALTIME BROADCAST & MULTI-DEVICE SYNC ---
  static RealtimeChannel? _realtimeChannel;

  static void subscribeToRealtimeChanges(void Function() onDataChanged) {
    if (!isInitialized) return;
    try {
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = _client!
          .channel('mehta_restaurant_live_sync')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            callback: (payload) {
              debugPrint('Supabase Realtime event: ${payload.eventType} on ${payload.table}');
              onDataChanged();
            },
          )
          .subscribe();
      debugPrint('Subscribed to Supabase Realtime changes.');
    } catch (e) {
      debugPrint('Error subscribing to Realtime: $e');
    }
  }

  static void unsubscribeRealtime() {
    try {
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = null;
    } catch (_) {}
  }

  // --- 10. AI AUDIT LOGS & BATCH OPERATIONS ---
  static Future<bool> recordAiAuditLog(AiAuditLogEntry entry) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('ai_audit_logs').insert({
        'id': entry.id,
        'staff_id': entry.staffId,
        'staff_name': entry.staffName,
        'staff_role': entry.staffRole.name,
        'tool_name': entry.toolName,
        'arguments': entry.arguments,
        'success': entry.success,
        'error_message': entry.errorMessage,
        'user_prompt': entry.userPrompt,
        'created_at': entry.timestamp.toIso8601String(),
      });
      return true;
    } catch (e) {
      debugPrint('Error recording AI audit log: $e');
      return false;
    }
  }

  static Future<Map<String, dynamic>> importMenuItemsBatch({
    required List<Map<String, dynamic>> items,
    String mode = 'upsert',
    String? staffId,
  }) async {
    if (!isInitialized) {
      return {'success': false, 'message': 'Supabase not initialized'};
    }
    try {
      final res = await _client!.rpc('import_menu_items_batch', params: {
        'p_items': items,
        'p_mode': mode,
        'p_staff_id': staffId,
      });
      if (res is Map<String, dynamic>) {
        return res;
      }
      return {'success': true, 'data': res};
    } catch (e) {
      debugPrint('Error calling import_menu_items_batch RPC: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  // --- 11. OWNER ROLE PERMISSIONS & WAITER CALL BELLS ---
  static Future<RolePermissionsConfig?> fetchRolePermissions() async {
    if (!isInitialized) return null;
    try {
      final row = await _client!
          .from('restaurant_settings')
          .select('role_permissions')
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final raw = row?['role_permissions'];
      if (raw is Map && raw.isNotEmpty) {
        return RolePermissionsConfig.fromJson(Map<String, dynamic>.from(raw));
      }
      return null;
    } catch (e) {
      debugPrint('Role permissions column unavailable or fetch failed: $e');
      return null;
    }
  }

  static Future<bool> saveRolePermissions(RolePermissionsConfig config) async {
    if (!isInitialized) return false;
    try {
      final existing = await _client!
          .from('restaurant_settings')
          .select('id')
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final payload = {
        'role_permissions': config.toJson(),
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (existing != null && existing['id'] != null) {
        await _client!.from('restaurant_settings').update(payload).eq('id', existing['id']);
      } else {
        await _client!.from('restaurant_settings').insert(payload);
      }
      return true;
    } catch (e) {
      debugPrint('Error saving role permissions to Supabase: $e');
      return false;
    }
  }

  static Future<List<WaiterCall>?> fetchWaiterCalls() async {
    if (!isInitialized) return null;
    try {
      final data = await _client!
          .from('waiter_calls')
          .select()
          .order('created_at', ascending: false)
          .limit(40);
      return [
        for (final row in data)
          WaiterCall.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } catch (e) {
      debugPrint('Waiter calls table unavailable or fetch failed: $e');
      return null;
    }
  }

  static Future<bool> upsertWaiterCall(WaiterCall call) async {
    if (!isInitialized) return false;
    try {
      await _client!.from('waiter_calls').upsert(call.toJson());
      return true;
    } catch (e) {
      debugPrint('Error saving waiter call to Supabase: $e');
      return false;
    }
  }
}

