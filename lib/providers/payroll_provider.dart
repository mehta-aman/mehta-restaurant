import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/payroll_calculator.dart';
import '../services/supabase_service.dart';

const _payrollUuid = Uuid();

bool get _isFlutterTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

// ============================================================================
// 1. STAFF ATTENDANCE PROVIDER (Daily Shifts & Overtime)
// ============================================================================
class AttendanceNotifier extends Notifier<List<StaffAttendanceRecord>> {
  static const _prefsKey = 'mehta_staff_attendance_v1';

  @override
  List<StaffAttendanceRecord> build() {
    if (!_isFlutterTest) {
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
          .map((e) => StaffAttendanceRecord.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (loaded.isNotEmpty && state.isEmpty) {
        state = loaded;
      }
    } catch (_) {
      // Ignore storage read errors in restricted or test environments.
    }
  }

  Future<void> _saveToPrefs(List<StaffAttendanceRecord> records) async {
    if (_isFlutterTest) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode([for (final r in records) r.toJson()]),
      );
    } catch (_) {}
  }

  /// Marks or updates attendance for [staffId] on [dateKey] ('YYYY-MM-DD').
  /// Enforces one unique attendance row per staff per calendar date.
  StaffAttendanceRecord markAttendance({
    required String staffId,
    required String dateKey,
    required AttendanceStatus status,
    String shiftName = 'Full Shift',
    double? hoursWorked,
    double overtimeHours = 0.0,
    String? notes,
    String? markedBy,
  }) {
    final resolvedHours = hoursWorked ??
        switch (status) {
          AttendanceStatus.present => 10.0,
          AttendanceStatus.halfDay => 5.0,
          AttendanceStatus.paidLeave => 10.0,
          AttendanceStatus.absent => 0.0,
          AttendanceStatus.weekOff => 0.0,
        };
    final clampedOt = overtimeHours < 0 ? 0.0 : overtimeHours;
    final maxAllowedHours = 24.0 - clampedOt;
    final safeHours = resolvedHours.clamp(0.0, maxAllowedHours < 0 ? 0.0 : maxAllowedHours).toDouble();

    final existing = state.where((r) => r.staffId == staffId && r.dateKey == dateKey).firstOrNull;
    final record = StaffAttendanceRecord(
      id: existing?.id ?? 'att_${staffId}_$dateKey',
      staffId: staffId,
      dateKey: dateKey,
      status: status,
      shiftName: shiftName,
      hoursWorked: safeHours,
      overtimeHours: clampedOt,
      notes: notes ?? existing?.notes,
      markedBy: markedBy ?? existing?.markedBy,
    );

    final next = [
      for (final item in state)
        if (!(item.staffId == staffId && item.dateKey == dateKey)) item,
      record,
    ];
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      SupabaseService.upsertStaffAttendance(record);
    }
    return record;
  }

  /// Marks all active staff members present on [dateKey] if not already marked.
  int markAllActivePresent({
    required List<StaffMember> staffList,
    required String dateKey,
    String? markedBy,
    bool overwriteExisting = false,
  }) {
    int updatedCount = 0;
    var next = [...state];
    for (final staff in staffList.where((s) => s.isActive)) {
      final hasEntry = next.any((r) => r.staffId == staff.id && r.dateKey == dateKey);
      if (hasEntry && !overwriteExisting) continue;
      final existing = next.where((r) => r.staffId == staff.id && r.dateKey == dateKey).firstOrNull;
      final record = StaffAttendanceRecord(
        id: existing?.id ?? 'att_${staff.id}_$dateKey',
        staffId: staff.id,
        dateKey: dateKey,
        status: AttendanceStatus.present,
        shiftName: 'Full Shift',
        hoursWorked: 10.0,
        overtimeHours: existing?.overtimeHours ?? 0.0,
        notes: existing?.notes,
        markedBy: markedBy,
      );
      next = [
        for (final item in next)
          if (!(item.staffId == staff.id && item.dateKey == dateKey)) item,
        record,
      ];
      updatedCount++;
      if (SupabaseService.isInitialized) {
        SupabaseService.upsertStaffAttendance(record);
      }
    }
    if (updatedCount > 0) {
      state = next;
      _saveToPrefs(next);
    }
    return updatedCount;
  }

  /// Auto-fills unmarked days in [periodMonth] ('YYYY-MM') as present for active staff.
  /// Never overwrites days that already have Absent, Half-Day, Leave, or Week-Off entries.
  int autoFillMonthPresent({
    required List<StaffMember> staffList,
    required String periodMonth,
    bool upToTodayOnly = false,
    String? markedBy,
  }) {
    final totalDays = PayrollCalculator.daysInMonth(periodMonth);
    final now = DateTime.now();
    final isCurrentMonth = PayrollCalculator.formatPeriodMonth(now) == periodMonth;
    final limitDay = (upToTodayOnly && isCurrentMonth) ? now.day.clamp(1, totalDays) : totalDays;

    var next = [...state];
    final existingKeys = {
      for (final r in next) '${r.staffId}|${r.dateKey}',
    };
    int added = 0;

    for (final staff in staffList.where((s) => s.isActive && s.baseSalary > 0)) {
      for (int day = 1; day <= limitDay; day++) {
        final dateKey = '$periodMonth-${day.toString().padLeft(2, '0')}';
        if (existingKeys.contains('${staff.id}|$dateKey')) continue;
        final record = StaffAttendanceRecord(
          id: 'att_${staff.id}_$dateKey',
          staffId: staff.id,
          dateKey: dateKey,
          status: AttendanceStatus.present,
          shiftName: 'Full Shift',
          hoursWorked: 10.0,
          markedBy: markedBy,
        );
        next.add(record);
        existingKeys.add('${staff.id}|$dateKey');
        added++;
        if (SupabaseService.isInitialized) {
          SupabaseService.upsertStaffAttendance(record);
        }
      }
    }

    if (added > 0) {
      state = next;
      _saveToPrefs(next);
    }
    return added;
  }

  void deleteAttendance(String id) {
    state = state.where((r) => r.id != id).toList();
    _saveToPrefs(state);
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteStaffAttendance(id);
    }
  }

  Future<void> syncWithCloud() async {
    final cloud = await SupabaseService.fetchStaffAttendance();
    if (cloud != null && cloud.isNotEmpty) {
      state = cloud;
      _saveToPrefs(cloud);
    }
  }
}

final attendanceProvider =
    NotifierProvider<AttendanceNotifier, List<StaffAttendanceRecord>>(AttendanceNotifier.new);

// ============================================================================
// 2. STAFF ADJUSTMENTS PROVIDER (Any-Day Payouts / Advances, Deductions, Bonuses)
// ============================================================================
class PayrollAdjustmentsNotifier extends Notifier<List<StaffAdjustment>> {
  static const _prefsKey = 'mehta_staff_adjustments_v1';

  @override
  List<StaffAdjustment> build() {
    if (!_isFlutterTest) {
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
          .map((e) => StaffAdjustment.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (loaded.isNotEmpty && state.isEmpty) {
        state = loaded;
      }
    } catch (_) {}
  }

  Future<void> _saveToPrefs(List<StaffAdjustment> items) async {
    if (_isFlutterTest) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode([for (final item in items) item.toJson()]),
      );
    } catch (_) {}
  }

  /// Records a mid-month wage payout (advance), deduction, or bonus on any day for any amount.
  StaffAdjustment recordAdjustment({
    required String staffId,
    required PayrollAdjustmentType type,
    required double amount,
    required DateTime date,
    required String reason,
    PayrollPaymentMode paymentMode = PayrollPaymentMode.cash,
    String? customId,
  }) {
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Amount must be greater than zero');
    }
    final cleanAmount = PayrollCalculator.round2(amount);
    final adjustment = StaffAdjustment(
      id: customId ?? 'adj_${_payrollUuid.v4()}',
      staffId: staffId,
      type: type,
      amount: cleanAmount,
      date: date,
      reason: reason.trim().isEmpty ? _defaultReason(type) : reason.trim(),
      paymentMode: paymentMode,
      isSettled: false,
    );

    final next = [adjustment, ...state]..sort((a, b) => b.date.compareTo(a.date));
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      SupabaseService.upsertStaffAdjustment(adjustment);
    }
    return adjustment;
  }

  static String _defaultReason(PayrollAdjustmentType type) {
    switch (type) {
      case PayrollAdjustmentType.advance:
        return 'Mid-month salary advance';
      case PayrollAdjustmentType.deduction:
        return 'Salary deduction';
      case PayrollAdjustmentType.bonus:
        return 'Performance bonus';
    }
  }

  void settleAdjustments({
    required List<String> adjustmentIds,
    required String payrollRunId,
  }) {
    final targetIds = adjustmentIds.toSet();
    if (targetIds.isEmpty) return;

    final updated = <StaffAdjustment>[];
    final next = <StaffAdjustment>[];
    for (final item in state) {
      if (targetIds.contains(item.id)) {
        final settled = item.copyWith(isSettled: true, settledInPayrollId: payrollRunId);
        next.add(settled);
        updated.add(settled);
      } else {
        next.add(item);
      }
    }
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      for (final item in updated) {
        SupabaseService.upsertStaffAdjustment(item);
      }
    }
  }

  void unSettleAdjustmentsForRun(String payrollRunId) {
    final carryForwardId = 'cf_$payrollRunId';
    final updated = <StaffAdjustment>[];
    final next = <StaffAdjustment>[];
    bool deletedCarryForward = false;

    for (final item in state) {
      if (item.id == carryForwardId) {
        deletedCarryForward = true;
        continue;
      }
      if (item.settledInPayrollId == payrollRunId) {
        final reopened = item.copyWith(isSettled: false, clearSettledInPayrollId: true);
        next.add(reopened);
        updated.add(reopened);
      } else {
        next.add(item);
      }
    }
    state = next;
    _saveToPrefs(next);
    if (SupabaseService.isInitialized) {
      if (deletedCarryForward) {
        SupabaseService.deleteStaffAdjustment(carryForwardId);
      }
      for (final item in updated) {
        SupabaseService.upsertStaffAdjustment(item);
      }
    }
  }

  bool deleteAdjustment(String id) {
    final existing = state.where((a) => a.id == id).firstOrNull;
    if (existing == null || existing.isSettled) return false;
    state = state.where((a) => a.id != id).toList();
    _saveToPrefs(state);
    if (SupabaseService.isInitialized) {
      SupabaseService.deleteStaffAdjustment(id);
    }
    return true;
  }

  double getPendingAdvanceBalance(String staffId, {String? upToPeriodMonth}) {
    final cutoff = upToPeriodMonth != null ? PayrollCalculator.endOfPeriodMonth(upToPeriodMonth) : null;
    return state
        .where(
          (a) =>
              a.staffId == staffId &&
              a.type == PayrollAdjustmentType.advance &&
              !a.isSettled &&
              (cutoff == null || !a.date.isAfter(cutoff)),
        )
        .fold(0.0, (sum, a) => PayrollCalculator.round2(sum + a.amount));
  }

  Future<void> syncWithCloud() async {
    final cloud = await SupabaseService.fetchStaffAdjustments();
    if (cloud != null && cloud.isNotEmpty) {
      state = cloud;
      _saveToPrefs(cloud);
    }
  }
}

final payrollAdjustmentsProvider =
    NotifierProvider<PayrollAdjustmentsNotifier, List<StaffAdjustment>>(PayrollAdjustmentsNotifier.new);

// ============================================================================
// 3. MONTHLY PAYROLL RUNS PROVIDER (Monthly Wage Sheet & Balance Payouts)
// ============================================================================
class PayrollRunsNotifier extends Notifier<List<StaffPayrollEntry>> {
  static const _prefsKey = 'mehta_staff_payroll_runs_v1';

  @override
  List<StaffPayrollEntry> build() {
    if (!_isFlutterTest) {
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
          .map((e) => StaffPayrollEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (loaded.isNotEmpty && state.isEmpty) {
        state = loaded;
      }
    } catch (_) {}
  }

  Future<void> _saveToPrefs(List<StaffPayrollEntry> entries) async {
    if (_isFlutterTest) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode([for (final e in entries) e.toJson()]),
      );
    } catch (_) {}
  }

  StaffPayrollEntry computeEntryForStaff(StaffMember staff, String periodMonth) {
    final existing = state.where((e) => e.staffId == staff.id && e.periodMonth == periodMonth).firstOrNull;
    if (existing != null && existing.status == PayrollRunStatus.paid) {
      return existing;
    }
    final attendance = ref.read(attendanceProvider);
    final adjustments = ref.read(payrollAdjustmentsProvider);
    return PayrollCalculator.computeMonthlyPayroll(
      staff: staff,
      periodMonth: periodMonth,
      attendanceRecords: attendance,
      adjustments: adjustments,
      existingEntry: existing,
    );
  }

  List<StaffPayrollEntry> computeMonthSheet(String periodMonth, List<StaffMember> staffList) {
    return [
      for (final staff in staffList.where((s) => s.isActive || state.any((e) => e.staffId == s.id && e.periodMonth == periodMonth)))
        computeEntryForStaff(staff, periodMonth),
    ];
  }

  /// Finalizes and pays the remaining monthly balance for [staff] in [periodMonth].
  /// Automatically marks included mid-month advances/deductions/bonuses as settled,
  /// and carries forward any excess advance balance to the 1st of the next month.
  StaffPayrollEntry payMonthlySalary({
    required StaffMember staff,
    required String periodMonth,
    required PayrollPaymentMode paymentMode,
    required String paidBy,
    String? transactionRef,
    String? notes,
  }) {
    final computed = computeEntryForStaff(staff, periodMonth);
    if (computed.status == PayrollRunStatus.paid) return computed;

    final monthEnd = PayrollCalculator.endOfPeriodMonth(periodMonth);
    final adjustments = ref.read(payrollAdjustmentsProvider);
    final includedAdjustmentIds = adjustments
        .where((adj) {
          if (adj.staffId != staff.id || adj.isSettled) return false;
          if (adj.type == PayrollAdjustmentType.advance) {
            return !adj.date.isAfter(monthEnd);
          }
          return adj.periodMonth == periodMonth;
        })
        .map((a) => a.id)
        .toList();

    final settledEntry = computed.copyWith(
      status: PayrollRunStatus.paid,
      paymentMode: paymentMode,
      paidAt: DateTime.now(),
      paidBy: paidBy,
      transactionRef: transactionRef?.trim().isEmpty == true ? null : transactionRef?.trim(),
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
    );

    final next = [
      for (final e in state)
        if (!(e.staffId == staff.id && e.periodMonth == periodMonth)) e,
      settledEntry,
    ];
    state = next;
    _saveToPrefs(next);

    if (includedAdjustmentIds.isNotEmpty) {
      ref.read(payrollAdjustmentsProvider.notifier).settleAdjustments(
            adjustmentIds: includedAdjustmentIds,
            payrollRunId: settledEntry.id,
          );
    }

    if (settledEntry.carryForwardAdvance > 0) {
      final parts = periodMonth.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final nextMonthDate = DateTime(year, month + 1, 1);
      ref.read(payrollAdjustmentsProvider.notifier).recordAdjustment(
            staffId: staff.id,
            type: PayrollAdjustmentType.advance,
            amount: settledEntry.carryForwardAdvance,
            date: nextMonthDate,
            reason: 'Carry-forward advance balance from $periodMonth',
            paymentMode: paymentMode,
            customId: 'cf_${settledEntry.id}',
          );
    }

    if (SupabaseService.isInitialized) {
      SupabaseService.upsertPayrollRun(settledEntry);
    }

    return settledEntry;
  }

  /// Reopens a paid monthly run back to draft and restores settled adjustments.
  void reopenPayrollRun(String payrollRunId) {
    final existing = state.where((e) => e.id == payrollRunId).firstOrNull;
    if (existing == null || existing.status != PayrollRunStatus.paid) return;

    final reopened = existing.copyWith(
      status: PayrollRunStatus.draft,
      clearPaidAt: true,
    );
    final next = [
      for (final e in state)
        if (e.id == payrollRunId) reopened else e,
    ];
    state = next;
    _saveToPrefs(next);

    ref.read(payrollAdjustmentsProvider.notifier).unSettleAdjustmentsForRun(payrollRunId);

    if (SupabaseService.isInitialized) {
      SupabaseService.upsertPayrollRun(reopened);
    }
  }

  Future<void> syncWithCloud() async {
    final cloud = await SupabaseService.fetchPayrollRuns();
    if (cloud != null && cloud.isNotEmpty) {
      state = cloud;
      _saveToPrefs(cloud);
    }
  }
}

final payrollRunsProvider =
    NotifierProvider<PayrollRunsNotifier, List<StaffPayrollEntry>>(PayrollRunsNotifier.new);
