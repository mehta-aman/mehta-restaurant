import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mehta_restaurant/features/staff/staff_screen.dart';
import 'package:mehta_restaurant/models/models.dart';
import 'package:mehta_restaurant/providers/payroll_provider.dart';
import 'package:mehta_restaurant/providers/restaurant_provider.dart';
import 'package:mehta_restaurant/services/export_service.dart';
import 'package:mehta_restaurant/services/payroll_calculator.dart';
import 'package:mehta_restaurant/services/printer_service.dart';

void main() {
  group('Staff Salary & Any-Day Mid-Month Payouts Unit Tests', () {
    test('Any-day mid-month payments automatically cut from monthly wage and settle cleanly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Pick Ramesh (s4), update monthly wage to ₹15,000/mo
      final ramesh = container
          .read(staffDirectoryProvider)
          .firstWhere((s) => s.id == 's4')
          .copyWith(payType: StaffPayType.monthly, baseSalary: 15000, overtimeHourlyRate: 100);
      container.read(staffDirectoryProvider.notifier).updateStaff(ramesh);

      // Mark full November 2026 (30 days) present -> ₹15,000 gross
      final filled = container.read(attendanceProvider.notifier).autoFillMonthPresent(
            staffList: [ramesh],
            periodMonth: '2026-11',
            markedBy: 'Aman Mehta',
          );
      expect(filled, 30);

      // Owner pays arbitrary amounts on arbitrary days in November 2026
      container.read(payrollAdjustmentsProvider.notifier).recordAdjustment(
            staffId: ramesh.id,
            type: PayrollAdjustmentType.advance,
            amount: 1250,
            date: DateTime(2026, 11, 5),
            reason: 'Cash given on 5th',
            paymentMode: PayrollPaymentMode.cash,
          );
      container.read(payrollAdjustmentsProvider.notifier).recordAdjustment(
            staffId: ramesh.id,
            type: PayrollAdjustmentType.advance,
            amount: 3500,
            date: DateTime(2026, 11, 14),
            reason: 'UPI mid-month payout',
            paymentMode: PayrollPaymentMode.upi,
          );
      container.read(payrollAdjustmentsProvider.notifier).recordAdjustment(
            staffId: ramesh.id,
            type: PayrollAdjustmentType.advance,
            amount: 750,
            date: DateTime(2026, 11, 22),
            reason: 'Cash given on 22nd',
            paymentMode: PayrollPaymentMode.cash,
          );

      final draftEntry = container
          .read(payrollRunsProvider.notifier)
          .computeEntryForStaff(ramesh, '2026-11');

      expect(draftEntry.grossPay, 15000.0);
      expect(draftEntry.advanceRecovery, 5500.0);
      expect(draftEntry.netPay, 9500.0);
      expect(draftEntry.carryForwardAdvance, 0.0);
      expect(draftEntry.status, PayrollRunStatus.draft);

      // Owner pays remaining monthly balance (₹9,500)
      final paidEntry = container.read(payrollRunsProvider.notifier).payMonthlySalary(
            staff: ramesh,
            periodMonth: '2026-11',
            paymentMode: PayrollPaymentMode.upi,
            paidBy: 'Aman Mehta',
            transactionRef: 'UPI-NOV-101',
          );

      expect(paidEntry.status, PayrollRunStatus.paid);
      expect(paidEntry.netPay, 9500.0);
      expect(paidEntry.advanceRecovery, 5500.0);

      // All 3 mid-month advances should now be settled
      final pendingAfterSettle = container
          .read(payrollAdjustmentsProvider.notifier)
          .getPendingAdvanceBalance(ramesh.id);
      expect(pendingAfterSettle, 0.0);

      // Reopening restores those advances back to unsettled
      container.read(payrollRunsProvider.notifier).reopenPayrollRun(paidEntry.id);
      final pendingAfterReopen = container
          .read(payrollAdjustmentsProvider.notifier)
          .getPendingAdvanceBalance(ramesh.id);
      expect(pendingAfterReopen, 5500.0);
    });

    test('Excess mid-month payouts carry forward remaining advance into next month', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final suresh = container
          .read(staffDirectoryProvider)
          .firstWhere((s) => s.id == 's5')
          .copyWith(payType: StaffPayType.monthly, baseSalary: 12000);
      container.read(staffDirectoryProvider.notifier).updateStaff(suresh);

      container.read(attendanceProvider.notifier).autoFillMonthPresent(
            staffList: [suresh],
            periodMonth: '2026-11',
            markedBy: 'Aman Mehta',
          );

      // Owner paid ₹15,000 mid-month against a ₹12,000 monthly wage
      container.read(payrollAdjustmentsProvider.notifier).recordAdjustment(
            staffId: suresh.id,
            type: PayrollAdjustmentType.advance,
            amount: 15000,
            date: DateTime(2026, 11, 18),
            reason: 'Emergency medical advance',
          );

      final paid = container.read(payrollRunsProvider.notifier).payMonthlySalary(
            staff: suresh,
            periodMonth: '2026-11',
            paymentMode: PayrollPaymentMode.bank,
            paidBy: 'Aman Mehta',
          );

      expect(paid.grossPay, 12000.0);
      expect(paid.advanceRecovery, 12000.0);
      expect(paid.netPay, 0.0);
      expect(paid.carryForwardAdvance, 3000.0);

      // Next month (2026-12) automatically inherits ₹3,000 unsettled advance
      container.read(attendanceProvider.notifier).autoFillMonthPresent(
            staffList: [suresh],
            periodMonth: '2026-12',
            markedBy: 'Aman Mehta',
          );
      final decEntry = container
          .read(payrollRunsProvider.notifier)
          .computeEntryForStaff(suresh, '2026-12');
      expect(decEntry.advanceRecovery, 3000.0);
      expect(decEntry.netPay, 9000.0);

      // Reopening November removes the auto-created carry-forward entry cleanly
      container.read(payrollRunsProvider.notifier).reopenPayrollRun(paid.id);
      final decAfterReopen = container
          .read(payrollRunsProvider.notifier)
          .computeEntryForStaff(suresh, '2026-12');
      expect(decAfterReopen.advanceRecovery, 12000.0);
      expect(decAfterReopen.carryForwardAdvance, 3000.0);
    });

    test('markAttendance enforces single unique record per staff per day', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(attendanceProvider.notifier).markAttendance(
            staffId: 's4',
            dateKey: '2026-12-01',
            status: AttendanceStatus.present,
            overtimeHours: 2.0,
          );
      container.read(attendanceProvider.notifier).markAttendance(
            staffId: 's4',
            dateKey: '2026-12-01',
            status: AttendanceStatus.halfDay,
            overtimeHours: 0.0,
          );

      final records = container
          .read(attendanceProvider)
          .where((r) => r.staffId == 's4' && r.dateKey == '2026-12-01')
          .toList();
      expect(records.length, 1);
      expect(records.first.status, AttendanceStatus.halfDay);
    });

    test('Generates valid Salary Payslip PDF and Payroll CSV', () async {
      const staff = StaffMember(
        id: 's4',
        name: 'Ramesh (Waiter 1)',
        role: StaffRole.waiter,
        pin: '1001',
        payType: StaffPayType.monthly,
        baseSalary: 14000,
      );
      final entry = StaffPayrollEntry(
        id: 'pay_s4_2026-11',
        staffId: staff.id,
        staffName: staff.name,
        staffRole: staff.role,
        periodMonth: '2026-11',
        payType: StaffPayType.monthly,
        baseSalary: 14000,
        totalDaysInPeriod: 30,
        presentDays: 30,
        halfDays: 0,
        absentDays: 0,
        paidLeaveDays: 0,
        weekOffDays: 0,
        overtimeHours: 0,
        earnedBasePay: 14000,
        overtimePay: 0,
        bonusAmount: 0,
        grossPay: 14000,
        advanceRecovery: 2500,
        deductionAmount: 0,
        netPay: 11500,
        status: PayrollRunStatus.paid,
        paymentMode: PayrollPaymentMode.upi,
        paidAt: DateTime(2026, 12, 1),
        paidBy: 'Aman Mehta',
      );
      final adjustments = [
        StaffAdjustment(
          id: 'adv1',
          staffId: staff.id,
          type: PayrollAdjustmentType.advance,
          amount: 2500,
          date: DateTime(2026, 11, 15),
          reason: 'Mid-month UPI advance',
          paymentMode: PayrollPaymentMode.upi,
          isSettled: true,
          settledInPayrollId: entry.id,
        ),
      ];

      final Uint8List pdfBytes = await PrinterService.generateSalaryPayslipPdf(
        entry: entry,
        staff: staff,
        settings: RestaurantSettings(),
        adjustments: adjustments,
      );
      expect(pdfBytes.length, greaterThan(500));
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

      final csv = ExportService.generatePayrollCsv(
        periodMonth: '2026-11',
        entries: [entry],
      );
      expect(csv, contains('Ramesh (Waiter 1)'));
      expect(csv, contains('14000.00'));
      expect(csv, contains('2500.00'));
      expect(csv, contains('11500.00'));
    });
  });

  group('StaffScreen Salary & Payroll UI Widget Tests', () {
    for (final size in [const Size(390, 844), const Size(1280, 800)]) {
      testWidgets('Owner pays mid-month advance and settles monthly payout at ${size.width}x${size.height}', (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: StaffScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Verify 3 clean tabs exist (Payroll is default landing tab)
        expect(find.text('Payroll'), findsOneWidget);
        expect(find.text('Attendance'), findsOneWidget);
        expect(find.text('Staff & Wages'), findsOneWidget);

        // Open Pay Advance dialog from top bar
        if (size.width < 760) {
          await tester.tap(find.byTooltip('Pay Advance'));
        } else {
          await tester.tap(find.text('Pay Advance'));
        }
        await tester.pumpAndSettle();

        expect(find.text('Pay Advance / Adjustment'), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, 'Amount (₹)'), '1750');
        await tester.enterText(find.widgetWithText(TextField, 'Note / Reason'), 'Cash advance');
        await tester.tap(find.text('Save Entry'));
        await tester.pumpAndSettle();

        // Auto-fill current month attendance right from the guidance banner
        await tester.tap(find.text('Mark Full Month Present'));
        await tester.pumpAndSettle();

        // Clear queued SnackBars so bottom cards on 390x844 are unobstructed
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
        await tester.pumpAndSettle();

        // On mobile, open Sh. Mehta (Father)'s Salary Ledger sheet directly by locating her/his card
        if (size.width < 960) {
          final shMehtaCard = find.ancestor(
            of: find.text('Sh. Mehta (Father)'),
            matching: find.byType(Container),
          ).first;
          final ledgerBtn = find.descendant(
            of: shMehtaCard,
            matching: find.text('View Ledger & Pay'),
          );
          await tester.ensureVisible(ledgerBtn);
          await tester.pumpAndSettle();
          await tester.tap(ledgerBtn);
          await tester.pumpAndSettle();
          expect(find.text('Mid-Month Payouts Cut'), findsOneWidget);
          await tester.ensureVisible(find.text('Cash advance'));
          await tester.pumpAndSettle();
        }

        // Verify the mid-month cut equation & itemized payout appear in the Ledger
        expect(find.text('Mid-Month Payouts Cut'), findsOneWidget);
        expect(find.text('Cash advance'), findsOneWidget);
        expect(find.textContaining('1,750.00'), findsWidgets);

        if (size.width < 960) {
          Navigator.of(tester.element(find.text('Mid-Month Payouts Cut'))).pop();
          await tester.pumpAndSettle();
        }

        // Switch to Attendance tab and verify staff rows render cleanly
        await tester.tap(find.text('Attendance'));
        await tester.pumpAndSettle();
        expect(find.text('Mark All Active Present'), findsOneWidget);

        // Switch to Staff & Wages tab
        await tester.tap(find.text('Staff & Wages'));
        await tester.pumpAndSettle();
        expect(find.text('Sh. Mehta (Father)'), findsOneWidget);
      });
    }

    testWidgets('Waiter cannot access payroll management actions', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(staffSessionProvider.notifier).loginWithPin('1001'); // Ramesh (Waiter)

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: StaffScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Add Staff'), findsNothing);
      expect(find.text('Pay Advance'), findsNothing);
      expect(find.text('Ramesh (Waiter 1)'), findsWidgets);
      expect(find.text('Aman Mehta'), findsNothing);
    });

    test('PayrollCalculator formatPeriodMonth matches current month', () {
      final now = DateTime(2026, 12, 13);
      expect(PayrollCalculator.formatPeriodMonth(now), '2026-12');
    });

    testWidgets('Owner adds helper with full KYC, no PIN, and opens KYC modal cleanly', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(staffDirectoryProvider.notifier).addStaff(
            name: 'Gopal Helper',
            role: StaffRole.kitchen,
            phone: '9829077777',
            designation: 'Cleaning Helper',
            aadhaarNumber: '987654321098',
            residentialAddress: '45 Bazaar Lane, Ajmer',
            emergencyContact: 'Raju 9829000001',
            baseSalary: 11000,
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: StaffScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Staff & Wages'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Gopal');
      await tester.pumpAndSettle();

      expect(find.text('Gopal Helper'), findsOneWidget);
      expect(find.text('Payroll Only'), findsOneWidget);
      expect(find.textContaining('9829077777'), findsOneWidget);
      expect(find.textContaining('XXXX XXXX 1098'), findsOneWidget);

      await tester.tap(find.text('KYC Info'));
      await tester.pumpAndSettle();

      expect(find.text('9876 5432 1098'), findsOneWidget);
      expect(find.text('45 Bazaar Lane, Ajmer'), findsOneWidget);
      expect(find.text('Raju 9829000001'), findsOneWidget);
      expect(find.text('No Dashboard (Payroll & Attendance Only)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
