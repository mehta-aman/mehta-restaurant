import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme.dart';
import '../../core/workspace_header.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../../services/supabase_service.dart';
import '../staff/staff_switch_dialog.dart';
import 'manage_collections_dialog.dart';

class MenuManagementScreen extends ConsumerStatefulWidget {
  const MenuManagementScreen({super.key});

  @override
  ConsumerState<MenuManagementScreen> createState() => _MenuManagementScreenState();
}

class _MenuManagementScreenState extends ConsumerState<MenuManagementScreen> {
  String _selectedCategory = 'All';
  String? _selectedCollectionId;
  String _availability = 'All items';
  String _sort = 'Default';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final _uuid = const Uuid();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _requireMenuEditAccess(BuildContext context, StaffMember currentStaff, String actionLabel) {
    final canEdit = ref
        .read(rolePermissionsProvider)
        .isCapabilityAllowed(currentStaff.role, StaffCapability.editMenu);
    if (canEdit) return true;
    showDialog(context: context, builder: (_) => const StaffSwitchDialog());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('🔒 Manager PIN required to $actionLabel! Current: ${currentStaff.displayTitle}'),
        backgroundColor: Colors.orange.shade800,
      ),
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogItemsProvider);
    final collections = ref.watch(menuCollectionsProvider);
    final currentStaff = ref.watch(currentStaffProvider);
    final canEditMenu = ref
        .watch(rolePermissionsProvider)
        .isCapabilityAllowed(currentStaff.role, StaffCapability.editMenu);
    final allMenu = canEditMenu ? catalog : catalog.where((i) => i.category.isNotEmpty).toList();
    final settings = ref.watch(settingsProvider);
    final isStockTracking = settings.inventoryTrackingEnabled;

    final lowStockItems = isStockTracking
        ? allMenu.where((i) => i.isStockTracked && (i.isLowStock || i.isOutOfStock)).toList()
        : <MenuItem>[];
    final orderedCollections = collections.map((c) => c.name);
    final missing = allMenu.where((item) => item.category.isEmpty).length;
    final hiddenLower = {
      for (final c in collections)
        if (!c.isActive) c.name.trim().toLowerCase(),
    };
    final categories = [
      'All',
      if (isStockTracking && lowStockItems.isNotEmpty) '⚠️ Low Stock (${lowStockItems.length})',
      if (missing > 0) 'Unassigned ($missing)',
      ...orderedCollections,
    ];
    final selected = collections.where((c) => c.id == _selectedCollectionId).firstOrNull;
    final activeSelectedCategory =
        selected?.name ??
        (_selectedCollectionId == null && categories.contains(_selectedCategory) ? _selectedCategory : 'All');

    final filteredMenu = allMenu.where((item) {
      bool matchesCategory;
      if (activeSelectedCategory == 'All') {
        matchesCategory = true;
      } else if (selected == null && activeSelectedCategory == 'Unassigned ($missing)') {
        matchesCategory = item.category.isEmpty;
      } else if (activeSelectedCategory.startsWith('⚠️ Low Stock')) {
        matchesCategory = isStockTracking && item.isStockTracked && (item.isLowStock || item.isOutOfStock);
      } else {
        matchesCategory = item.category.trim().toLowerCase() == activeSelectedCategory.toLowerCase();
      }
      final matchesSearch =
          item.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          item.sku.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory &&
          matchesSearch &&
          (_availability == 'All items' || item.isAvailable == (_availability == 'Available'));
    }).toList();
    if (_sort == 'Name') filteredMenu.sort((a, b) => a.name.compareTo(b.name));
    if (_sort == 'Price') filteredMenu.sort((a, b) => a.price.compareTo(b.price));
    final available = allMenu.where((i) => i.isAvailable).length;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? AppColors.darkCard : Colors.white;
    final border = dark ? AppColors.darkBorder : AppColors.border;
    void collectionsDialog() {
      if (!_requireMenuEditAccess(context, currentStaff, 'manage collections')) return;
      showDialog(context: context, builder: (_) => const ManageCollectionsDialog());
    }

    void add() {
      if (_requireMenuEditAccess(context, currentStaff, 'add dishes')) _showAddEditItemDialog(context);
    }

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 680;
            final table = box.maxWidth >= 850 && MediaQuery.textScalerOf(context).scale(14) <= 17;
            final inset = compact ? 12.0 : 24.0;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: WorkspaceHeader(
                    compact ? 'Menu' : 'Menu Management',
                    subtitle:
                        '${allMenu.length} items  ·  $available available  ·  ${allMenu.length - available} sold out',
                    actions: [
                      if (compact)
                        IconButton(
                          tooltip: 'Manage Collections',
                          onPressed: collectionsDialog,
                          icon: const Icon(Icons.collections_bookmark_outlined),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: collectionsDialog,
                          icon: const Icon(Icons.collections_bookmark_outlined, size: 18),
                          label: const Text('Collections', style: WorkspaceHeader.actionStyle),
                        ),
                      const SizedBox(width: 8),
                      if (compact)
                        IconButton.filled(
                          tooltip: 'Add Menu Item',
                          onPressed: add,
                          icon: const Icon(Icons.add),
                        )
                      else
                        FilledButton.icon(
                          onPressed: add,
                          icon: const Icon(Icons.add),
                          label: const Text('Add Menu Item', style: WorkspaceHeader.actionStyle),
                        ),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 4, inset, 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: compact ? double.infinity : 340,
                              child: TextField(
                                controller: _searchController,
                                onChanged: (v) => setState(() => _searchQuery = v),
                                decoration: InputDecoration(
                                  hintText: 'Search by name or SKU',
                                  prefixIcon: const Icon(Icons.search),
                                  filled: true,
                                  fillColor: surface,
                                  isDense: true,
                                  suffixIcon: _searchQuery.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: 'Clear search',
                                          icon: const Icon(Icons.close),
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                        ),
                                ),
                              ),
                            ),
                            DropdownButton<String>(
                              value: _availability,
                              items: [
                                for (final v in ['All items', 'Available', 'Sold out'])
                                  DropdownMenuItem(
                                    value: v,
                                    child: Text(v, style: const TextStyle(fontSize: 13)),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _availability = v!),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Sort items',
                              initialValue: _sort,
                              onSelected: (v) => setState(() => _sort = v),
                              itemBuilder: (_) => [
                                for (final v in ['Default', 'Name', 'Price'])
                                  PopupMenuItem(value: v, child: Text(v)),
                              ],
                              icon: const Icon(Icons.sort),
                            ),
                            Tooltip(
                              message: 'When off, billing ignores inventory quantities. Manual availability still applies.',
                              child: Text(
                                'Stock tracking · ${isStockTracking ? "On" : "Off"}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            if (!isStockTracking)
                              TextButton(
                                onPressed: () =>
                                    ref.read(settingsProvider.notifier).toggleInventoryTracking(true),
                                child: const Text('Turn ON'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (compact)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final cat in categories)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(hiddenLower.contains(cat.toLowerCase()) ? '$cat (Hidden)' : cat),
                                      selected: cat == activeSelectedCategory,
                                      showCheckmark: false,
                                      selectedColor: AppColors.navActiveBg,
                                      labelStyle: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: cat == activeSelectedCategory ? FontWeight.w700 : FontWeight.w500,
                                        color: cat == activeSelectedCategory ? Colors.white : null,
                                      ),
                                      onSelected: (_) => setState(() {
                                        _selectedCategory = cat;
                                        _selectedCollectionId = collections
                                            .where((c) => c.name == cat)
                                            .firstOrNull
                                            ?.id;
                                      }),
                                    ),
                                  ),
                                if (selected != null && canEditMenu)
                                  ActionChip(
                                    avatar: const Icon(Icons.drive_file_move_outlined, size: 17),
                                    label: const Text('Move items here'),
                                    onPressed: () => showCollectionItems(context, selected),
                                  ),
                              ],
                            ),
                          )
                        else
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final cat in categories)
                                ChoiceChip(
                                  label: Text(hiddenLower.contains(cat.toLowerCase()) ? '$cat (Hidden)' : cat),
                                  selected: cat == activeSelectedCategory,
                                  showCheckmark: false,
                                  selectedColor: AppColors.navActiveBg,
                                  labelStyle: TextStyle(
                                    fontSize: 13,
                                    color: cat == activeSelectedCategory ? Colors.white : null,
                                  ),
                                  onSelected: (_) => setState(() {
                                    _selectedCategory = cat;
                                    _selectedCollectionId = collections
                                        .where((c) => c.name == cat)
                                        .firstOrNull
                                        ?.id;
                                  }),
                                ),
                              if (selected != null && canEditMenu)
                                ActionChip(
                                  avatar: const Icon(Icons.drive_file_move_outlined, size: 18),
                                  label: const Text('Move items here'),
                                  onPressed: () => showCollectionItems(context, selected),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 4, inset, 100),
                  sliver: !table
                      ? SliverList.separated(
                          itemCount: filteredMenu.isEmpty ? 1 : filteredMenu.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            if (filteredMenu.isEmpty) {
                              return Container(
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: border),
                                ),
                                padding: const EdgeInsets.all(28),
                                child: const Text('No menu items match your search.'),
                              );
                            }
                            return _buildMobileMenuCard(
                              context,
                              filteredMenu[index],
                              isStockTracking,
                              currentStaff,
                              surface: surface,
                              border: border,
                              isDark: dark,
                            );
                          },
                        )
                      : DecoratedSliver(
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: border),
                          ),
                          sliver: SliverList.separated(
                            itemCount: filteredMenu.isEmpty ? 1 : filteredMenu.length + 1,
                            separatorBuilder: (_, _) => Divider(height: 1, color: border),
                            itemBuilder: (context, index) {
                              if (filteredMenu.isEmpty) {
                                return const Padding(
                                  padding: EdgeInsets.all(28),
                                  child: Text('No menu items match your search.'),
                                );
                              }
                              if (index == 0) {
                                return Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: DefaultTextStyle.merge(
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                    child: const Row(
                                      children: [
                                        Expanded(flex: 3, child: Text('Item')),
                                        Expanded(flex: 2, child: Text('Category')),
                                        SizedBox(width: 100, child: Text('Price', textAlign: TextAlign.end)),
                                        SizedBox(width: 184, child: Center(child: Text('Availability'))),
                                        SizedBox(width: 112, child: Center(child: Text('Actions'))),
                                      ],
                                    ),
                                  ),
                                );
                              }
                              return _item(
                                context,
                                filteredMenu[index - 1],
                                true,
                                isStockTracking,
                                currentStaff,
                              );
                            },
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _item(BuildContext context, MenuItem item, bool table, bool tracking, StaffMember staff) {
    final tracked = tracking && item.isStockTracked;
    final color = item.isVeg ? Colors.green : Colors.brown;
    void edit() {
      if (_requireMenuEditAccess(context, staff, 'edit prices')) {
        _showAddEditItemDialog(context, existingItem: item);
      }
    }

    final identity = Row(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            border: Border.all(color: color),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(Icons.circle, size: 8, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(
                [
                  item.sku,
                  if (!table) item.category.isEmpty ? 'Unassigned' : item.category,
                  if (item.isPackaged) 'MRP packaged',
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              if (tracked)
                TextButton(
                  onPressed: () {
                    ref.read(menuProvider.notifier).restockItem(item.id, 10);
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('+10 units restocked for ${item.name}!')));
                  },
                  child: Text(
                    '${item.isOutOfStock
                        ? "Out of stock"
                        : item.isLowStock
                        ? "Low stock"
                        : "Stock"} · ${item.stockQuantity}   +10 Restock',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final price = Text(
      item.priceLabel,
      textAlign: TextAlign.end,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );
    final controls = [
      Text(
        item.isAvailable ? 'Available' : 'Sold out',
        style: TextStyle(
          fontSize: 12,
          color: item.isAvailable ? AppColors.statusAvailable : Theme.of(context).colorScheme.error,
        ),
      ),
      Semantics(
        label: 'Availability for ${item.name}',
        child: Switch(
          value: item.isAvailable,
          activeTrackColor: AppColors.income,
          onChanged: (_) => ref.read(menuProvider.notifier).toggleAvailability(item.id),
        ),
      ),
      IconButton(tooltip: 'Edit Item', icon: const Icon(Icons.edit_outlined, size: 19), onPressed: edit),
      PopupMenuButton<String>(
        tooltip: 'Item actions',
        onSelected: (action) {
          if (action == 'rename') {
            if (_requireMenuEditAccess(context, staff, 'rename dishes')) {
              _showQuickRenameDialog(context, item);
            }
          } else if (action == 'delete') {
            if (_requireMenuEditAccess(context, staff, 'delete items')) _confirmDeleteItem(context, item);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'rename', child: Text('Rename Item Name')),
          PopupMenuItem(value: 'delete', child: Text('Delete Item', style: TextStyle(color: AppColors.expense))),
        ],
      ),
    ];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: edit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: table
              ? Row(
                  children: [
                    Expanded(flex: 3, child: identity),
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.category.isEmpty ? 'Unassigned' : item.category,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    SizedBox(
                      width: 100,
                      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: price),
                    ),
                    SizedBox(
                      width: 184,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(child: controls.first),
                          controls[1],
                        ],
                      ),
                    ),
                    ...controls.skip(2),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    identity,
                    Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [price, ...controls],
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildMobileMenuCard(
    BuildContext context,
    MenuItem item,
    bool tracking,
    StaffMember staff, {
    required Color surface,
    required Color border,
    required bool isDark,
  }) {
    final tracked = tracking && item.isStockTracked;
    final vegColor = item.isVeg ? AppColors.income : const Color(0xFF8D4925);
    final accent = isDark ? AppColors.gold : AppColors.maroon;
    final isUnassigned = item.category.isEmpty;

    void editFull() {
      if (_requireMenuEditAccess(context, staff, 'edit prices')) {
        _showAddEditItemDialog(context, existingItem: item);
      }
    }

    void renameOnly() {
      if (_requireMenuEditAccess(context, staff, 'rename dishes')) {
        _showQuickRenameDialog(context, item);
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: editFull,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Veg mark + Item Name + Price Pill
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          border: Border.all(color: vegColor, width: 1.3),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(Icons.circle, size: 7, color: vegColor),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.name,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: isDark ? AppColors.parchment : AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.16 : 0.09),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: accent.withValues(alpha: 0.25)),
                      ),
                      child: Text(
                        item.priceLabel,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Metadata Chips: Collection, SKU, Packaging/Weight, Stock
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isUnassigned
                            ? Colors.orange.withValues(alpha: 0.15)
                            : (isDark ? AppColors.nightElevated : AppColors.surfaceSecondary),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isUnassigned
                              ? Colors.orange.withValues(alpha: 0.45)
                              : (isDark ? AppColors.darkBorder : AppColors.sand),
                        ),
                      ),
                      child: Text(
                        isUnassigned ? 'Unassigned' : item.category,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isUnassigned
                              ? Colors.orange.shade700
                              : (isDark ? AppColors.parchmentSecondary : AppColors.textSecondary),
                        ),
                      ),
                    ),
                    if (item.sku.trim().isNotEmpty)
                      Text(
                        item.sku,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                        ),
                      ),
                    if (item.soldByWeight)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.bronzeGold.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'By Weight',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppColors.gold : AppColors.bronzeGold,
                          ),
                        ),
                      ),
                    if (item.isPackaged)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.paymentCard.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'MRP',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.paymentCard),
                        ),
                      ),
                    if (tracked)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          ref.read(menuProvider.notifier).restockItem(item.id, 10);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('+10 units restocked for ${item.name}!')),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (item.isOutOfStock || item.isLowStock ? AppColors.expense : AppColors.income)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${item.isOutOfStock ? "Out" : item.isLowStock ? "Low" : "Stock"}: ${item.stockQuantity} · +10',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: item.isOutOfStock || item.isLowStock ? AppColors.expense : AppColors.income,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: border),
                const SizedBox(height: 4),

                // Card Footer: Availability Switch + Rename / Edit / Delete Actions
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: item.isAvailable
                                  ? AppColors.statusAvailable
                                  : Theme.of(context).colorScheme.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              item.isAvailable ? 'Available' : 'Sold out',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: item.isAvailable
                                    ? AppColors.statusAvailable
                                    : Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Transform.scale(
                            scale: 0.82,
                            child: Semantics(
                              label: 'Availability for ${item.name}',
                              child: Switch(
                                value: item.isAvailable,
                                activeTrackColor: AppColors.income,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                onChanged: (_) => ref.read(menuProvider.notifier).toggleAvailability(item.id),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Rename Item Name',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: const Icon(Icons.drive_file_rename_outline, size: 18),
                      onPressed: renameOnly,
                    ),
                    IconButton(
                      tooltip: 'Edit Item',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: editFull,
                    ),
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: PopupMenuButton<String>(
                        tooltip: 'Item actions',
                        padding: EdgeInsets.zero,
                        iconSize: 19,
                        onSelected: (action) {
                          if (action == 'delete' && _requireMenuEditAccess(context, staff, 'delete items')) {
                            _confirmDeleteItem(context, item);
                          } else if (action == 'rename') {
                            renameOnly();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'rename', child: Text('Rename Item Name')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete Item', style: TextStyle(color: AppColors.expense)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showQuickRenameDialog(BuildContext context, MenuItem item) {
    final nameController = TextEditingController(text: item.name);
    String? errorText;
    bool saving = false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> saveRename() async {
            final trimmed = nameController.text.trim();
            if (trimmed.isEmpty) {
              setDialogState(() => errorText = 'Item name cannot be empty.');
              return;
            }
            if (trimmed == item.name) {
              Navigator.of(ctx).pop();
              return;
            }
            setDialogState(() {
              saving = true;
              errorText = null;
            });
            final ok = await ref.read(menuProvider.notifier).updateItem(item.copyWith(name: trimmed));
            if (!ctx.mounted) return;
            if (!ok) {
              setDialogState(() {
                saving = false;
                errorText = SupabaseService.lastMenuError ?? 'Could not rename item. Check connection and try again.';
              });
              return;
            }
            Navigator.of(ctx).pop();
            if (mounted) {
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(content: Text('Renamed to "$trimmed"')),
              );
            }
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Rename Menu Item'),
            content: SizedBox(
              width: 380,
              child: TextField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                onSubmitted: (_) => saveRename(),
                decoration: InputDecoration(
                  labelText: 'Item / Dish Name',
                  border: const OutlineInputBorder(),
                  errorText: errorText,
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
              FilledButton(
                onPressed: saving ? null : saveRename,
                child: Text(saving ? 'Saving...' : 'Save Name'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAddEditItemDialog(BuildContext context, {MenuItem? existingItem}) {
    final isEditing = existingItem != null;
    final collections = ref.read(menuCollectionsProvider);
    String? category = existingItem == null ? collections.firstOrNull?.name : existingItem.category;

    final nameController = TextEditingController(text: existingItem?.name ?? '');
    final skuController = TextEditingController(
      text: existingItem?.sku ?? 'ITM-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
    );
    final priceController = TextEditingController(
      text: existingItem != null ? existingItem.price.toStringAsFixed(2) : '',
    );
    final stockController = TextEditingController(
      text: existingItem != null && existingItem.stockQuantity >= 0
          ? existingItem.stockQuantity.toString()
          : '25',
    );
    final thresholdController = TextEditingController(
      text: existingItem?.lowStockThreshold != null ? existingItem!.lowStockThreshold.toString() : '5',
    );
    bool isPackaged = existingItem?.isPackaged ?? false;
    bool weighted = existingItem?.soldByWeight ?? false;
    bool saving = false;
    String? saveError;
    bool isVeg = existingItem?.isVeg ?? true;

    showDialog(
      context: context,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Consumer(
              builder: (context, dialogRef, _) {
                final existingCategories = dialogRef
                    .watch(menuCollectionsProvider)
                    .map((c) => c.name)
                    .toList();
                final itemDeleted =
                    existingItem != null &&
                    !dialogRef.watch(menuProvider).any((m) => m.id == existingItem.id);
                if (itemDeleted) {
                  return AlertDialog(
                    content: const Text('This item was removed.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                    ],
                  );
                }
                return AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                  title: Text(isEditing ? 'Edit Menu Item' : 'Add New Menu Item'),
                  content: Container(
                    constraints: const BoxConstraints(maxWidth: 480),
                    width: MediaQuery.of(context).size.width,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: nameController,
                            decoration: const InputDecoration(
                              labelText: 'Item / Dish Name',
                              hintText: 'e.g. Shahi Paneer, Bikaji Bhujia 400g',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: skuController,
                                  decoration: const InputDecoration(
                                    labelText: 'SKU / Item Code',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: priceController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: InputDecoration(
                                    labelText: weighted ? '₹ per kg' : 'Price (₹)',
                                    prefixText: '₹ ',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey((category, existingCategories.contains(category))),
                                  isExpanded: true,
                                  initialValue: existingCategories.contains(category) ? category : null,
                                  hint: const Text('Select a collection'),
                                  decoration: InputDecoration(
                                    labelText: 'Collection / Category',
                                    helperText: isEditing && !existingCategories.contains(category)
                                        ? 'Unassigned — choose or create a collection to restore this item to POS.'
                                        : null,
                                    helperMaxLines: 2,
                                    border: const OutlineInputBorder(),
                                  ),
                                  items: existingCategories
                                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setDialogState(() {
                                        category = val;
                                        saveError = null;
                                      });
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 54,
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                                  label: const Text('New'),
                                  onPressed: () async {
                                    final createdName = await showDialog<String>(
                                      context: context,
                                      builder: (_) => const CollectionNamePromptDialog(
                                        title: 'New Menu Collection',
                                        confirmLabel: 'Create',
                                      ),
                                    );
                                    if (createdName == null) return;
                                    final res = await ref
                                        .read(menuCollectionsProvider.notifier)
                                        .addCollection(createdName);
                                    if (!context.mounted) return;
                                    final latestNames = dialogRef
                                        .read(menuCollectionsProvider)
                                        .map((c) => c.name)
                                        .toList();
                                    final existingMatch = latestNames
                                        .where((c) => c.toLowerCase() == createdName.trim().toLowerCase())
                                        .firstOrNull;
                                    if (!res.success && existingMatch == null) {
                                      setDialogState(() {
                                        saveError = res.message ?? 'Could not add collection';
                                      });
                                      return;
                                    }
                                    setDialogState(() {
                                      saveError = null;
                                      category = existingMatch ?? createdName.trim();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SwitchListTile(
                            title: const Text('Sell by weight'),
                            subtitle: Text(
                              weighted
                                  ? 'Set the rate per kg. Enter g or kg when ordering. Stock is managed manually.'
                                  : 'For loose sweets, namkeen and other weighed products',
                            ),
                            contentPadding: EdgeInsets.zero,
                            value: weighted,
                            onChanged: (val) => setDialogState(() {
                              weighted = val;
                              if (val) isPackaged = false;
                              saveError = null;
                            }),
                          ),
                          if (!weighted)
                            SwitchListTile(
                              title: const Text('Packaged / MRP Product?'),
                              subtitle: const Text('Enable for Bikaji snacks, biscuits, cold drinks'),
                              value: isPackaged,
                              contentPadding: EdgeInsets.zero,
                              onChanged: (val) => setDialogState(() => isPackaged = val),
                            ),
                          if (isPackaged) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: stockController,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Stock Units on Shelf',
                                      hintText: 'e.g. 24',
                                      prefixIcon: Icon(Icons.inventory_2_outlined, size: 18),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextField(
                                    controller: thresholdController,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Low Stock Alert At',
                                      hintText: 'e.g. 5',
                                      prefixIcon: Icon(Icons.warning_amber_outlined, size: 18),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          SwitchListTile(
                            title: const Text('Pure Vegetarian?'),
                            value: isVeg,
                            contentPadding: EdgeInsets.zero,
                            onChanged: (val) => setDialogState(() => isVeg = val),
                          ),
                          if (saveError != null) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: Text(
                                saveError!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final name = nameController.text.trim();
                              final price = double.tryParse(priceController.text) ?? 0.0;
                              final sku = skuController.text.trim();
                              final stockQty = isPackaged ? (int.tryParse(stockController.text) ?? 20) : -1;
                              final threshold = isPackaged
                                  ? (int.tryParse(thresholdController.text) ?? 5)
                                  : 5;

                              if (name.isEmpty ||
                                  !price.isFinite ||
                                  price <= 0 ||
                                  price >= 100000000 ||
                                  (weighted && WeighedPortion.parse('1000', priceController.text) == null)) {
                                setDialogState(
                                  () => saveError =
                                      'Enter a name and a positive price with up to two decimal places.',
                                );
                                return;
                              }
                              if (!existingCategories.contains(category)) {
                                setDialogState(() => saveError = 'Select or create a collection.');
                                return;
                              }
                              final item = MenuItem(
                                id: existingItem?.id ?? _uuid.v4(),
                                name: name,
                                sku: sku,
                                price: price,
                                category: category!,
                                soldByWeight: weighted,
                                isPackaged: isPackaged,
                                isVeg: isVeg,
                                isAvailable: isPackaged ? stockQty > 0 : existingItem?.isAvailable ?? true,
                                stockQuantity: stockQty,
                                lowStockThreshold: threshold,
                                description: existingItem?.description,
                                imageUrl: existingItem?.imageUrl,
                              );
                              final menu = ref.read(menuProvider.notifier);
                              setDialogState(() {
                                saving = true;
                                saveError = null;
                              });
                              final ok = isEditing ? await menu.updateItem(item) : await menu.addItem(item);
                              if (!context.mounted) return;
                              if (!ok) {
                                setDialogState(() {
                                  saving = false;
                                  saveError = weighted || existingItem?.soldByWeight == true
                                      ? 'Could not save pricing. Check the connection and Supabase migration 012.'
                                      : (SupabaseService.lastMenuError ??
                                            'Could not save. Check your connection and collection, then retry.');
                                });
                                return;
                              }
                              Navigator.of(context).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(isEditing ? '$name updated!' : '$name added to menu!'),
                                ),
                              );
                            },
                      child: Text(isEditing ? 'Save Changes' : 'Add Item'),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  void _confirmDeleteItem(BuildContext context, MenuItem item) {
    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: Text('Delete "${item.name}"?'),
          content: Text('Are you sure you want to remove this item from Mehta Restaurant menu?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                final result = ref.read(menuProvider.notifier).deleteItem(item.id);
                Navigator.of(context).pop();
                final ok = await result;
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok ? '${item.name} removed from menu' : 'Could not delete ${item.name}. Please retry.',
                    ),
                  ),
                );
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }
}
