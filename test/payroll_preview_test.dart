import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mehta_restaurant/features/staff/staff_screen.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/services/payroll_calculator.dart';

void main() {
  const staff = StaffMember(
    id: 'demo',
    name: 'Test employee',
    role: StaffRole.manager,
    pin: '',
    baseSalary: 2900,
  );
  const day = StaffAttendanceRecord(
    id: '1',
    staffId: 'demo',
    dateKey: '2024-02-01',
    status: AttendanceStatus.present,
  );
  StaffPayrollEntry calculate({
    List<StaffAttendanceRecord> records = const [day],
    double advance = 0,
    double deduction = 0,
    StaffPayrollEntry? existing,
  }) => PayrollCalculator.computeMonthlyPayroll(
    staff: staff,
    periodMonth: '2024-02',
    attendanceRecords: records,
    existingEntry: existing,
    adjustments: [
      StaffAdjustment(
        id: 'a',
        staffId: 'demo',
        type: PayrollAdjustmentType.advance,
        amount: advance,
        date: DateTime(2024, 2, 29, 23, 59, 59, 999),
        reason: 'Test',
      ),
      StaffAdjustment(
        id: 'd',
        staffId: 'demo',
        type: PayrollAdjustmentType.deduction,
        amount: deduction,
        date: DateTime(2024, 2, 1),
        reason: 'Test',
      ),
    ],
  );
  test('duplicate and invalid attendance cannot increase payroll', () {
    expect(() => calculate(records: [day, day]), throwsArgumentError);
    expect(
      () => calculate(
        records: [
          const StaffAttendanceRecord(
            id: 'bad',
            staffId: 'demo',
            status: AttendanceStatus.present,
            dateKey: '2024-02-30',
          ),
        ],
      ),
      throwsArgumentError,
    );
    expect(() => PayrollCalculator.daysInMonth('2024-13'), throwsArgumentError);
    expect(() => calculate(advance: double.nan), throwsArgumentError);
  });
  test('leap month half day and last-second advance', () {
    final result = calculate(
      records: [day.copyWith(status: AttendanceStatus.halfDay)],
      advance: 70,
    );
    expect(result.grossPay, 50);
    expect(result.advanceRecovery, 50);
    expect(result.carryForwardAdvance, 20);
    expect(result.netPay, 0);
  });
  test('unapplied deductions do not become advances', () {
    final result = calculate(deduction: 110, advance: 25);
    expect(result.unappliedDeductions, 10);
    expect(result.advanceRecovery, 0);
    expect(result.carryForwardAdvance, 25);
    expect(result.netPay, 0);
  });
  test('paid payroll is not recalculated', () {
    final paid = calculate().copyWith(status: PayrollRunStatus.paid);
    expect(calculate(existing: paid, records: []), same(paid));
  });
  for (final width in [360.0, 1024.0]) {
    testWidgets('Staff opens payroll preview at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: StaffScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Payroll preview'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Rate (₹)'),
        '3000',
      );
      await tester.tap(find.text('Select full month'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Net pay  ₹3,000.00'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Select full month'), findsNothing);
    });
  }
}
