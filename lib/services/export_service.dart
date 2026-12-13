import 'package:intl/intl.dart';
import '../models/models.dart';

class ExportService {
  static String _convertToCsv(List<List<dynamic>> rows) {
    final buffer = StringBuffer();
    for (final row in rows) {
      final line = row.map((cell) {
        final str = cell?.toString() ?? '';
        if (str.contains(',') || str.contains('"') || str.contains('\n')) {
          return '"${str.replaceAll('"', '""')}"';
        }
        return str;
      }).join(',');
      buffer.writeln(line);
    }
    return buffer.toString();
  }

  static String generateCustomerLedgerCsv({
    required Customer customer,
    required List<LedgerEntry> entries,
  }) {
    final List<List<dynamic>> rows = [];
    
    // Header Info
    rows.add(['MEHTA RESTAURANT - CUSTOMER ACCOUNT STATEMENT']);
    rows.add(['Customer Name', customer.name]);
    rows.add(['Customer Phone', customer.phone]);
    rows.add(['Statement Date', DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())]);
    rows.add([]);

    // Table Header
    rows.add(['Date', 'Reference Type', 'Reference No.', 'Description', 'Debit (₹)', 'Credit (₹)', 'Running Balance (₹)']);

    double runningBalance = 0.0;
    final dateFormat = DateFormat('dd/MM/yyyy');

    for (final entry in entries) {
      if (entry.type == LedgerType.debit) {
        runningBalance += entry.amount;
        rows.add([
          dateFormat.format(entry.date),
          entry.referenceType,
          entry.referenceNumber,
          entry.description,
          entry.amount.toStringAsFixed(2),
          '0.00',
          runningBalance.toStringAsFixed(2),
        ]);
      } else {
        runningBalance -= entry.amount;
        rows.add([
          dateFormat.format(entry.date),
          entry.referenceType,
          entry.referenceNumber,
          entry.description,
          '0.00',
          entry.amount.toStringAsFixed(2),
          runningBalance.toStringAsFixed(2),
        ]);
      }
    }

    rows.add([]);
    rows.add(['', '', '', 'NET OUTSTANDING BALANCE', '', '', runningBalance.toStringAsFixed(2)]);

    return _convertToCsv(rows);
  }

  static String generateDailySalesCsv({
    required List<Invoice> invoices,
    required DateTime date,
    DateTime? startDate,
  }) {
    final List<List<dynamic>> rows = [];
    final dateFormat = DateFormat('dd/MM/yyyy');
    final timeFormat = DateFormat('HH:mm');

    final multiDay = startDate != null && dateFormat.format(startDate) != dateFormat.format(date);
    rows.add([multiDay ? 'MEHTA RESTAURANT - SALES REPORT' : 'MEHTA RESTAURANT - DAILY SALES REPORT']);
    if (multiDay) rows.add(['From', dateFormat.format(startDate)]);
    rows.add(['Date', dateFormat.format(date)]);
    rows.add([]);

    rows.add(['Invoice No', 'Time', 'Table', 'Customer', 'Subtotal (₹)', 'Tax (₹)', 'Total (₹)', 'Cash (₹)', 'UPI (₹)', 'Credit (₹)']);

    double totalSales = 0.0;
    double totalCash = 0.0;
    double totalUpi = 0.0;
    double totalCredit = 0.0;

    for (final inv in invoices) {
      if (inv.isVoided) continue;
      totalSales += inv.grandTotal;
      totalCash += inv.cashPaid;
      totalUpi += inv.upiPaid;
      totalCredit += inv.creditAmount;

      rows.add([
        inv.invoiceNumber,
        multiDay ? DateFormat('dd/MM/yyyy HH:mm').format(inv.issuedAt.toLocal()) : timeFormat.format(inv.issuedAt.toLocal()),
        inv.tableNumber,
        inv.customerName ?? 'Walk-in',
        inv.subtotal.toStringAsFixed(2),
        inv.taxAmount.toStringAsFixed(2),
        inv.grandTotal.toStringAsFixed(2),
        inv.cashPaid.toStringAsFixed(2),
        inv.upiPaid.toStringAsFixed(2),
        inv.creditAmount.toStringAsFixed(2),
      ]);
    }

    rows.add([]);
    rows.add([
      'TOTALS',
      '',
      '',
      '${invoices.where((invoice) => !invoice.isVoided).length} Bills',
      '',
      '',
      totalSales.toStringAsFixed(2),
      totalCash.toStringAsFixed(2),
      totalUpi.toStringAsFixed(2),
      totalCredit.toStringAsFixed(2),
    ]);

    return _convertToCsv(rows);
  }

  static String generatePayrollCsv({
    required String periodMonth,
    required List<StaffPayrollEntry> entries,
  }) {
    final List<List<dynamic>> rows = [];
    rows.add(['MEHTA RESTAURANT (SINCE 1955) - STAFF PAYROLL REGISTER']);
    rows.add(['Pay Period', periodMonth]);
    rows.add(['Generated On', DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())]);
    rows.add([]);

    rows.add([
      'Staff Name',
      'Role',
      'Pay Type',
      'Base Salary (₹)',
      'Present',
      'Half Days',
      'Paid Leave',
      'Week Off',
      'Absent',
      'OT Hours',
      'Earned Base (₹)',
      'OT Pay (₹)',
      'Bonus (₹)',
      'Gross Pay (₹)',
      'Advances Cut (₹)',
      'Deductions (₹)',
      'Net Payable (₹)',
      'Carry Forward Adv (₹)',
      'Status',
      'Mode',
      'Paid At',
    ]);

    double totalGross = 0;
    double totalAdvances = 0;
    double totalDeductions = 0;
    double totalNet = 0;

    for (final e in entries) {
      totalGross += e.grossPay;
      totalAdvances += e.advanceRecovery;
      totalDeductions += e.deductionAmount;
      totalNet += e.netPay;

      rows.add([
        e.staffName,
        e.staffRole.name.toUpperCase(),
        e.payType.name.toUpperCase(),
        e.baseSalary.toStringAsFixed(2),
        e.presentDays,
        e.halfDays,
        e.paidLeaveDays,
        e.weekOffDays,
        e.absentDays,
        e.overtimeHours.toStringAsFixed(1),
        e.earnedBasePay.toStringAsFixed(2),
        e.overtimePay.toStringAsFixed(2),
        e.bonusAmount.toStringAsFixed(2),
        e.grossPay.toStringAsFixed(2),
        e.advanceRecovery.toStringAsFixed(2),
        e.deductionAmount.toStringAsFixed(2),
        e.netPay.toStringAsFixed(2),
        e.carryForwardAdvance.toStringAsFixed(2),
        e.status.name.toUpperCase(),
        e.paymentMode.name.toUpperCase(),
        e.paidAt != null ? DateFormat('dd/MM/yyyy HH:mm').format(e.paidAt!) : '',
      ]);
    }

    rows.add([]);
    rows.add([
      'TOTALS',
      '${entries.length} Staff',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      totalGross.toStringAsFixed(2),
      totalAdvances.toStringAsFixed(2),
      totalDeductions.toStringAsFixed(2),
      totalNet.toStringAsFixed(2),
      '',
      '',
      '',
      '',
    ]);

    return _convertToCsv(rows);
  }
}
