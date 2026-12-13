import 'dart:async';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: settings.restaurantName.isNotEmpty ? settings.restaurantName : 'Mehta Restaurant',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const MainNavigationShell(),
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

    // Responsive Mobile (iPhone) Bottom Navigation Shell matching reference
    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,
      floatingActionButton: const AiFloatingButton(),
      body: screens[safeIndex],
      bottomNavigationBar: NavigationBar(
        height: 64,
        selectedIndex: safeIndex <= 2 ? safeIndex : 3,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        backgroundColor: isDark ? AppColors.darkCard : Colors.white,
        indicatorColor: AppColors.primaryLight,
        onDestinationSelected: (index) {
          if (index < 3) {
            setState(() => _currentIndex = index);
          } else {
            _showMobileMoreBottomSheet(context, isDark);
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined, size: 22),
            selectedIcon: Icon(Icons.home, color: AppColors.primary, size: 22),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.table_restaurant_outlined, size: 22),
            selectedIcon: Icon(Icons.table_restaurant, color: AppColors.primary, size: 22),
            label: 'Tables',
          ),
          NavigationDestination(
            icon: Badge(
              label: Text('$activeKotCount'),
              isLabelVisible: activeKotCount > 0,
              child: const Icon(Icons.receipt_long_outlined, size: 22),
            ),
            selectedIcon: Badge(
              label: Text('$activeKotCount'),
              isLabelVisible: activeKotCount > 0,
              child: const Icon(Icons.receipt_long, color: AppColors.primary, size: 22),
            ),
            label: 'Orders',
          ),
          const NavigationDestination(
            icon: Icon(Icons.more_horiz_rounded, size: 22),
            selectedIcon: Icon(Icons.more_horiz_rounded, color: AppColors.primary, size: 22),
            label: 'More',
          ),
        ],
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
              AppConstants.appName,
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
  void _showMobileMoreBottomSheet(BuildContext context, bool isDark) {
    final moreDestinations = [
      (index: 3, title: 'Bills & Invoices', icon: Icons.receipt_long_outlined),
      (index: 4, title: 'Customers & Khata', icon: Icons.people_alt_outlined),
      (index: 5, title: 'Menu Editor', icon: Icons.restaurant_menu_outlined),
      (index: 6, title: 'Sales Reports', icon: Icons.bar_chart_outlined),
      (index: 7, title: 'Staff & Payroll', icon: Icons.badge_outlined),
      (index: 8, title: 'Settings', icon: Icons.settings_outlined),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColors.darkCard : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: ListView(
              shrinkWrap: true,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                ...moreDestinations.map((d) {
                  return ListTile(
                    leading: Icon(d.icon, color: AppColors.primary),
                    title: Text(
                      d.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _currentIndex = d.index);
                    },
                  );
                }),
                ListTile(
                  leading: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                  title: const Text('Toggle Theme'),
                  onTap: () {
                    Navigator.pop(ctx);
                    ref.read(themeModeProvider.notifier).toggleTheme();
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded, color: Colors.redAccent),
                  title: const Text(
                    'Lock Terminal / Sign Out',
                    style: TextStyle(fontWeight: FontWeight.w600, color: Colors.redAccent),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    ref.read(staffSessionProvider.notifier).logout();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
