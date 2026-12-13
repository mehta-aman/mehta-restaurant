import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_typography.dart';
import '../../core/brand_logo.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../../services/supabase_service.dart';

class DigitalMenuScreen extends ConsumerStatefulWidget {
  final String? tableNumber;

  const DigitalMenuScreen({super.key, this.tableNumber});

  @override
  ConsumerState<DigitalMenuScreen> createState() => _DigitalMenuScreenState();
}

class _DigitalMenuScreenState extends ConsumerState<DigitalMenuScreen> {
  String _selectedCategory = 'All';
  String _searchQuery = '';
  bool _vegOnly = false;
  late String? _activeTableNumber;
  final TextEditingController _searchController = TextEditingController();
  Timer? _waiterPollTimer;

  @override
  void initState() {
    super.initState();
    _activeTableNumber = widget.tableNumber;
    Future.microtask(() {
      if (!mounted) return;
      ref.read(settingsProvider.notifier).syncWithCloud();
      ref.read(tablesProvider.notifier).syncWithCloud();
      ref.read(menuProvider.notifier).syncWithCloud();
      ref.read(menuCollectionsProvider.notifier).syncWithCloud();
      ref.read(waiterCallsProvider.notifier).syncWithCloud();
    });
    _waiterPollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && SupabaseService.isInitialized) {
        ref.read(waiterCallsProvider.notifier).syncWithCloud();
      }
    });
  }

  @override
  void dispose() {
    _waiterPollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _showTablePicker(List<RestaurantTable> tables) {
    final enabledTables = tables.where((t) => t.isEnabled).toList();
    if (enabledTables.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final accent = isDark ? AppColors.gold : AppColors.maroon;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Select Your Table',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Switch table view for personalized waiter call & dining info',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All Tables / General'),
                          selected: _activeTableNumber == null,
                          onSelected: (_) {
                            setState(() => _activeTableNumber = null);
                            Navigator.pop(ctx);
                          },
                        ),
                        for (final t in enabledTables)
                          ChoiceChip(
                            label: Text(
                              t.name.isNotEmpty && t.name != t.tableNumber
                                  ? '${t.tableNumber} • ${t.name}'
                                  : '${t.tableNumber} (${t.section})',
                            ),
                            selected: _activeTableNumber == t.tableNumber,
                            selectedColor: accent.withValues(alpha: 0.16),
                            onSelected: (_) {
                              setState(() => _activeTableNumber = t.tableNumber);
                              Navigator.pop(ctx);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _notifyWaiter(String tableLabel, {RestaurantTable? table}) async {
    String selectedReason = 'Need Waiter';
    const reasons = [
      'Need Waiter',
      'Water & Cutlery',
      'Ready to Order',
      'Request Bill',
    ];
    final confirmed = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkCard
          : AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.maroon.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.notifications_active_rounded,
                          color: isDark ? AppColors.gold : AppColors.maroon,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Call Waiter to Table $tableLabel',
                              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              table != null && table.name.isNotEmpty
                                  ? '${table.name} • ${table.section}'
                                  : 'Alerts all active restaurant dashboards immediately',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final r in reasons)
                        ChoiceChip(
                          label: Text(r),
                          selected: selectedReason == r,
                          selectedColor: (isDark ? AppColors.gold : AppColors.maroon).withValues(alpha: 0.16),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: selectedReason == r ? FontWeight.w700 : FontWeight.w500,
                            color: selectedReason == r
                                ? (isDark ? AppColors.gold : AppColors.maroon)
                                : null,
                          ),
                          onSelected: (_) => setSheetState(() => selectedReason = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.maroon,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.notifications_active_rounded, size: 19),
                    label: Text(
                      'Ring Waiter Bell for Table $tableLabel',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    onPressed: () => Navigator.pop(ctx, selectedReason),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (confirmed == null || !mounted) return;
    await ref.read(waiterCallsProvider.notifier).ringWaiter(
          tableNumber: tableLabel,
          tableName: table?.name ?? '',
          section: table?.section ?? '',
          reason: confirmed,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.notifications_active, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text('🔔 Ringing staff for Table $tableLabel ($confirmed)! Coming shortly.'),
            ),
          ],
        ),
        backgroundColor: AppColors.maroon,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleMenuItems = ref.watch(salesMenuProvider);
    final settings = ref.watch(settingsProvider);
    final tables = ref.watch(tablesProvider);
    final waiterCalls = ref.watch(waiterCallsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.gold : AppColors.maroon;

    final selectedTable = _activeTableNumber == null
        ? null
        : tables.where((t) => t.tableNumber == _activeTableNumber).firstOrNull;
    final activeCallForTable = _activeTableNumber == null
        ? null
        : waiterCalls
            .where((c) => c.tableNumber == _activeTableNumber && c.status != WaiterCallStatus.completed)
            .firstOrNull;
    final restaurantTitle = settings.restaurantName.trim().isNotEmpty
        ? settings.restaurantName.trim()
        : AppConstants.appName;
    final restaurantTagline = settings.tagline.trim().isNotEmpty
        ? settings.tagline.trim()
        : 'Since 1955 • Pure Veg Restaurant & Sweets';

    final categories = ref.watch(salesCategoriesProvider);
    final activeCategory = categories.contains(_selectedCategory) ? _selectedCategory : 'All';

    final filteredItems = visibleMenuItems.where((item) {
      if (activeCategory != 'All' && item.category != activeCategory) {
        return false;
      }
      if (_vegOnly && !item.isVeg) {
        return false;
      }
      if (_searchQuery.isNotEmpty &&
          !item.name.toLowerCase().contains(_searchQuery.toLowerCase()) &&
          !item.category.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? AppColors.night : AppColors.cream,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: CustomScrollView(
              slivers: [
                // 1. Compact Top Utility Bar (Back if pushed, Table Switcher, Theme)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (Navigator.of(context).canPop())
                              IconButton(
                                tooltip: 'Back',
                                icon: const Icon(Icons.arrow_back_rounded),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            InkWell(
                              onTap: () => _showTablePicker(tables),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: isDark ? AppColors.nightSurface : Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isDark ? AppColors.darkBorder : AppColors.sand,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.table_restaurant_outlined, size: 16, color: accent),
                                    const SizedBox(width: 6),
                                    Text(
                                      _activeTableNumber != null
                                          ? 'Table $_activeTableNumber'
                                          : 'All Tables Menu',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? AppColors.parchment : AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: accent),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: activeCallForTable != null
                                    ? AppColors.maroon.withValues(alpha: 0.16)
                                    : AppColors.gold.withValues(alpha: 0.22),
                                foregroundColor: isDark ? AppColors.gold : AppColors.maroonDeep,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: const Icon(Icons.notifications_active_outlined, size: 16),
                              label: Text(
                                activeCallForTable != null
                                    ? (activeCallForTable.isPending ? 'Ringing Waiter...' : 'Waiter Coming')
                                    : 'Call Waiter',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              onPressed: () {
                                if (_activeTableNumber != null) {
                                  _notifyWaiter(_activeTableNumber!, table: selectedTable);
                                } else {
                                  _showTablePicker(tables);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Please select your Table number first, then tap Call Waiter.'),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20),
                              tooltip: 'Switch Theme',
                              onPressed: () => ref.read(themeModeProvider.notifier).toggleTheme(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // 1B. Live Waiter Call Status Banner (when guest rings bell)
                if (activeCallForTable != null)
                  SliverToBoxAdapter(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: activeCallForTable.isAcknowledged
                            ? AppColors.income.withValues(alpha: 0.14)
                            : AppColors.gold.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: activeCallForTable.isAcknowledged
                              ? AppColors.income.withValues(alpha: 0.45)
                              : AppColors.bronzeGold,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            activeCallForTable.isAcknowledged
                                ? Icons.check_circle_rounded
                                : Icons.notifications_active_rounded,
                            color: activeCallForTable.isAcknowledged
                                ? AppColors.income
                                : AppColors.maroon,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeCallForTable.isAcknowledged
                                      ? 'Waiter is on the way to Table ${activeCallForTable.tableNumber}!'
                                      : 'Bell ringing for Table ${activeCallForTable.tableNumber} (${activeCallForTable.reason})',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  activeCallForTable.isAcknowledged
                                      ? 'Accepted by ${activeCallForTable.acknowledgedBy ?? "Staff"}'
                                      : 'All staff dashboards notified — waiting for response.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => ref
                                .read(waiterCallsProvider.notifier)
                                .completeCall(activeCallForTable.id),
                            child: Text(
                              activeCallForTable.isAcknowledged ? 'Done' : 'Cancel',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 2. Heritage Guest Menu Hero Card (Dynamic Store Info)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.maroonDeep, AppColors.maroon],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.55), width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.maroonDeep.withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const BrandLogo(size: 56, borderRadius: 14),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    restaurantTitle,
                                    style: const TextStyle(
                                      fontFamily: AppTypography.display,
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    restaurantTagline,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.goldHighlight.withValues(alpha: 0.92),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (_activeTableNumber != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.gold,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  selectedTable != null
                                      ? 'Table ${selectedTable.tableNumber} • ${selectedTable.section} (${selectedTable.capacity} Seats)'
                                      : 'Table $_activeTableNumber • Dine-In',
                                  style: const TextStyle(
                                    color: AppColors.night,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            if (settings.phone.trim().isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.phone_outlined, size: 13, color: AppColors.gold),
                                    const SizedBox(width: 5),
                                    Text(
                                      settings.phone.trim(),
                                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            if (settings.address.trim().isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.location_on_outlined, size: 13, color: AppColors.gold),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        settings.address.trim(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: Colors.white, fontSize: 11.5),
                                      ),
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

                // 3. Search & Pure Veg Filter + Category Chips
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: (val) => setState(() => _searchQuery = val),
                                decoration: InputDecoration(
                                  hintText: 'Search dishes, sweets, snacks...',
                                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                                  suffixIcon: _searchQuery.isEmpty
                                      ? null
                                      : IconButton(
                                          icon: const Icon(Icons.close_rounded, size: 18),
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                        ),
                                  isDense: true,
                                  filled: true,
                                  fillColor: isDark ? AppColors.nightSurface : Colors.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.sand),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilterChip(
                              selected: _vegOnly,
                              showCheckmark: false,
                              selectedColor: AppColors.income.withValues(alpha: 0.16),
                              avatar: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  border: Border.all(color: AppColors.income, width: 1.5),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                alignment: Alignment.center,
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: AppColors.income,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              label: Text(
                                'Veg',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _vegOnly ? AppColors.income : null,
                                ),
                              ),
                              onSelected: (val) => setState(() => _vegOnly = val),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: categories.map((cat) {
                            final isSelected = activeCategory == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                selected: isSelected,
                                showCheckmark: false,
                                selectedColor: AppColors.navActiveBg,
                                labelStyle: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  color: isSelected ? Colors.white : null,
                                ),
                                label: Text(cat),
                                onSelected: (_) => setState(() => _selectedCategory = cat),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),

                // 4. Dishes Grid / List
                if (filteredItems.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.restaurant_outlined, size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            const Text(
                              'No dishes match your selection',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Try another category or clear search filters',
                              style: TextStyle(
                                color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final isTwoCol = constraints.crossAxisExtent >= 660;
                        if (!isTwoCol) {
                          return SliverList.separated(
                            itemCount: filteredItems.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) =>
                                _buildDishCard(context, filteredItems[index], settings, isDark),
                          );
                        }
                        return SliverGrid.builder(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            mainAxisExtent: 118,
                          ),
                          itemCount: filteredItems.length,
                          itemBuilder: (context, index) =>
                              _buildDishCard(context, filteredItems[index], settings, isDark),
                        );
                      },
                    ),
                  ),

                // 5. Dynamic Restaurant Footer
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(14, 22, 14, 24),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.nightSurface : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand),
                    ),
                    child: Column(
                      children: [
                        Text(
                          settings.receiptFooterNote.trim().isNotEmpty
                              ? settings.receiptFooterNote.trim()
                              : 'Thank you! Visit Again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.display,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            restaurantTitle,
                            if (settings.phone.trim().isNotEmpty) settings.phone.trim(),
                          ].join(' • '),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDishCard(
    BuildContext context,
    MenuItem item,
    RestaurantSettings settings,
    bool isDark,
  ) {
    final soldOut = !item.isAvailable || (settings.inventoryTrackingEnabled && item.isOutOfStock);
    final vegColor = item.isVeg ? AppColors.income : AppColors.expense;
    final accent = isDark ? AppColors.gold : AppColors.maroon;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: soldOut
            ? (isDark ? AppColors.nightSurface.withValues(alpha: 0.6) : Colors.grey.shade50)
            : (isDark ? AppColors.nightSurface : Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand),
        boxShadow: soldOut
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 3, right: 12),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              border: Border.all(color: vegColor, width: 1.5),
              borderRadius: BorderRadius.circular(4),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: vegColor, shape: BoxShape.circle),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          decoration: soldOut ? TextDecoration.lineThrough : null,
                          color: soldOut ? Colors.grey : (isDark ? AppColors.parchment : AppColors.ink),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.16 : 0.09),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item.priceLabel,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: soldOut ? Colors.grey : accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.nightElevated : AppColors.cream,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand),
                      ),
                      child: Text(
                        item.category,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                        ),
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
                          'Fresh by Weight',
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
                          color: Colors.blue.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Packaged',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.blue),
                        ),
                      ),
                    if (soldOut)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Sold Out',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.red),
                        ),
                      )
                    else if (settings.inventoryTrackingEnabled && item.isLowStock)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Few Left',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.orange),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
