import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'core/app_typography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/brand_logo.dart';
import 'core/theme.dart';
import 'models/models.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/tables/tables_screen.dart';
import 'features/kitchen/kitchen_screen.dart';
import 'features/accounts/accounts_screen.dart';
import 'features/menu/digital_menu_screen.dart';
import 'features/menu/menu_management_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/staff/staff_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/bills/bills_screen.dart';
import 'features/staff/staff_switch_dialog.dart';
import 'features/staff/staff_login_window.dart';
import 'features/ai_assistant/ai_floating_button.dart';
import 'features/ai_assistant/ai_assistant_sheet.dart';
import 'providers/restaurant_provider.dart';
import 'services/supabase_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseService.initFromPreferences();
  runApp(const ProviderScope(child: MehtaRestaurantApp()));
}

class MehtaRestaurantApp extends ConsumerWidget {
  const MehtaRestaurantApp({super.key});

  String? _resolveGuestMenuTable() {
    if (!kIsWeb) return null;
    final base = Uri.base;
    if (base.path == '/menu' || base.path == '/guest-menu') {
      return base.queryParameters['table'] ?? '';
    }
    if (base.fragment.startsWith('/menu')) {
      final fragUri = Uri.tryParse(base.fragment.startsWith('/') ? 'http://localhost${base.fragment}' : base.fragment);
      return fragUri?.queryParameters['table'] ?? '';
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final settings = ref.watch(settingsProvider);
    final guestMenuTable = _resolveGuestMenuTable();

    return MaterialApp(
      title: settings.restaurantName.isNotEmpty ? settings.restaurantName : 'Mehta Restaurant',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: guestMenuTable != null
          ? DigitalMenuScreen(tableNumber: guestMenuTable.isEmpty ? null : guestMenuTable)
          : const MainNavigationShell(),
    );
  }
}

class MainNavigationShell extends ConsumerStatefulWidget {
  const MainNavigationShell({super.key});

  @override
  ConsumerState<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends ConsumerState<MainNavigationShell> {
  int _currentIndex = 0;

  Timer? _catalogRefresh;

  void _watchCloud(bool connected) {
    _catalogRefresh?.cancel();
    SupabaseService.unsubscribeRealtime();
    if (!connected || !SupabaseService.isInitialized) return;
    SupabaseService.subscribeToRealtimeChanges(() {
      if (mounted) syncAllCloudData(ref);
    });
    // Reconcile missed delete events after a network interruption.
    _catalogRefresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && SupabaseService.isInitialized) {
        ref.read(menuProvider.notifier).syncWithCloud();
        ref.read(menuCollectionsProvider.notifier).syncWithCloud();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      supabaseConnectionProvider,
      (_, connected) => _watchCloud(connected),
      fireImmediately: true,
    );
    Future.microtask(() {
      if (mounted && SupabaseService.isInitialized) syncAllCloudData(ref);
    });
  }

  @override
  void dispose() {
    _catalogRefresh?.cancel();
    SupabaseService.unsubscribeRealtime();
    super.dispose();
  }

  bool _collapsed = false;

  void _onNavigateToTab(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final activeStaff = ref.watch(staffSessionProvider);
    if (activeStaff == null) {
      return StaffLoginWindow(
        onLoginSuccess: (staff) {
          if (staff.role == StaffRole.kitchen) {
            setState(() => _currentIndex = 2);
          } else if (staff.role == StaffRole.waiter) {
            setState(() => _currentIndex = 1);
          } else {
            setState(() => _currentIndex = 0);
          }
        },
      );
    }

    final tickets = ref.watch(kitchenTicketsProvider);
    final activeKotCount = tickets.where((t) => t.status != KotState.served).length;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1050;
    final isTablet = screenWidth >= 650 && screenWidth < 1050;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentStaff = ref.watch(currentStaffProvider);
    final isCloudConnected = ref.watch(supabaseConnectionProvider);

    final screens = [
      DashboardScreen(onNavigateToTab: _onNavigateToTab),
      const TablesScreen(),
      const KitchenScreen(),
      const BillsScreen(),
      const AccountsScreen(),
      const MenuManagementScreen(),
      const ReportsScreen(),
      const StaffScreen(),
      const SettingsScreen(),
    ];

    final safeIndex = (_currentIndex >= 0 && _currentIndex < screens.length) ? _currentIndex : 0;

    final settings = ref.watch(settingsProvider);

    // Desktop and Tablet: Persistent Dark Charcoal Sidebar Navigation Shell
    if (isDesktop || isTablet) {
      return Scaffold(
        backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,

        body: Row(
          children: [
            // Dark Sidebar Navigation matching reference
            _buildDarkSidebar(
              isDesktop: isDesktop && !_collapsed,
              currentIndex: safeIndex,
              activeKotCount: activeKotCount,
              currentStaff: currentStaff,
              isCloudConnected: isCloudConnected,
              isDark: isDark,
              settings: settings,
            ),
            // Main Content Area with Top Header
            Expanded(
              child: Column(
                children: [
                  _buildTopHeaderBar(
                    isDesktop: isDesktop,
                    isDark: isDark,
                  ),
                  Expanded(child: screens[safeIndex]),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final selectedNavAccent = isDark ? AppColors.gold : AppColors.maroon;
    final mobileSlot = switch (safeIndex) {
      0 => 0,
      1 => 1,
      2 => 2,
      5 => 3,
      _ => 4,
    };
    final inMoreSection = mobileSlot == 4;

    // Responsive Mobile Bottom Navigation Shell
    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,
      floatingActionButton: const AiFloatingButton(),
      body: screens[safeIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCard : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(
            top: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.sand, width: 1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              height: 66,
              backgroundColor: isDark ? AppColors.darkCard : Colors.white,
              surfaceTintColor: Colors.transparent,
              indicatorColor: selectedNavAccent.withValues(alpha: isDark ? 0.2 : 0.12),
              indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              iconTheme: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return IconThemeData(color: selectedNavAccent, size: 22);
                }
                return IconThemeData(
                  color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                  size: 21,
                );
              }),
              labelTextStyle: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return TextStyle(
                    color: selectedNavAccent,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  );
                }
                return TextStyle(
                  color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                  fontWeight: FontWeight.w500,
                  fontSize: 11,
                );
              }),
            ),
            child: NavigationBar(
              elevation: 0,
              selectedIndex: mobileSlot,
              onDestinationSelected: (slot) {
                switch (slot) {
                  case 0:
                  case 1:
                  case 2:
                    setState(() => _currentIndex = slot);
                  case 3:
                    setState(() => _currentIndex = 5);
                  case 4:
                    _showMobileMoreBottomSheet(context, isDark, safeIndex);
                }
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.table_restaurant_outlined),
                  selectedIcon: Icon(Icons.table_restaurant_rounded),
                  label: 'Tables',
                ),
                NavigationDestination(
                  icon: Badge(
                    label: Text('$activeKotCount'),
                    isLabelVisible: activeKotCount > 0,
                    child: const Icon(Icons.receipt_long_outlined),
                  ),
                  selectedIcon: Badge(
                    label: Text('$activeKotCount'),
                    isLabelVisible: activeKotCount > 0,
                    child: const Icon(Icons.receipt_long_rounded),
                  ),
                  label: 'Orders',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.restaurant_menu_outlined),
                  selectedIcon: Icon(Icons.restaurant_menu_rounded),
                  label: 'Menu',
                ),
                NavigationDestination(
                  icon: Badge(
                    smallSize: 7,
                    backgroundColor: AppColors.gold,
                    isLabelVisible: inMoreSection,
                    child: const Icon(Icons.grid_view_rounded),
                  ),
                  selectedIcon: const Icon(Icons.grid_view_rounded),
                  label: 'More',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- DARK CHARCOAL DESKTOP SIDEBAR ---
  Widget _buildDarkSidebar({
    required bool isDesktop,
    required int currentIndex,
    required int activeKotCount,
    required StaffMember currentStaff,
    required bool isCloudConnected,
    required bool isDark,
    required RestaurantSettings settings,
  }) {
    final initials = currentStaff.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first)
        .join()
        .toUpperCase();
    final navItems = [
      (index: 0, title: 'Dashboard', icon: Icons.grid_view_rounded, badge: 0),
      (index: 1, title: 'Tables', icon: Icons.table_restaurant_rounded, badge: 0),
      (index: 2, title: 'Orders', icon: Icons.soup_kitchen_rounded, badge: activeKotCount),
      (index: 3, title: 'Bills', icon: Icons.receipt_long_rounded, badge: 0),
      (index: 4, title: 'Customers', icon: Icons.people_alt_rounded, badge: 0),
      (index: 5, title: 'Menu', icon: Icons.restaurant_menu_rounded, badge: 0),
      (index: 6, title: 'Reports', icon: Icons.bar_chart_rounded, badge: 0),
      (index: 7, title: 'Staff', icon: Icons.badge_rounded, badge: 0),
      (index: 8, title: 'Settings', icon: Icons.settings_rounded, badge: 0),
    ];

    return Container(
      width: isDesktop ? 248 : 76,
      decoration: BoxDecoration(
        color: AppColors.navBg,
        border: Border(right: BorderSide(color: AppColors.bronzeGold.withValues(alpha: 0.25), width: 1)),
      ),
      child: Column(
        children: [
          // Brand Logo Header (Heritage Maroon + Gold)
          Container(
            decoration: BoxDecoration(
              color: AppColors.navBg,
              border: Border(
                bottom: BorderSide(color: AppColors.bronzeGold.withValues(alpha: 0.22), width: 1),
              ),
            ),
            padding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 12, vertical: 18),
            child: Row(
              mainAxisAlignment: isDesktop ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                const BrandLogo(size: 42, borderRadius: 11),
                if (isDesktop) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          settings.restaurantName.isNotEmpty ? settings.restaurantName : AppConstants.appName,
                          style: const TextStyle(
                            color: AppColors.parchment,
                            fontSize: 18,
                            fontFamily: AppTypography.display,
                            fontWeight: FontWeight.normal,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'SINCE 1955',
                          style: TextStyle(
                            color: AppColors.goldHighlight,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Nav Items List
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.symmetric(horizontal: isDesktop ? 12 : 8),
              itemCount: navItems.length,
              itemBuilder: (context, i) {
                final item = navItems[i];
                final isActive = currentIndex == item.index;

                const groups = {0: 'OVERVIEW', 1: 'DAILY OPERATIONS', 4: 'MANAGEMENT', 8: 'SYSTEM'};
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isDesktop && groups.containsKey(i))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 0, 8),
                        child: Text(
                          groups[i]!,
                          style: const TextStyle(
                            color: AppColors.goldHighlight,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                    Tooltip(
                      message: isDesktop ? '' : item.title,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: InkWell(
                          onTap: () => setState(() => _currentIndex = item.index),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            height: 44,
                            padding: EdgeInsets.symmetric(horizontal: isDesktop ? 14 : 0),
                            decoration: BoxDecoration(
                              color: isActive ? AppColors.navActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: isActive
                                  ? Border.all(color: AppColors.gold.withValues(alpha: 0.45), width: 1)
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: isDesktop
                                  ? MainAxisAlignment.start
                                  : MainAxisAlignment.center,
                              children: [
                                Icon(
                                  item.icon,
                                  size: 20,
                                  color: isActive ? AppColors.gold : AppColors.parchmentSecondary,
                                ),
                                if (isDesktop) ...[
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: TextStyle(
                                        color: isActive ? Colors.white : AppColors.parchmentSecondary,
                                        fontSize: 13.5,
                                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (item.badge > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isActive ? AppColors.gold : AppColors.maroon,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${item.badge}',
                                        style: TextStyle(
                                          color: isActive ? AppColors.night : Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // Bottom Section: Cloud Status & Staff Profile
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                if (isDesktop) ...[
                  // Cloud Status Pill
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.navBgDarker,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isCloudConnected
                            ? AppColors.income.withValues(alpha: 0.45)
                            : AppColors.gold.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: isCloudConnected ? const Color(0xFF4CAF50) : const Color(0xFFFF9800),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isCloudConnected ? 'Cloud Active' : 'Local Mode',
                          style: TextStyle(
                            color: isCloudConnected ? const Color(0xFF81C784) : const Color(0xFFFFB74D),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Staff Switcher Card
                  InkWell(
                    onTap: () => showDialog(context: context, builder: (_) => const StaffSwitchDialog()),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.navBgDarker,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.bronzeGold.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: AppColors.gold.withValues(alpha: 0.2),
                            child: Text(
                              initials,
                              style: const TextStyle(fontSize: 12, color: AppColors.goldHighlight),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentStaff.name,
                                  style: const TextStyle(
                                    color: AppColors.parchment,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  currentStaff.roleDisplayName,
                                  style: const TextStyle(color: AppColors.parchmentSecondary, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.unfold_more, size: 16, color: AppColors.parchmentSecondary),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () {
                      ref.read(staffSessionProvider.notifier).logout();
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 13, color: Colors.redAccent),
                          SizedBox(width: 6),
                          Text(
                            'Lock Terminal',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  IconButton(
                    icon: Text(
                      initials,
                      style: const TextStyle(fontSize: 14, color: AppColors.goldHighlight),
                    ),
                    tooltip: 'Switch Staff',
                    onPressed: () => showDialog(context: context, builder: (_) => const StaffSwitchDialog()),
                  ),
                  IconButton(
                    icon: const Icon(Icons.lock_outline_rounded, size: 18, color: Colors.redAccent),
                    tooltip: 'Lock Terminal',
                    onPressed: () {
                      ref.read(staffSessionProvider.notifier).logout();
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- TOP HEADER BAR IN MAIN WORKSPACE ---
  Widget _buildTopHeaderBar({
    required bool isDesktop,
    required bool isDark,
  }) {
    final ink = isDark ? AppColors.parchment : AppColors.textSecondary;
    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.background,
        border: Border(bottom: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.border, width: 1)),
      ),
      child: Row(
        children: [
          if (isDesktop)
            IconButton(
              tooltip: _collapsed ? 'Expand sidebar' : 'Collapse sidebar',
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => setState(() => _collapsed = !_collapsed),
            ),
          if (isDesktop) const SizedBox(width: 10),
          Expanded(
            child: Text(
              ref.watch(settingsProvider).restaurantName.isNotEmpty
                  ? ref.watch(settingsProvider).restaurantName
                  : AppConstants.appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ink, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          // AI Assistant Header Shortcut
          InkWell(
            onTap: () => AiAssistantSheet.show(context),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.maroon, AppColors.terracotta]),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.maroon.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, color: AppColors.gold, size: 14),
                  SizedBox(width: 6),
                  Text(
                    'Ask AI',
                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Notification Bell
          IconButton(
            icon: Badge(
              smallSize: 8,
              backgroundColor: AppColors.gold,
              child: Icon(Icons.notifications_none_rounded, color: ink, size: 21),
            ),
            tooltip: 'Notifications',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    ref.read(supabaseConnectionProvider)
                        ? 'Cloud connection configured.'
                        : 'Local mode. Changes are held in memory for this session.',
                  ),
                  duration: const Duration(seconds: 3),
                ),
              );
            },
          ),

          const SizedBox(width: 6),

          // Theme Toggle
          IconButton(
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20, color: ink),
            tooltip: 'Toggle Theme',
            onPressed: () => ref.read(themeModeProvider.notifier).toggleTheme(),
          ),
        ],
      ),
    );
  }

  // --- MOBILE MORE BOTTOM SHEET ---
  void _showMobileMoreBottomSheet(BuildContext context, bool isDark, int activeIndex) {
    final accent = isDark ? AppColors.gold : AppColors.maroon;
    final staff = ref.read(currentStaffProvider);
    final isCloudConnected = ref.read(supabaseConnectionProvider);
    final moreDestinations = [
      (index: 3, title: 'Bills & Invoices', subtitle: 'Receipts & voids', icon: Icons.receipt_long_outlined),
      (index: 4, title: 'Customers', subtitle: 'Khata & credit', icon: Icons.people_alt_outlined),
      (index: 6, title: 'Sales Reports', subtitle: 'Daily & GST export', icon: Icons.bar_chart_rounded),
      (index: 7, title: 'Staff & Payroll', subtitle: 'Attendance & wages', icon: Icons.badge_outlined),
      (index: 8, title: 'Settings', subtitle: 'Brand, tables & cloud', icon: Icons.settings_outlined),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.darkCard : AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: SingleChildScrollView(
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
                  // Active staff + cloud pill header
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.nightElevated : AppColors.cream,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand),
                    ),
                    child: Row(
                      children: [
                        const BrandLogo(size: 36, borderRadius: 9),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                staff.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                              Row(
                                children: [
                                  Text(
                                    staff.roleDisplayName,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: isCloudConnected ? const Color(0xFF10B981) : Colors.orange,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isCloudConnected ? 'Live' : 'Local',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isCloudConnected ? const Color(0xFF10B981) : Colors.orange.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            showDialog(context: context, builder: (_) => const StaffSwitchDialog());
                          },
                          child: const Text('Switch', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: moreDestinations.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 68,
                    ),
                    itemBuilder: (_, idx) {
                      final d = moreDestinations[idx];
                      final isSelected = activeIndex == d.index;
                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() => _currentIndex = d.index);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? accent.withValues(alpha: isDark ? 0.18 : 0.09)
                                : (isDark ? AppColors.nightSurface : Colors.white),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? accent : (isDark ? AppColors.darkBorder : AppColors.border),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(d.icon, size: 18, color: accent),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      d.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: isSelected
                                            ? accent
                                            : (isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
                                      ),
                                    ),
                                    Text(
                                      d.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 18),
                          label: Text(isDark ? 'Light Mode' : 'Dark Mode'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            ref.read(themeModeProvider.notifier).toggleTheme();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.expense,
                            side: BorderSide(color: AppColors.expense.withValues(alpha: 0.4)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.lock_outline_rounded, size: 18),
                          label: const Text('Lock Terminal'),
                          onPressed: () {
                            Navigator.pop(ctx);
                            ref.read(staffSessionProvider.notifier).logout();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
