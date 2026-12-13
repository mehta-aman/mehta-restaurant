import 'package:flutter/material.dart';
import '../../core/app_typography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../orders/order_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final Function(int) onNavigateToTab;

  const DashboardScreen({super.key, required this.onNavigateToTab});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  String _salesFilter = 'Today'; // 'Today', 'This Week', 'This Month'

  @override
  Widget build(BuildContext context) {
    final currentStaff = ref.watch(currentStaffProvider);
    final tables = ref.watch(tablesProvider);
    final orders = ref.watch(ordersProvider);
    final invoices = ref.watch(invoicesProvider);
    final customers = ref.watch(customersProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1100;
    final isMobile = screenWidth < 650;

    // --- REAL CALCULATED METRICS ---
    double totalSales = 0.0;
    double paymentsCollected = 0.0;
    int ordersCount = 0;

    for (final inv in invoices) {
      if (inv.isVoided) continue;
      totalSales += inv.grandTotal;
      paymentsCollected += (inv.cashPaid + inv.upiPaid);
      ordersCount++;
    }

    ref.watch(ledgerProvider);

    // Calculate total outstanding Khata ledger balance across customers
    final totalOutstanding = customers.fold<double>(0.0, (sum, c) {
      final bal = ref.read(ledgerProvider.notifier).getCustomerBalance(c.id);
      return sum + (bal > 0 ? bal : 0);
    });

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 16 : 28,
            isMobile ? 16 : 24,
            isMobile ? 16 : 28,
            isMobile ? 96 : 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DashboardGreeting(name: currentStaff.name, compact: !isDesktop),
              const SizedBox(height: 18),

              if (isDesktop) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkCard : Colors.white,
                    border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.table_restaurant_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${tables.where((t) => t.status == TableState.available).length} of ${tables.length} tables available',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigateToTab(2),
                        child: Text(
                          '${tables.where((t) => t.status == TableState.occupied).length} occupied · View orders',
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: () => widget.onNavigateToTab(1),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.navActiveBg,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.grid_view_outlined, size: 18),
                        label: const Text('Manage tables'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
              // --- 4 SUMMARY METRIC CARDS ---
              _buildSummaryCards(
                totalSales: totalSales,
                ordersCount: ordersCount,
                paymentsCollected: paymentsCollected,
                outstandingCredit: totalOutstanding,
                isDesktop: isDesktop,
                isDark: isDark,
              ),

              const SizedBox(height: 28),

              // --- MAIN BODY SECTION (DESKTOP: 2 COLS, MOBILE/TABLET: 1 COL) ---
              if (!isDesktop) ...[
                // Quick Actions (2x2 Grid)
                _buildMobileQuickActions(isDark),
                const SizedBox(height: 24),
                // Table Status Overview
                _buildTableStatusCard(tables, orders, isDark),
                const SizedBox(height: 24),
                // Sales Overview Chart Card
                _buildSalesOverviewCard(invoices, isDark),
                const SizedBox(height: 24),
                // Recent Activity Card
                _buildRecentActivityCard(invoices, orders, isDark),
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Column: Chart & Table Status
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSalesOverviewCard(invoices, isDark),
                          const SizedBox(height: 24),
                          _buildTableStatusCard(tables, orders, isDark),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    // Right Column: Quick Actions & Recent Activity
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildQuickActionsCard(isDark),
                          const SizedBox(height: 24),
                          _buildRecentActivityCard(invoices, orders, isDark),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // --- 2. SUMMARY METRIC CARDS ---
  Widget _buildSummaryCards({
    required double totalSales,
    required int ordersCount,
    required double paymentsCollected,
    required double outstandingCredit,
    required bool isDesktop,
    required bool isDark,
  }) {
    final currencyFmt = NumberFormat('#,##0.00');

    final cards = [
      _MetricData(
        title: 'Total Sales',
        value: '₹${currencyFmt.format(totalSales)}',
        icon: Icons.payments_outlined,
        tint: isDark ? AppColors.incomeDark : AppColors.income,
        onTap: () => widget.onNavigateToTab(3), // Bills & Invoices
      ),
      _MetricData(
        title: 'Billed orders',
        value: '$ordersCount',
        icon: Icons.receipt_long_outlined,
        tint: isDark ? AppColors.paymentCardDark : AppColors.paymentCard,
        onTap: () => widget.onNavigateToTab(2), // Orders
      ),
      _MetricData(
        title: 'Payments Collected',
        value: '₹${currencyFmt.format(paymentsCollected)}',
        icon: Icons.account_balance_wallet_outlined,
        tint: isDark ? AppColors.paymentUpiDark : AppColors.paymentUpi,
        onTap: () => widget.onNavigateToTab(6), // Reports
      ),
      _MetricData(
        title: 'Outstanding Credit',
        value: '₹${currencyFmt.format(outstandingCredit)}',
        icon: Icons.pending_actions_outlined,
        tint: isDark ? AppColors.expenseDark : AppColors.expense,
        onTap: () => widget.onNavigateToTab(4), // Customers / Khata
      ),
    ];

    final columns = isDesktop ? 4 : 2;
    final gap = isDesktop ? 20.0 : 12.0;
    return Column(
      spacing: gap,
      children: [
        for (var start = 0; start < cards.length; start += columns)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (final card in cards.skip(start).take(columns))
                  Expanded(child: _buildSingleMetricCard(card, isDark, isCompact: !isDesktop)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSingleMetricCard(_MetricData data, bool isDark, {bool isCompact = false}) {
    return InkWell(
      onTap: data.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: isCompact ? 12 : 18, vertical: isCompact ? 10 : 16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: EdgeInsets.all(isCompact ? 6 : 8),
              decoration: BoxDecoration(
                color: data.tint.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(data.icon, color: data.tint, size: isCompact ? 16 : 19),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                data.title,
                style: TextStyle(
                  fontSize: isCompact ? 12 : 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                data.value,
                style: TextStyle(
                  fontSize: isCompact ? 19 : 23,
                  fontWeight: FontWeight.w800,
                  color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                  letterSpacing: -0.4,
                ),
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- 3. SALES OVERVIEW CHART CARD ---
  Widget _buildSalesOverviewCard(List<Invoice> invoices, bool isDark) {
    final now = DateTime.now();
    final daily = _salesFilter == 'Today';
    final weekly = _salesFilter == 'This Week';
    final start = DateTime(
      now.year,
      now.month,
      daily
          ? now.day
          : weekly
          ? now.day - now.weekday + 1
          : 1,
    );
    final labels = daily
        ? ['00h', '04h', '08h', '12h', '16h', '20h']
        : weekly
        ? ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
        : ['1–7', '8–14', '15–21', '22–28', if (DateTime(now.year, now.month + 1, 0).day > 28) '29+'];
    final sales = List<double>.filled(labels.length, 0);
    for (final invoice in invoices) {
      final date = invoice.issuedAt.toLocal();
      if (invoice.isVoided || date.isBefore(start) || date.isAfter(now)) continue;
      final index = daily
          ? date.hour ~/ 4
          : weekly
          ? date.weekday - 1
          : (date.day - 1) ~/ 7;
      sales[index] += invoice.grandTotal;
    }
    final peak = sales.reduce((a, b) => a > b ? a : b);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                'Sales Overview',
                style: AppTypography.section.copyWith(color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : AppColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _salesFilter,
                    isDense: true,
                    icon: Icon(
                      Icons.keyboard_arrow_down,
                      size: 16,
                      color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                    ),
                    items: ['Today', 'This Week', 'This Month'].map((val) {
                      return DropdownMenuItem<String>(
                        value: val,
                        child: Text(
                          val,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (newVal) {
                      if (newVal != null) setState(() => _salesFilter = newVal);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 190,
            child: peak == 0
                ? const Center(child: Text('No billed sales in this period'))
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < sales.length; i++)
                        Expanded(
                          child: Tooltip(
                            message: '${labels[i]} • ₹${sales[i].toStringAsFixed(2)}',
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    NumberFormat.compact(locale: 'en_IN').format(sales[i]),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 132 * sales[i] / peak,
                                  width: 22,
                                  decoration: BoxDecoration(
                                    color: sales[i] == peak
                                        ? AppColors.dynamicPrimary(context)
                                        : AppColors.bronzeGold,
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FittedBox(child: Text(labels[i], style: const TextStyle(fontSize: 11))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // --- 4. TABLE STATUS OVERVIEW CARD ---
  Widget _buildTableStatusCard(List<RestaurantTable> tables, Map<String, Order> orders, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 450;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Table Status',
                          style: AppTypography.section.copyWith(color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (!isNarrow)
                        Expanded(
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            alignment: WrapAlignment.end,
                            children: [
                              _buildLegendItem('Available', AppColors.statusAvailable, isDark),
                              _buildLegendItem('Occupied', AppColors.statusOccupied, isDark),
                              _buildLegendItem('Bill Requested', AppColors.statusBilling, isDark),
                              _buildLegendItem('Cleaning', AppColors.statusCleaning, isDark),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (isNarrow) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _buildLegendItem('Available', AppColors.statusAvailable, isDark),
                        _buildLegendItem('Occupied', AppColors.statusOccupied, isDark),
                        _buildLegendItem('Bill Requested', AppColors.statusBilling, isDark),
                        _buildLegendItem('Cleaning', AppColors.statusCleaning, isDark),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = (constraints.maxWidth / 108).floor().clamp(2, 5);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tables.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 86,
                ),
                itemBuilder: (context, index) {
                  final table = tables[index];
                  final order = orders[table.tableNumber];
                  return _buildMiniTableCard(table, order, isDark);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildMiniTableCard(RestaurantTable table, Order? order, bool isDark) {
    Color statusColor;
    Color statusBg;
    String statusText;

    switch (table.status) {
      case TableState.available:
        statusColor = AppColors.statusAvailable;
        statusBg = AppColors.statusAvailableBg;
        statusText = 'Available';
        break;
      case TableState.occupied:
        statusColor = AppColors.statusOccupied;
        statusBg = AppColors.statusOccupiedBg;
        statusText = 'Occupied';
        break;
      case TableState.billing:
        statusColor = AppColors.statusBilling;
        statusBg = AppColors.statusBillingBg;
        statusText = 'Bill Req';
        break;
      case TableState.cleaning:
        statusColor = AppColors.statusCleaning;
        statusBg = AppColors.statusCleaningBg;
        statusText = 'Cleaning';
        break;
    }

    return InkWell(
      onTap: () {
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => OrderScreen(tableNumber: table.tableNumber)));
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : statusBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: statusColor.withValues(alpha: 0.35), width: 1.2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              table.tableNumber,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: statusColor),
            ),
            const SizedBox(height: 3),
            Text(
              statusText,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (table.status == TableState.occupied && order != null)
              Text(
                '₹${order.grandTotal.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
              ),
          ],
        ),
      ),
    );
  }

  // --- 5. QUICK ACTIONS CARD (DESKTOP) ---
  Widget _buildQuickActionsCard(bool isDark) {
    final actions = [
      (
        title: 'New Order',
        icon: Icons.add_circle_outline,
        color: AppColors.dynamicPrimary(context),
        onTap: () => widget.onNavigateToTab(1), // Tables / Orders
      ),
      (
        title: 'Open Tables',
        icon: Icons.table_restaurant_outlined,
        color: isDark ? AppColors.paymentCardDark : AppColors.paymentCard,
        onTap: () => widget.onNavigateToTab(1), // Tables
      ),
      (
        title: 'Add Customer',
        icon: Icons.person_add_outlined,
        color: isDark ? AppColors.incomeDark : AppColors.income,
        onTap: () => widget.onNavigateToTab(4), // Customers
      ),
      (
        title: 'Bills & Invoices',
        icon: Icons.receipt_long_outlined,
        color: isDark ? AppColors.paymentBankDark : AppColors.paymentBank,
        onTap: () => widget.onNavigateToTab(3), // Bills & Invoices
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Actions',
            style: AppTypography.section.copyWith(color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
          ),
          const SizedBox(height: 16),
          ...actions.map((act) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: act.onTap,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : AppColors.surfaceSecondary,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: act.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(act.icon, size: 18, color: act.color),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          act.title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // --- 6. MOBILE QUICK ACTIONS (2x2 GRID) ---
  Widget _buildMobileQuickActions(bool isDark) {
    final actions = [
      (
        title: 'New Order',
        icon: Icons.add_circle_outline,
        color: AppColors.dynamicPrimary(context),
        onTap: () => widget.onNavigateToTab(1),
      ),
      (
        title: 'Tables',
        icon: Icons.table_restaurant_outlined,
        color: isDark ? AppColors.paymentCardDark : AppColors.paymentCard,
        onTap: () => widget.onNavigateToTab(1),
      ),
      (
        title: 'Customers',
        icon: Icons.people_outline,
        color: isDark ? AppColors.incomeDark : AppColors.income,
        onTap: () => widget.onNavigateToTab(4),
      ),
      (
        title: 'Bills',
        icon: Icons.receipt_long_outlined,
        color: isDark ? AppColors.paymentBankDark : AppColors.paymentBank,
        onTap: () => widget.onNavigateToTab(3),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: actions.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 64,
          ),
          itemBuilder: (context, i) {
            final act = actions[i];
            return InkWell(
              onTap: act.onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: act.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(act.icon, size: 16, color: act.color),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        act.title,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // --- 7. RECENT ACTIVITY CARD ---
  Widget _buildRecentActivityCard(List<Invoice> invoices, Map<String, Order> orders, bool isDark) {
    // Generate real activity rows from invoices and orders
    final List<_ActivityItem> activities = [];

    for (final inv in invoices.take(4)) {
      activities.add(
        _ActivityItem(
          title: inv.isVoided
              ? 'Voided ${inv.invoiceNumber}'
              : 'Billed ₹${inv.grandTotal.toStringAsFixed(2)} • Paid ₹${inv.totalPaid.toStringAsFixed(2)}',
          timeStr: DateFormat('hh:mm a').format(inv.issuedAt),
          dotColor: AppColors.statusAvailable,
        ),
      );
    }

    for (final entry in orders.entries.take(2)) {
      if (entry.value.items.isNotEmpty) {
        activities.add(
          _ActivityItem(
            title: 'New order active - Table ${entry.key}',
            timeStr: DateFormat('hh:mm a').format(DateTime.now()),
            dotColor: isDark ? AppColors.paymentCardDark : AppColors.paymentCard,
          ),
        );
      }
    }

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent Activity',
            style: AppTypography.section.copyWith(color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
          ),
          const SizedBox(height: 16),
          if (activities.isEmpty) const Text('No recent orders or invoices.'),
          ...activities.take(5).map((act) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: act.dotColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      act.title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    act.timeStr,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _MetricData {
  final Color tint;
  final String title;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  _MetricData({
    required this.tint,
    required this.title,
    required this.value,
    required this.icon,
    required this.onTap,
  });
}

class _ActivityItem {
  final String title;
  final String timeStr;
  final Color dotColor;

  _ActivityItem({required this.title, required this.timeStr, required this.dotColor});
}

class DashboardGreeting extends StatelessWidget {
  final String name;
  final bool compact;

  const DashboardGreeting({super.key, required this.name, required this.compact});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final first = name.trim().split(' ').first;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          first.isEmpty ? 'Welcome' : 'Welcome, $first',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.page(compact).copyWith(color: dark ? AppColors.darkTextPrimary : AppColors.textPrimary),
        ),
        const SizedBox(height: 3),
        Text(
          DateFormat('EEEE, d MMMM y').format(DateTime.now()),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: dark ? AppColors.darkTextSecondary : AppColors.textSecondary),
        ),
      ],
    );
  }
}
