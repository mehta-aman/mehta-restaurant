import '../models/models.dart';

/// Pure calculation engine for restaurant staff payroll.
class PayrollCalculator {
  static double round2(double value) => (value * 100).roundToDouble() / 100.0;

  static String formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatPeriodMonth(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static int daysInMonth(String periodMonth) =>
      endOfPeriodMonth(periodMonth).day;

  static DateTime endOfPeriodMonth(String periodMonth) {
    final start = DateTime.tryParse('$periodMonth-01');
    if (start == null || formatPeriodMonth(start) != periodMonth) {
      throw ArgumentError.value(periodMonth, 'periodMonth', 'Expected YYYY-MM');
    }
    return DateTime(
      start.year,
      start.month + 1,
    ).subtract(const Duration(microseconds: 1));
  }

  static void _validate(double value, String name) {
    if (!value.isFinite || value < 0) throw ArgumentError.value(value, name);
  }

  /// Computes a staff member's payroll summary for [periodMonth] ('YYYY-MM').
  static StaffPayrollEntry computeMonthlyPayroll({
    required StaffMember staff,
    required String periodMonth,
    required List<StaffAttendanceRecord> attendanceRecords,
    required List<StaffAdjustment> adjustments,
    StaffPayrollEntry? existingEntry,
  }) {
    if (existingEntry != null) {
      if (existingEntry.staffId != staff.id ||
          existingEntry.periodMonth != periodMonth) {
        throw ArgumentError(
          'Payroll entry belongs to another staff member or month.',
        );
      }
      if (existingEntry.status == PayrollRunStatus.paid) return existingEntry;
    }
    _validate(staff.baseSalary, 'baseSalary');
    _validate(staff.overtimeHourlyRate, 'overtimeHourlyRate');
    final totalDays = daysInMonth(periodMonth);
    final monthEnd = endOfPeriodMonth(periodMonth);

    final staffMonthAttendance = attendanceRecords.where(
      (r) => r.staffId == staff.id && r.periodMonth == periodMonth,
    );

    int present = 0;
    int halfDay = 0;
    int absent = 0;
    int paidLeave = 0;
    int weekOff = 0;
    double totalHours = 0.0;
    double overtimeHours = 0.0;

    final dates = <String>{};
    for (final rec in staffMonthAttendance) {
      final day = DateTime.tryParse(rec.dateKey);
      if (day == null ||
          formatDateKey(day) != rec.dateKey ||
          !dates.add(rec.dateKey)) {
        throw ArgumentError(
          'Invalid or duplicate attendance for ${rec.dateKey}',
        );
      }
      _validate(rec.hoursWorked, 'hoursWorked');
      _validate(rec.overtimeHours, 'overtimeHours');
      if (rec.hoursWorked + rec.overtimeHours > 24) {
        throw ArgumentError('Hours exceed one day on ${rec.dateKey}');
      }
      switch (rec.status) {
        case AttendanceStatus.present:
          present++;
          totalHours += rec.hoursWorked;
          break;
        case AttendanceStatus.halfDay:
          halfDay++;
          totalHours += rec.hoursWorked;
          break;
        case AttendanceStatus.absent:
          absent++;
          break;
        case AttendanceStatus.paidLeave:
          paidLeave++;
          totalHours += rec.hoursWorked;
          break;
        case AttendanceStatus.weekOff:
          weekOff++;
          break;
      }
      overtimeHours += rec.overtimeHours;
    }

    final markedCount = present + halfDay + absent + paidLeave + weekOff;
    final unmarkedDays = (totalDays - markedCount).clamp(0, totalDays);

    double earnedBasePay = 0.0;
    switch (staff.payType) {
      case StaffPayType.monthly:
        final payableDays = present + paidLeave + weekOff + (halfDay * 0.5);
        final dailyRate = totalDays > 0 ? (staff.baseSalary / totalDays) : 0.0;
        earnedBasePay = round2(dailyRate * payableDays);
        break;
      case StaffPayType.daily:
        final payableUnits = present + paidLeave + (halfDay * 0.5);
        earnedBasePay = round2(staff.baseSalary * payableUnits);
        break;
      case StaffPayType.hourly:
        earnedBasePay = round2(staff.baseSalary * totalHours);
        break;
    }

    final overtimePay = round2(overtimeHours * staff.overtimeHourlyRate);

    // Include unsettled adjustments up to monthEnd, or ones already settled in this run.
    final entryId = existingEntry?.id ?? 'pay_${staff.id}_$periodMonth';
    final relevantAdjustments = adjustments.where((adj) {
      if (adj.staffId != staff.id) return false;
      if (adj.isSettled && adj.settledInPayrollId != entryId) return false;
      if (adj.type == PayrollAdjustmentType.advance) {
        return !adj.date.isAfter(monthEnd);
      }
      return adj.periodMonth == periodMonth;
    });

    double bonusAmount = 0.0;
    double advanceRecovery = 0.0;
    double deductionAmount = 0.0;

    final ids = <String>{};
    for (final adj in relevantAdjustments) {
      _validate(adj.amount, 'adjustment');
      if (!ids.add(adj.id)) {
        throw ArgumentError('Duplicate adjustment ${adj.id}');
      }
      switch (adj.type) {
        case PayrollAdjustmentType.bonus:
          bonusAmount += adj.amount;
          break;
        case PayrollAdjustmentType.advance:
          advanceRecovery += adj.amount;
          break;
        case PayrollAdjustmentType.deduction:
          deductionAmount += adj.amount;
          break;
      }
    }

    bonusAmount = round2(bonusAmount);
    advanceRecovery = round2(advanceRecovery);
    deductionAmount = round2(deductionAmount);

    final grossPay = round2(earnedBasePay + overtimePay + bonusAmount);
    // Deductions are applied first. Only unpaid advances carry into the next run.
    final available = round2(
      (grossPay - deductionAmount).clamp(0.0, grossPay).toDouble(),
    );
    final carryForwardAdvance = round2(
      (advanceRecovery - available).clamp(0.0, advanceRecovery).toDouble(),
    );
    advanceRecovery = round2(advanceRecovery - carryForwardAdvance);
    final netPay = round2(available - advanceRecovery);

    return StaffPayrollEntry(
      id: entryId,
      staffId: staff.id,
      staffName: staff.name,
      staffRole: staff.role,
      periodMonth: periodMonth,
      payType: staff.payType,
      baseSalary: staff.baseSalary,
      totalDaysInPeriod: totalDays,
      presentDays: present,
      halfDays: halfDay,
      absentDays: absent,
      paidLeaveDays: paidLeave,
      weekOffDays: weekOff,
      unmarkedDays: unmarkedDays,
      totalHoursWorked: round2(totalHours),
      overtimeHours: round2(overtimeHours),
      earnedBasePay: earnedBasePay,
      overtimePay: overtimePay,
      bonusAmount: bonusAmount,
      grossPay: grossPay,
      advanceRecovery: advanceRecovery,
      deductionAmount: deductionAmount,
      netPay: netPay,
      carryForwardAdvance: carryForwardAdvance,
      status: existingEntry?.status ?? PayrollRunStatus.draft,
      paymentMode: existingEntry?.paymentMode ?? PayrollPaymentMode.cash,
      paidAt: existingEntry?.paidAt,
      paidBy: existingEntry?.paidBy,
      transactionRef: existingEntry?.transactionRef,
      notes: existingEntry?.notes,
    );
  }
}
