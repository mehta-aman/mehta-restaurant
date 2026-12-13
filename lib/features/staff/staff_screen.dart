import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../core/workspace_header.dart';
import '../../models/models.dart';
import '../../providers/payroll_provider.dart';
import '../../providers/restaurant_provider.dart';
import '../../services/export_service.dart';
import '../../services/payroll_calculator.dart';
import '../../services/printer_service.dart';
import 'payroll_dialogs.dart';
import 'payroll_preview.dart';
import 'staff_switch_dialog.dart';
import '../settings/dashboard_rules_sheet.dart';

class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  final TextEditingController _searchController = TextEditingController();
  final NumberFormat _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  String _searchQuery = '';
  String? _selectedStaffId;
  DateTime _selectedMonthDate = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedAttendanceDate = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _selectedPeriodMonth => PayrollCalculator.formatPeriodMonth(_selectedMonthDate);
  String get _selectedDateKey => PayrollCalculator.formatDateKey(_selectedAttendanceDate);

  @override
  Widget build(BuildContext context) {
    final currentStaff = ref.watch(currentStaffProvider);
    final roleRules = ref.watch(rolePermissionsProvider);
    final allStaff = ref.watch(staffDirectoryProvider);
    final attendance = ref.watch(attendanceProvider);
    final adjustments = ref.watch(payrollAdjustmentsProvider);
    final payrollRuns = ref.watch(payrollRunsProvider);
    final isOwner = currentStaff.role == StaffRole.owner;
    final canManage =
        isOwner || roleRules.isCapabilityAllowed(currentStaff.role, StaffCapability.manageStaff);

    final visibleStaff = canManage
        ? allStaff
        : allStaff.where((s) => s.id == currentStaff.id).toList();

    final payrollStaff = visibleStaff
        .where(
          (s) =>
              s.isActive ||
              payrollRuns.any(
                (r) => r.staffId == s.id && r.periodMonth == _selectedPeriodMonth,
              ),
        )
        .toList();

    // Ensure a valid selected staff member for the desktop master-detail pane
    if (payrollStaff.isNotEmpty &&
        (_selectedStaffId == null || !payrollStaff.any((s) => s.id == _selectedStaffId))) {
      final firstWithWage = payrollStaff.where((s) => s.baseSalary > 0).firstOrNull;
      _selectedStaffId = (firstWithWage ?? payrollStaff.first).id;
    }

    final monthEntries = [
      for (final staff in payrollStaff)
        _computeLiveEntry(staff, _selectedPeriodMonth, attendance, adjustments, payrollRuns),
    ];

    final filteredDirectory = visibleStaff.where((s) {
      final q = _searchQuery.toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.roleDisplayName.toLowerCase().contains(q) ||
          s.designation.toLowerCase().contains(q) ||
          s.phone.toLowerCase().contains(q);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 760;
        final isMasterDetail = constraints.maxWidth >= 960;

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            backgroundColor: AppColors.dynamicBg(context),
            appBar: WorkspaceHeader(
              'Staff & Payroll',
              actions: [
                if (isOwner)
                  isMobile
                      ? IconButton(
                          tooltip: 'Dashboard Rules',
                          icon: const Icon(Icons.admin_panel_settings_outlined),
                          onPressed: () => showDashboardRulesDialog(context),
                        )
                      : OutlinedButton.icon(
                          icon: const Icon(Icons.admin_panel_settings_outlined, size: 17),
                          label: const Text('Dashboard Rules', style: WorkspaceHeader.actionStyle),
                          onPressed: () => showDashboardRulesDialog(context),
                        ),
                if (isOwner) const SizedBox(width: 6),
                if (canManage && allStaff.isNotEmpty)
                  IconButton(
                    tooltip: 'Payroll preview',
                    icon: const Icon(Icons.calculate_outlined),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => PayrollPreview(staff: allStaff),
                    ),
                  ),
                if (canManage) ...[
                  if (isMobile)
                    IconButton(
                      tooltip: 'Pay Advance',
                      icon: const Icon(Icons.payments_outlined),
                      onPressed: () => _openPayAdvanceFlow(
                        payrollStaff.where((s) => s.id == _selectedStaffId).firstOrNull,
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      icon: const Icon(Icons.payments_outlined, size: 17),
                      label: const Text('Pay Advance', style: WorkspaceHeader.actionStyle),
                      onPressed: () => _openPayAdvanceFlow(
                        payrollStaff.where((s) => s.id == _selectedStaffId).firstOrNull,
                      ),
                    ),
                  const SizedBox(width: 6),
                  if (isMobile)
                    IconButton.filled(
                      tooltip: 'Add Staff',
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      onPressed: () => showStaffEditorDialog(context: context, ref: ref),
                    )
                  else
                    FilledButton.icon(
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Staff', style: WorkspaceHeader.actionStyle),
                      onPressed: () => showStaffEditorDialog(context: context, ref: ref),
                    ),
                ],
              ],
            ),
            body: SafeArea(
              child: Column(
                children: [
                  Container(
                    margin: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.dynamicCard(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.dynamicBorder(context)),
                    ),
                    child: TabBar(
                      dividerColor: Colors.transparent,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicator: BoxDecoration(
                        color: AppColors.dynamicPrimary(context).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      labelColor: AppColors.dynamicPrimary(context),
                      unselectedLabelColor: AppColors.dynamicTextMuted(context),
                      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                      tabs: const [
                        Tab(icon: Icon(Icons.account_balance_wallet_outlined, size: 18), text: 'Payroll'),
                        Tab(icon: Icon(Icons.event_available_outlined, size: 18), text: 'Attendance'),
                        Tab(icon: Icon(Icons.badge_outlined, size: 18), text: 'Staff & Wages'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildPayrollWorkspaceTab(
                          context: context,
                          isMobile: isMobile,
                          isMasterDetail: isMasterDetail,
                          canManage: canManage,
                          payrollStaff: payrollStaff,
                          monthEntries: monthEntries,
                          adjustments: adjustments,
                        ),
                        _buildAttendanceTab(
                          context: context,
                          isMobile: isMobile,
                          canManage: canManage,
                          currentStaff: currentStaff,
                          visibleStaff: visibleStaff,
                          attendance: attendance,
                        ),
                        _buildDirectoryTab(
                          context: context,
                          isMobile: isMobile,
                          canManage: canManage,
                          currentStaff: currentStaff,
                          filteredStaff: filteredDirectory,
                          adjustments: adjustments,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  StaffPayrollEntry _computeLiveEntry(
    StaffMember staff,
    String periodMonth,
    List<StaffAttendanceRecord> attendance,
    List<StaffAdjustment> adjustments,
    List<StaffPayrollEntry> payrollRuns,
  ) {
    final existing = payrollRuns
        .where((e) => e.staffId == staff.id && e.periodMonth == periodMonth)
        .firstOrNull;
    if (existing != null && existing.status == PayrollRunStatus.paid) {
      return existing;
    }
    return PayrollCalculator.computeMonthlyPayroll(
      staff: staff,
      periodMonth: periodMonth,
      attendanceRecords: attendance,
      adjustments: adjustments,
      existingEntry: existing,
    );
  }

  // ===========================================================================
  // TAB 1: UNIFIED PAYROLL & MID-MONTH PAYOUT LEDGER
  // ===========================================================================
  Widget _buildPayrollWorkspaceTab({
    required BuildContext context,
    required bool isMobile,
    required bool isMasterDetail,
    required bool canManage,
    required List<StaffMember> payrollStaff,
    required List<StaffPayrollEntry> monthEntries,
    required List<StaffAdjustment> adjustments,
  }) {
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonthDate);
    final totalEarned = monthEntries.fold(0.0, (s, e) => s + e.grossPay);
    final totalAdvancesCut = monthEntries.fold(0.0, (s, e) => s + e.advanceRecovery);
    final totalRemaining = monthEntries.fold(0.0, (s, e) => s + e.netPay);
    final hasCompletelyUnmarkedStaff = monthEntries.any(
      (e) => e.baseSalary > 0 && e.unmarkedDays == e.totalDaysInPeriod && e.status == PayrollRunStatus.draft,
    );
    final staffById = {for (final s in payrollStaff) s.id: s};

    final selectedEntry = monthEntries.where((e) => e.staffId == _selectedStaffId).firstOrNull ??
        (monthEntries.isNotEmpty ? monthEntries.first : null);
    final selectedStaff = selectedEntry != null ? staffById[selectedEntry.staffId] : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(isMobile ? 12 : 24, 10, isMobile ? 12 : 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Month & Summary Strip
          _buildPayrollHeaderBar(
            context: context,
            isMobile: isMobile,
            monthLabel: monthLabel,
            totalEarned: totalEarned,
            totalAdvancesCut: totalAdvancesCut,
            totalRemaining: totalRemaining,
            monthEntries: monthEntries,
          ),

          if (canManage && hasCompletelyUnmarkedStaff) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.dynamicStatusBillBg(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.bronzeGold.withValues(alpha: 0.45)),
              ),
              child: isMobile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.statusBilling),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Attendance has unmarked days for $monthLabel. Fill full month present to calculate monthly wages.',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.event_available_rounded, size: 16),
                            label: const Text('Mark Full Month Present', style: TextStyle(fontSize: 12.5)),
                            onPressed: () => _autoFillMonth(payrollStaff, monthLabel),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.statusBilling),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Attendance has unmarked days for $monthLabel. Fill full month present to calculate monthly wages.',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          icon: const Icon(Icons.event_available_rounded, size: 16),
                          label: const Text('Mark Full Month Present', style: TextStyle(fontSize: 12.5)),
                          onPressed: () => _autoFillMonth(payrollStaff, monthLabel),
                        ),
                      ],
                    ),
            ),
          ],

          const SizedBox(height: 12),

          if (monthEntries.isEmpty)
            Expanded(
              child: _emptyState(context, 'No staff configured for $monthLabel.'),
            )
          else if (isMasterDetail)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left Master List
                  Expanded(
                    flex: 5,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.dynamicCard(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.dynamicBorder(context)),
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: monthEntries.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.dynamicBorder(context)),
                        itemBuilder: (context, index) {
                          final entry = monthEntries[index];
                          final staff = staffById[entry.staffId];
                          final isSelected = entry.staffId == selectedEntry?.staffId;
                          return _buildMasterPayrollRow(
                            context: context,
                            entry: entry,
                            staff: staff,
                            isSelected: isSelected,
                            onTap: () => setState(() => _selectedStaffId = entry.staffId),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Right Detail Salary Ledger
                  Expanded(
                    flex: 6,
                    child: selectedEntry == null
                        ? const SizedBox.shrink()
                        : SingleChildScrollView(
                            child: _buildStaffSalaryLedgerCard(
                              context: context,
                              canManage: canManage,
                              entry: selectedEntry,
                              staff: selectedStaff,
                              adjustments: adjustments,
                            ),
                          ),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: monthEntries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final entry = monthEntries[index];
                  final staff = staffById[entry.staffId];
                  return _buildMobilePayrollCard(
                    context: context,
                    canManage: canManage,
                    entry: entry,
                    staff: staff,
                    adjustments: adjustments,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPayrollHeaderBar({
    required BuildContext context,
    required bool isMobile,
    required String monthLabel,
    required double totalEarned,
    required double totalAdvancesCut,
    required double totalRemaining,
    required List<StaffPayrollEntry> monthEntries,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.dynamicCard(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.dynamicBorder(context)),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Month Switcher
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Previous Month',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left),
                onPressed: () {
                  setState(() {
                    _selectedMonthDate = DateTime(_selectedMonthDate.year, _selectedMonthDate.month - 1);
                  });
                },
              ),
              Text(
                monthLabel,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              IconButton(
                tooltip: 'Next Month',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right),
                onPressed: () {
                  setState(() {
                    _selectedMonthDate = DateTime(_selectedMonthDate.year, _selectedMonthDate.month + 1);
                  });
                },
              ),
            ],
          ),

          // Concise Monthly Totals
          Wrap(
            spacing: 18,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _headerMetric(context, 'Earned', _inr.format(totalEarned)),
              _headerMetric(
                context,
                'Paid Mid-Month',
                '- ${_inr.format(totalAdvancesCut)}',
                color: AppColors.statusBilling,
              ),
              _headerMetric(
                context,
                'Remaining Balance',
                _inr.format(totalRemaining),
                color: AppColors.dynamicIncome(context),
                bold: true,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Export CSV', style: TextStyle(fontSize: 12.5)),
                onPressed: monthEntries.isEmpty ? null : () => _showPayrollCsvDialog(context, monthEntries),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerMetric(
    BuildContext context,
    String label,
    String value, {
    Color? color,
    bool bold = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: AppColors.dynamicTextMuted(context), fontWeight: FontWeight.w600),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 15 : 13.5,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: color ?? AppColors.dynamicText(context),
          ),
        ),
      ],
    );
  }

  Widget _buildMasterPayrollRow({
    required BuildContext context,
    required StaffPayrollEntry entry,
    required StaffMember? staff,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isPaid = entry.status == PayrollRunStatus.paid;
    final primary = AppColors.dynamicPrimary(context);

    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: isSelected ? primary.withValues(alpha: 0.08) : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: isSelected ? primary : Colors.transparent,
              width: 3.5,
            ),
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: primary.withValues(alpha: 0.12),
              child: Text(staff?.avatarIcon ?? '👤', style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          entry.staffName,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _tagChip(
                        isPaid ? 'PAID' : 'DUE',
                        isPaid ? AppColors.income : AppColors.statusBilling,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Base: ${_inr.format(entry.baseSalary)}${staff?.payCycleUnit ?? ""}'
                    '${entry.advanceRecovery > 0 ? "  •  Cut: -${_inr.format(entry.advanceRecovery)}" : ""}',
                    style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _inr.format(entry.netPay),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: isPaid ? AppColors.dynamicIncome(context) : AppColors.dynamicText(context),
                  ),
                ),
                Text(
                  isPaid ? 'Settled' : 'Balance',
                  style: TextStyle(fontSize: 10.5, color: AppColors.dynamicTextMuted(context)),
                ),
              ],
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.dynamicTextMuted(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildMobilePayrollCard({
    required BuildContext context,
    required bool canManage,
    required StaffPayrollEntry entry,
    required StaffMember? staff,
    required List<StaffAdjustment> adjustments,
  }) {
    final isPaid = entry.status == PayrollRunStatus.paid;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.dynamicCard(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPaid ? AppColors.income.withValues(alpha: 0.4) : AppColors.dynamicBorder(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.dynamicPrimary(context).withValues(alpha: 0.12),
                child: Text(staff?.avatarIcon ?? '👤', style: const TextStyle(fontSize: 16)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.staffName,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _tagChip(
                          isPaid ? 'PAID' : 'DUE',
                          isPaid ? AppColors.income : AppColors.statusBilling,
                        ),
                      ],
                    ),
                    Text(
                      'Earned: ${_inr.format(entry.grossPay)}  •  Cut: -${_inr.format(entry.advanceRecovery)}',
                      style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _inr.format(entry.netPay),
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      color: isPaid ? AppColors.dynamicIncome(context) : AppColors.dynamicPrimary(context),
                    ),
                  ),
                  Text(
                    isPaid ? 'Paid' : 'Balance',
                    style: TextStyle(fontSize: 10.5, color: AppColors.dynamicTextMuted(context)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (canManage && !isPaid && staff != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.payments_outlined, size: 15),
                  label: const Text('Pay Any Amount', style: TextStyle(fontSize: 12)),
                  onPressed: () => showRecordAdjustmentDialog(
                    context: context,
                    ref: ref,
                    initialStaff: staff,
                  ),
                ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.receipt_long_outlined, size: 15),
                label: const Text('View Ledger & Pay', style: TextStyle(fontSize: 12)),
                onPressed: () => _openMobileLedgerSheet(context, canManage, entry.staffId),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openMobileLedgerSheet(BuildContext context, bool canManage, String staffId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.dynamicBg(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final allStaff = sheetRef.watch(staffDirectoryProvider);
            final attendance = sheetRef.watch(attendanceProvider);
            final adjustments = sheetRef.watch(payrollAdjustmentsProvider);
            final payrollRuns = sheetRef.watch(payrollRunsProvider);
            final staff = allStaff.where((s) => s.id == staffId).firstOrNull;
            if (staff == null) return const SizedBox.shrink();
            final entry = _computeLiveEntry(staff, _selectedPeriodMonth, attendance, adjustments, payrollRuns);

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (_, controller) => SingleChildScrollView(
                controller: controller,
                padding: const EdgeInsets.all(16),
                child: _buildStaffSalaryLedgerCard(
                  context: ctx,
                  canManage: canManage,
                  entry: entry,
                  staff: staff,
                  adjustments: adjustments,
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Focused Salary Ledger Card showing the exact equation:
  /// Earned Wage - Mid-Month Payouts (Cut) - Deductions = Remaining Balance,
  /// plus chronological history of every mid-month payout.
  Widget _buildStaffSalaryLedgerCard({
    required BuildContext context,
    required bool canManage,
    required StaffPayrollEntry entry,
    required StaffMember? staff,
    required List<StaffAdjustment> adjustments,
  }) {
    final isPaid = entry.status == PayrollRunStatus.paid;
    final monthEnd = PayrollCalculator.endOfPeriodMonth(entry.periodMonth);
    final staffAdjustments = adjustments.where((a) {
      if (a.staffId != entry.staffId) return false;
      if (isPaid) return a.settledInPayrollId == entry.id;
      if (a.isSettled) return false;
      if (a.type == PayrollAdjustmentType.advance) {
        return !a.date.isAfter(monthEnd);
      }
      return a.periodMonth == entry.periodMonth;
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.dynamicCard(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.dynamicBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.dynamicPrimary(context).withValues(alpha: 0.12),
                child: Text(staff?.avatarIcon ?? '👤', style: const TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.staffName,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _tagChip(
                          isPaid ? 'PAID (${entry.paymentMode.name.toUpperCase()})' : 'OPEN MONTH',
                          isPaid ? AppColors.income : AppColors.statusBilling,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${staff?.roleDisplayName ?? entry.staffRole.name} • Base: ${_inr.format(entry.baseSalary)}${staff?.payCycleUnit ?? ""}',
                      style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Clear Wage Equation Box
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.isDark(context) ? AppColors.nightElevated : AppColors.cream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.dynamicBorder(context)),
            ),
            child: Column(
              children: [
                _equationRow(
                  'Earned Base (${entry.payableDays.toStringAsFixed(entry.payableDays % 1 == 0 ? 0 : 1)}/${entry.totalDaysInPeriod} days)',
                  _inr.format(entry.earnedBasePay),
                ),
                if (entry.overtimePay > 0) ...[
                  const SizedBox(height: 6),
                  _equationRow('Overtime (${entry.overtimeHours.toStringAsFixed(1)}h)', '+ ${_inr.format(entry.overtimePay)}'),
                ],
                if (entry.bonusAmount > 0) ...[
                  const SizedBox(height: 6),
                  _equationRow('Bonuses', '+ ${_inr.format(entry.bonusAmount)}', valueColor: AppColors.income),
                ],
                const SizedBox(height: 6),
                _equationRow(
                  'Mid-Month Payouts Cut',
                  '- ${_inr.format(entry.advanceRecovery)}',
                  valueColor: entry.advanceRecovery > 0 ? AppColors.statusBilling : null,
                ),
                if (entry.deductionAmount > 0) ...[
                  const SizedBox(height: 6),
                  _equationRow(
                    'Other Deductions',
                    '- ${_inr.format(entry.deductionAmount)}',
                    valueColor: AppColors.expense,
                  ),
                ],
                const Divider(height: 18),
                _equationRow(
                  isPaid ? 'Final Balance Paid' : 'Remaining Balance to Pay',
                  _inr.format(entry.netPay),
                  isBold: true,
                  valueColor: isPaid ? AppColors.dynamicIncome(context) : AppColors.dynamicPrimary(context),
                ),
                if (entry.carryForwardAdvance > 0) ...[
                  const SizedBox(height: 6),
                  _equationRow(
                    'Excess Advance Carried Forward',
                    _inr.format(entry.carryForwardAdvance),
                    valueColor: AppColors.expense,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Compact Attendance Summary Line
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _miniStat('Present', '${entry.presentDays}d', highlight: AppColors.income),
              if (entry.halfDays > 0) _miniStat('Half', '${entry.halfDays}d', highlight: AppColors.statusBilling),
              if (entry.paidLeaveDays + entry.weekOffDays > 0)
                _miniStat('Leave/Off', '${entry.paidLeaveDays + entry.weekOffDays}d'),
              if (entry.absentDays > 0) _miniStat('Absent', '${entry.absentDays}d', highlight: AppColors.expense),
              if (entry.unmarkedDays > 0) _miniStat('Unmarked', '${entry.unmarkedDays}d'),
            ],
          ),
          const SizedBox(height: 14),

          // Primary & Secondary Actions
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canManage && !isPaid && staff != null) ...[
                FilledButton.icon(
                  icon: const Icon(Icons.payments_rounded, size: 16),
                  label: const Text('Pay Any Amount Today'),
                  onPressed: () => showRecordAdjustmentDialog(
                    context: context,
                    ref: ref,
                    initialStaff: staff,
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: Text('Settle Month (${_inr.format(entry.netPay)})'),
                  onPressed: () => showPayMonthlySalaryDialog(
                    context: context,
                    ref: ref,
                    staff: staff,
                    entry: entry,
                  ),
                ),
              ],
              if (canManage && isPaid)
                OutlinedButton.icon(
                  icon: const Icon(Icons.undo_rounded, size: 16),
                  label: const Text('Reopen Month'),
                  onPressed: () {
                    ref.read(payrollRunsProvider.notifier).reopenPayrollRun(entry.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Reopened ${entry.staffName}\'s ${entry.periodMonth} payroll.')),
                    );
                  },
                ),
              if (staff != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                  label: const Text('Payslip PDF'),
                  onPressed: () {
                    PrinterService.printSalaryPayslip(
                      entry: entry,
                      staff: staff,
                      settings: ref.read(settingsProvider),
                      adjustments: staffAdjustments,
                    );
                  },
                ),
              if (staff != null && staff.phone.trim().isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.chat_outlined, size: 16),
                  label: const Text('WhatsApp'),
                  onPressed: () => _sendPayslipWhatsapp(staff, entry),
                ),
            ],
          ),
          const SizedBox(height: 18),

          // Chronological Mid-Month Payouts & Adjustments Timeline
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Mid-Month Payouts & Adjustments',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${staffAdjustments.length} entries',
                style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (staffAdjustments.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.dynamicBorder(context)),
              ),
              child: Text(
                'No mid-month payouts recorded yet. Use "Pay Any Amount Today" whenever you give cash/UPI mid-month.',
                style: TextStyle(fontSize: 12, color: AppColors.dynamicTextMuted(context)),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.dynamicBorder(context)),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: staffAdjustments.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.dynamicBorder(context)),
                itemBuilder: (context, idx) {
                  final adj = staffAdjustments[idx];
                  final color = switch (adj.type) {
                    PayrollAdjustmentType.advance => AppColors.statusBilling,
                    PayrollAdjustmentType.deduction => AppColors.expense,
                    PayrollAdjustmentType.bonus => AppColors.income,
                  };
                  final label = switch (adj.type) {
                    PayrollAdjustmentType.advance => 'MID-MONTH PAY',
                    PayrollAdjustmentType.deduction => 'DEDUCTION',
                    PayrollAdjustmentType.bonus => 'BONUS',
                  };
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _tagChip(label, color),
                                  Text(
                                    '${DateFormat('dd MMM yyyy').format(adj.date)} • ${adj.paymentMode.name.toUpperCase()}',
                                    style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(adj.reason, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${adj.type == PayrollAdjustmentType.bonus ? "+" : "-"} ${_inr.format(adj.amount)}',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color),
                        ),
                        if (canManage && !adj.isSettled) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Delete entry',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.expense),
                            onPressed: () {
                              ref.read(payrollAdjustmentsProvider.notifier).deleteAdjustment(adj.id);
                            },
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openPayAdvanceFlow(StaffMember? initialStaff) async {
    final created = await showRecordAdjustmentDialog(
      context: context,
      ref: ref,
      initialStaff: initialStaff,
    );
    if (created != null && mounted) {
      setState(() => _selectedStaffId = created.staffId);
    }
  }

  void _autoFillMonth(List<StaffMember> staffList, String monthLabel) {
    final actor = ref.read(currentStaffProvider);
    final count = ref.read(attendanceProvider.notifier).autoFillMonthPresent(
          staffList: staffList,
          periodMonth: _selectedPeriodMonth,
          markedBy: actor.name,
        );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count > 0
              ? 'Marked $count days Present for $monthLabel.'
              : 'All days in $monthLabel are already marked.',
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 2: DAILY ATTENDANCE & SHIFTS
  // ===========================================================================
  Widget _buildAttendanceTab({
    required BuildContext context,
    required bool isMobile,
    required bool canManage,
    required StaffMember currentStaff,
    required List<StaffMember> visibleStaff,
    required List<StaffAttendanceRecord> attendance,
  }) {
    final activeStaff = visibleStaff.where((s) => s.isActive).toList();
    final dayRecords = {
      for (final r in attendance.where((r) => r.dateKey == _selectedDateKey)) r.staffId: r,
    };

    int presentCount = 0;
    int halfCount = 0;
    int absentCount = 0;
    int leaveCount = 0;
    for (final s in activeStaff) {
      final rec = dayRecords[s.id];
      if (rec == null) continue;
      if (rec.status == AttendanceStatus.present) presentCount++;
      if (rec.status == AttendanceStatus.halfDay) halfCount++;
      if (rec.status == AttendanceStatus.absent) absentCount++;
      if (rec.status == AttendanceStatus.paidLeave || rec.status == AttendanceStatus.weekOff) leaveCount++;
    }

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.dynamicCard(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.dynamicBorder(context)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () {
                        setState(() {
                          _selectedAttendanceDate = _selectedAttendanceDate.subtract(const Duration(days: 1));
                        });
                      },
                    ),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedAttendanceDate,
                          firstDate: DateTime(2024, 1, 1),
                          lastDate: DateTime(2030, 12, 31),
                        );
                        if (picked != null) {
                          setState(() => _selectedAttendanceDate = DateUtils.dateOnly(picked));
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text(
                          DateFormat('EEE, dd MMM yyyy').format(_selectedAttendanceDate),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () {
                        setState(() {
                          _selectedAttendanceDate = _selectedAttendanceDate.add(const Duration(days: 1));
                        });
                      },
                    ),
                  ],
                ),
              ),
              if (canManage)
                FilledButton.icon(
                  icon: const Icon(Icons.done_all_rounded, size: 17),
                  label: const Text('Mark All Active Present'),
                  onPressed: () {
                    final count = ref.read(attendanceProvider.notifier).markAllActivePresent(
                          staffList: activeStaff,
                          dateKey: _selectedDateKey,
                          markedBy: currentStaff.name,
                        );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          count > 0
                              ? 'Marked $count staff members Present for $_selectedDateKey.'
                              : 'All active staff are already marked for $_selectedDateKey.',
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _miniStat('Present', '$presentCount', highlight: AppColors.income),
              _miniStat('Half Day', '$halfCount', highlight: AppColors.statusBilling),
              _miniStat('Leave / Off', '$leaveCount', highlight: AppColors.paymentCard),
              _miniStat('Absent', '$absentCount', highlight: AppColors.expense),
              _miniStat('Unmarked', '${(activeStaff.length - dayRecords.length).clamp(0, activeStaff.length)}'),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AppColors.dynamicCard(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.dynamicBorder(context)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: activeStaff.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.dynamicBorder(context)),
              itemBuilder: (context, index) {
                final staff = activeStaff[index];
                final rec = dayRecords[staff.id];

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: isMobile ? 250 : 230,
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: AppColors.dynamicPrimary(context).withValues(alpha: 0.12),
                              child: Text(staff.avatarIcon, style: const TextStyle(fontSize: 15)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    staff.name,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    rec != null
                                        ? '${rec.shiftName} • ${rec.hoursWorked.toStringAsFixed(0)}h${rec.overtimeHours > 0 ? " + ${rec.overtimeHours.toStringAsFixed(1)}h OT" : ""}'
                                        : 'Not marked',
                                    style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canManage)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final status in AttendanceStatus.values)
                              ChoiceChip(
                                label: Text(_attendanceShortLabel(status), style: const TextStyle(fontSize: 11.5)),
                                selected: rec?.status == status,
                                onSelected: (_) {
                                  ref.read(attendanceProvider.notifier).markAttendance(
                                        staffId: staff.id,
                                        dateKey: _selectedDateKey,
                                        status: status,
                                        shiftName: rec?.shiftName ?? 'Full Shift',
                                        overtimeHours: rec?.overtimeHours ?? 0.0,
                                        markedBy: currentStaff.name,
                                      );
                                },
                              ),
                            if (rec != null)
                              IconButton(
                                tooltip: 'Edit Shift & Overtime',
                                icon: const Icon(Icons.more_time_rounded, size: 19),
                                onPressed: () => _showShiftDetailDialog(context, staff, rec, currentStaff),
                              ),
                          ],
                        )
                      else
                        _tagChip(
                          rec != null ? _attendanceFullLabel(rec.status) : 'UNMARKED',
                          rec == null
                              ? AppColors.warmGray
                              : (rec.status == AttendanceStatus.absent ? AppColors.expense : AppColors.income),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 3: STAFF DIRECTORY & WAGE CONFIGURATION
  // ===========================================================================
  Widget _buildDirectoryTab({
    required BuildContext context,
    required bool isMobile,
    required bool canManage,
    required StaffMember currentStaff,
    required List<StaffMember> filteredStaff,
    required List<StaffAdjustment> adjustments,
  }) {
    final isDark = AppColors.isDark(context);

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 24, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 420),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search staff by name, role, or phone...',
                prefixIcon: const Icon(Icons.search, size: 20),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                fillColor: AppColors.dynamicCard(context),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AppColors.dynamicCard(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.dynamicBorder(context)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                children: [
                  if (!isMobile)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      color: isDark ? AppColors.darkSurface : AppColors.surfaceSecondary,
                      child: const Row(
                        children: [
                          Expanded(flex: 3, child: Text('Name & Access', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5))),
                          Expanded(flex: 2, child: Text('Role & Phone', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5))),
                          Expanded(flex: 2, child: Text('KYC & Wage', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5))),
                          Expanded(flex: 1, child: Text('Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5))),
                          Expanded(flex: 3, child: Text('Actions', textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5))),
                        ],
                      ),
                    ),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredStaff.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.dynamicBorder(context)),
                    itemBuilder: (context, index) {
                      final staff = filteredStaff[index];
                      final isCurrentActive = staff.id == currentStaff.id;

                      if (isMobile) {
                        return Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.dynamicPrimary(context).withValues(alpha: 0.12),
                                    child: Text(staff.avatarIcon, style: const TextStyle(fontSize: 18)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                staff.name,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (isCurrentActive) ...[
                                              const SizedBox(width: 6),
                                              _tagChip('YOU', AppColors.dynamicPrimary(context)),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          '${staff.displayTitle} • ${staff.baseSalary > 0 ? "${_inr.format(staff.baseSalary)}${staff.payCycleUnit}" : "Unset wage"}',
                                          style: TextStyle(fontSize: 12, color: AppColors.dynamicTextMuted(context)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _tagChip(
                                    staff.isActive ? 'Active' : 'Inactive',
                                    staff.isActive ? AppColors.income : AppColors.expense,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _tagChip(
                                    staff.hasTerminalAccess ? 'Dashboard PIN' : 'Payroll Only',
                                    staff.hasTerminalAccess ? AppColors.maroon : AppColors.warmGray,
                                  ),
                                  if (staff.phone.isNotEmpty)
                                    _tagChip('📱 ${staff.phone}', AppColors.paymentUpi),
                                  if (staff.maskedAadhaar.isNotEmpty)
                                    _tagChip('🪪 ${staff.maskedAadhaar}', AppColors.bronzeGold),
                                ],
                              ),
                              if (staff.residentialAddress.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  '🏠 ${staff.residentialAddress}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.badge_outlined, size: 15),
                                    label: const Text('KYC Info', style: TextStyle(fontSize: 12)),
                                    onPressed: () => _showStaffKycDialog(context, staff, canManage, currentStaff),
                                  ),
                                  if (canManage)
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.edit_outlined, size: 15),
                                      label: const Text('Edit KYC & Wage', style: TextStyle(fontSize: 12)),
                                      onPressed: () => showStaffEditorDialog(
                                        context: context,
                                        ref: ref,
                                        existing: staff,
                                      ),
                                    ),
                                  if (staff.hasTerminalAccess)
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.swap_horiz, size: 15),
                                      label: const Text('Switch', style: TextStyle(fontSize: 12)),
                                      onPressed: () => showDialog(
                                        context: context,
                                        builder: (_) => const StaffSwitchDialog(),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: AppColors.dynamicPrimary(context).withValues(alpha: 0.12),
                                    child: Text(staff.avatarIcon, style: const TextStyle(fontSize: 16)),
                                  ),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                staff.name,
                                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            _tagChip(
                                              staff.hasTerminalAccess ? 'Dashboard' : 'Payroll Only',
                                              staff.hasTerminalAccess ? AppColors.maroon : AppColors.warmGray,
                                            ),
                                          ],
                                        ),
                                        if (isCurrentActive)
                                          Text(
                                            'Currently Signed In',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.dynamicPrimary(context),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    staff.displayTitle,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  if (staff.phone.isNotEmpty)
                                    Text(
                                      staff.phone,
                                      style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    staff.baseSalary > 0
                                        ? '${_inr.format(staff.baseSalary)}${staff.payCycleUnit}'
                                        : 'Not configured',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    staff.maskedAadhaar.isNotEmpty
                                        ? 'Aadhaar: ${staff.maskedAadhaar}'
                                        : staff.payTypeLabel,
                                    style: TextStyle(fontSize: 11, color: AppColors.dynamicTextMuted(context)),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 1,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: _tagChip(
                                  staff.isActive ? 'Active' : 'Inactive',
                                  staff.isActive ? AppColors.income : AppColors.expense,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  IconButton(
                                    tooltip: 'View KYC & Personal Info',
                                    icon: const Icon(Icons.badge_outlined, size: 19),
                                    onPressed: () => _showStaffKycDialog(context, staff, canManage, currentStaff),
                                  ),
                                  if (canManage)
                                    IconButton(
                                      tooltip: 'Edit KYC & Wage',
                                      icon: const Icon(Icons.edit_outlined, size: 19),
                                      onPressed: () => showStaffEditorDialog(
                                        context: context,
                                        ref: ref,
                                        existing: staff,
                                      ),
                                    ),
                                  if (staff.hasTerminalAccess)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      ),
                                      icon: const Icon(Icons.swap_horiz, size: 15),
                                      label: const Text('Switch', style: TextStyle(fontSize: 12)),
                                      onPressed: () => showDialog(
                                        context: context,
                                        builder: (_) => const StaffSwitchDialog(),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showShiftDetailDialog(
    BuildContext context,
    StaffMember staff,
    StaffAttendanceRecord record,
    StaffMember actor,
  ) async {
    String shiftName = record.shiftName;
    final hoursCtrl = TextEditingController(text: record.hoursWorked.toStringAsFixed(1));
    final otCtrl = TextEditingController(text: record.overtimeHours.toStringAsFixed(1));
    final noteCtrl = TextEditingController(text: record.notes ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text('${staff.name} • ${record.dateKey}'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: shiftName,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Shift'),
                    items: const [
                      DropdownMenuItem(value: 'Full Shift', child: Text('Full Shift')),
                      DropdownMenuItem(value: 'Morning', child: Text('Morning Shift')),
                      DropdownMenuItem(value: 'Evening', child: Text('Evening Shift')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => shiftName = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: hoursCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Hours Worked'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: otCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Overtime (hrs)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Note (Optional)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  final hours = double.tryParse(hoursCtrl.text.trim()) ?? record.hoursWorked;
                  final ot = double.tryParse(otCtrl.text.trim()) ?? record.overtimeHours;
                  ref.read(attendanceProvider.notifier).markAttendance(
                        staffId: staff.id,
                        dateKey: record.dateKey,
                        status: record.status,
                        shiftName: shiftName,
                        hoursWorked: hours,
                        overtimeHours: ot,
                        notes: noteCtrl.text.trim(),
                        markedBy: actor.name,
                      );
                  Navigator.pop(ctx);
                },
                child: const Text('Save Shift'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPayrollCsvDialog(BuildContext context, List<StaffPayrollEntry> entries) {
    final csvData = ExportService.generatePayrollCsv(
      periodMonth: _selectedPeriodMonth,
      entries: entries,
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Payroll CSV • $_selectedPeriodMonth'),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(child: SelectableText(csvData)),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy CSV'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: csvData));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Payroll CSV copied to clipboard.')),
              );
            },
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _sendPayslipWhatsapp(StaffMember staff, StaffPayrollEntry entry) async {
    String cleanPhone = staff.phone.replaceAll(RegExp(r'\D'), '');
    if (!cleanPhone.startsWith('91') && cleanPhone.length == 10) {
      cleanPhone = '91$cleanPhone';
    }
    final settings = ref.read(settingsProvider);
    final msg = '''
*${settings.restaurantName} • SALARY STATEMENT (${entry.periodMonth})*
Staff: *${staff.name}* (${staff.roleDisplayName})
Present: *${entry.presentDays}d* | Half: *${entry.halfDays}d* | OT: *${entry.overtimeHours.toStringAsFixed(1)}h*
Gross Earned: *${_inr.format(entry.grossPay)}*
Mid-Month Advances Cut: *- ${_inr.format(entry.advanceRecovery)}*
${entry.deductionAmount > 0 ? "Deductions: *- ${_inr.format(entry.deductionAmount)}*\n" : ""}*Net Payable Balance: ${_inr.format(entry.netPay)}*
Status: *${entry.status.name.toUpperCase()}*
''';
    final url = Uri.parse('https://wa.me/$cleanPhone?text=${Uri.encodeComponent(msg)}');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Widget _equationRow(String label, String value, {bool isBold = false, Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: isBold ? 13.5 : 12.5,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 15.5 : 12.5,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _tagChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  Widget _miniStat(String label, String value, {Color? highlight}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: highlight != null
            ? highlight.withValues(alpha: 0.12)
            : AppColors.dynamicBorder(context).withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: highlight ?? AppColors.dynamicText(context),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.dynamicCard(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.dynamicBorder(context)),
      ),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.dynamicTextMuted(context), fontSize: 13),
        ),
      ),
    );
  }

  String _attendanceShortLabel(AttendanceStatus s) {
    switch (s) {
      case AttendanceStatus.present:
        return 'P';
      case AttendanceStatus.halfDay:
        return '½';
      case AttendanceStatus.absent:
        return 'A';
      case AttendanceStatus.paidLeave:
        return 'L';
      case AttendanceStatus.weekOff:
        return 'WO';
    }
  }

  String _attendanceFullLabel(AttendanceStatus s) {
    switch (s) {
      case AttendanceStatus.present:
        return 'PRESENT';
      case AttendanceStatus.halfDay:
        return 'HALF DAY';
      case AttendanceStatus.absent:
        return 'ABSENT';
      case AttendanceStatus.paidLeave:
        return 'PAID LEAVE';
      case AttendanceStatus.weekOff:
        return 'WEEK OFF';
    }
  }

  Future<void> _showStaffKycDialog(
    BuildContext context,
    StaffMember staff,
    bool canManage,
    StaffMember actor,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Text(staff.avatarIcon, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(staff.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5)),
                  Text(
                    staff.displayTitle,
                    style: TextStyle(fontSize: 12, color: AppColors.dynamicTextMuted(context)),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _kycRow(
                  'Dashboard Access',
                  staff.hasTerminalAccess ? 'Enabled (PIN Login Active)' : 'No Dashboard (Payroll & Attendance Only)',
                ),
                _kycRow('Phone / WhatsApp', staff.phone.isNotEmpty ? staff.phone : 'Not added'),
                Row(
                  children: [
                    Expanded(
                      child: _kycRow(
                        'Aadhaar Card Number',
                        staff.formattedAadhaar.isNotEmpty ? staff.formattedAadhaar : 'Not added',
                      ),
                    ),
                    if (staff.formattedAadhaar.isNotEmpty)
                      IconButton(
                        tooltip: 'Copy Aadhaar',
                        icon: const Icon(Icons.copy, size: 17),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: staff.aadhaarNumber));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Aadhaar number copied.')),
                          );
                        },
                      ),
                  ],
                ),
                _kycRow(
                  'Residential Address',
                  staff.residentialAddress.isNotEmpty ? staff.residentialAddress : 'Not added',
                ),
                _kycRow(
                  'Emergency Contact',
                  staff.emergencyContact.isNotEmpty ? staff.emergencyContact : 'Not added',
                ),
                _kycRow(
                  'Joining Date',
                  staff.joinedAt != null ? DateFormat('dd MMM yyyy').format(staff.joinedAt!) : 'Not set',
                ),
                _kycRow(
                  'Salary / Wage',
                  staff.baseSalary > 0
                      ? '${_inr.format(staff.baseSalary)}${staff.payCycleUnit} (${staff.payTypeLabel})'
                      : 'Not configured',
                ),
                if (staff.notes.isNotEmpty) _kycRow('Notes', staff.notes),
              ],
            ),
          ),
        ),
        actions: [
          if (canManage && staff.role != StaffRole.owner && staff.id != actor.id)
            TextButton.icon(
              icon: const Icon(Icons.delete_outline, color: AppColors.expense, size: 17),
              label: const Text('Remove', style: TextStyle(color: AppColors.expense)),
              onPressed: () {
                Navigator.pop(ctx);
                ref.read(staffDirectoryProvider.notifier).deleteStaff(staff.id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Removed ${staff.name} from staff directory.')),
                );
              },
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (canManage)
            FilledButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit KYC & Wage'),
              onPressed: () {
                Navigator.pop(ctx);
                showStaffEditorDialog(context: context, ref: ref, existing: staff);
              },
            ),
        ],
      ),
    );
  }

  Widget _kycRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.dynamicTextMuted(context)),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
