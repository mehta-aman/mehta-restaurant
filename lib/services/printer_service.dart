import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/models.dart';

class PrinterService {
  static Future<Uint8List> generateThermalReceipt({
    required Invoice invoice,
    required RestaurantSettings settings,
  }) async {
    final pdf = pw.Document();
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');

    final rollWidthMm = settings.thermalPaperWidth == 58 ? 54.0 : 72.0;
    final pageFormat = PdfPageFormat(
      rollWidthMm * PdfPageFormat.mm,
      double.infinity,
      marginAll: 4 * PdfPageFormat.mm,
    );

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              // Header
              pw.Text(
                settings.restaurantName.toUpperCase(),
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14),
                textAlign: pw.TextAlign.center,
              ),
              if (settings.tagline.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 1, bottom: 2),
                  child: pw.Text(
                    settings.tagline,
                    style: pw.TextStyle(fontSize: 8.5, fontStyle: pw.FontStyle.italic),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (settings.address.isNotEmpty)
                pw.Text(
                  settings.address,
                  style: const pw.TextStyle(fontSize: 8),
                  textAlign: pw.TextAlign.center,
                ),
              if (settings.phone.isNotEmpty)
                pw.Text(
                  'Ph: ${settings.phone}',
                  style: const pw.TextStyle(fontSize: 8),
                  textAlign: pw.TextAlign.center,
                ),
              if (settings.email.isNotEmpty)
                pw.Text(
                  settings.email,
                  style: const pw.TextStyle(fontSize: 8),
                  textAlign: pw.TextAlign.center,
                ),
              if (settings.gstEnabled && settings.gstin.isNotEmpty)
                pw.Text(
                  'GSTIN: ${settings.gstin}',
                  style: const pw.TextStyle(fontSize: 8),
                  textAlign: pw.TextAlign.center,
                ),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),

              // Metadata
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Bill: ${invoice.invoiceNumber}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Table: ${invoice.tableNumber}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(dateFormat.format(invoice.issuedAt), style: const pw.TextStyle(fontSize: 7)),
                  if (invoice.customerName != null)
                    pw.Text('Cust: ${invoice.customerName}', style: const pw.TextStyle(fontSize: 7)),
                ],
              ),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),

              // Items Header
              pw.Row(
                children: [
                  pw.Expanded(flex: 5, child: pw.Text('Item', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
                  pw.Expanded(flex: 2, child: pw.Text('Qty', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
                  pw.Expanded(flex: 3, child: pw.Text('Amt (Rs.)', textAlign: pw.TextAlign.right, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
                ],
              ),
              pw.SizedBox(height: 2),

              // Items List
              ...invoice.items.map((item) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 1),
                  child: pw.Row(
                    children: [
                      pw.Expanded(flex: 5, child: pw.Text(item.name, style: const pw.TextStyle(fontSize: 7.5))),
                      pw.Expanded(flex: 2, child: pw.Text('${item.quantity}', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7.5))),
                      pw.Expanded(flex: 3, child: pw.Text(item.totalPrice.toStringAsFixed(2), textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 7.5))),
                    ],
                  ),
                );
              }),

              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),

              // Totals
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Subtotal:', style: const pw.TextStyle(fontSize: 8)),
                  pw.Text('Rs. ${invoice.subtotal.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
              if (settings.gstEnabled && invoice.taxAmount > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('GST (${settings.taxRate}%):', style: const pw.TextStyle(fontSize: 8)),
                    pw.Text('Rs. ${invoice.taxAmount.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              pw.SizedBox(height: 2),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('GRAND TOTAL:', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Rs. ${invoice.grandTotal.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                ],
              ),

              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),

              // Payments breakdown
              if (invoice.cashPaid > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Cash Paid:', style: const pw.TextStyle(fontSize: 8)),
                    pw.Text('Rs. ${invoice.cashPaid.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              if (invoice.upiPaid > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('UPI Paid:', style: const pw.TextStyle(fontSize: 8)),
                    pw.Text('Rs. ${invoice.upiPaid.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              if (invoice.creditAmount > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Pending on Credit:', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                    pw.Text('Rs. ${invoice.creditAmount.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                  ],
                ),

              // Split Bill Breakdown on Master Receipt
              if (invoice.isSplitBill) ...[
                pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
                pw.Text('SPLIT BILL BREAKDOWN', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                for (final split in invoice.splits!)
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('${split.label} (${split.paymentMode}):', style: const pw.TextStyle(fontSize: 7)),
                      pw.Text('Rs. ${split.amount.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7)),
                    ],
                  ),
              ],

              // Dynamic UPI QR Code for instant scan & pay on receipt
              if (settings.upiId.isNotEmpty) ...[
                pw.SizedBox(height: 6),
                pw.Text('Scan to Pay via UPI', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Container(
                  padding: const pw.EdgeInsets.all(3),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: settings.generateUpiUri(
                      amount: invoice.grandTotal,
                      note: 'Bill ${invoice.invoiceNumber}',
                    ),
                    width: 68,
                    height: 68,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(settings.upiId, style: const pw.TextStyle(fontSize: 6.5)),
                pw.Text('GPay • PhonePe • Paytm • BHIM', style: const pw.TextStyle(fontSize: 6, color: PdfColors.grey700)),
              ],

              pw.SizedBox(height: 6),
              pw.Text(
                settings.receiptFooterNote.isNotEmpty ? settings.receiptFooterNote : 'Thank you! Visit Again.',
                style: const pw.TextStyle(fontSize: 8),
                textAlign: pw.TextAlign.center,
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static Future<void> printReceipt({
    required Invoice invoice,
    required RestaurantSettings settings,
  }) async {
    final pdfBytes = await generateThermalReceipt(invoice: invoice, settings: settings);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: 'Bill_${invoice.invoiceNumber}',
    );
  }

  static Future<Uint8List> generateSplitSlipThermalReceipt({
    required Invoice invoice,
    required PayerSplit split,
    required RestaurantSettings settings,
  }) async {
    final pdf = pw.Document();
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
    final rollWidthMm = settings.thermalPaperWidth == 58 ? 54.0 : 72.0;
    final pageFormat = PdfPageFormat(
      rollWidthMm * PdfPageFormat.mm,
      double.infinity,
      marginAll: 4 * PdfPageFormat.mm,
    );

    pdf.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                settings.restaurantName.toUpperCase(),
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
              ),
              pw.Text('INDIVIDUAL SPLIT SLIP', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5)),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Bill: ${invoice.invoiceNumber}', style: const pw.TextStyle(fontSize: 7.5)),
                  pw.Text('Table: ${invoice.tableNumber}', style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(dateFormat.format(invoice.issuedAt), style: const pw.TextStyle(fontSize: 7)),
                  pw.Text(split.label, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              if (split.customerName != null && split.customerName!.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text('Payer: ${split.customerName}', style: const pw.TextStyle(fontSize: 7)),
              ],
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Split Share Amount:', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Rs. ${split.amount.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Payment Tender:', style: const pw.TextStyle(fontSize: 8)),
                  pw.Text(split.paymentMode.toUpperCase(), style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Text('Total Table Bill: Rs. ${invoice.grandTotal.toStringAsFixed(2)}', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
              pw.SizedBox(height: 4),
              pw.Text(
                settings.receiptFooterNote.isNotEmpty ? settings.receiptFooterNote : 'Thank you! Visit Again.',
                style: const pw.TextStyle(fontSize: 8),
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  static Future<void> printSplitSlip({
    required Invoice invoice,
    required PayerSplit split,
    required RestaurantSettings settings,
  }) async {
    final pdfBytes = await generateSplitSlipThermalReceipt(invoice: invoice, split: split, settings: settings);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: 'Split_${invoice.invoiceNumber}_${split.label.replaceAll(" ", "_")}',
    );
  }

  /// Generates a branded A4 Salary Payslip PDF for [entry], including itemized
  /// mid-month advance payouts that were cut from the monthly wage.
  static Future<Uint8List> generateSalaryPayslipPdf({
    required StaffPayrollEntry entry,
    required StaffMember staff,
    required RestaurantSettings settings,
    List<StaffAdjustment> adjustments = const [],
  }) async {
    final pdf = pw.Document();
    final maroon = PdfColor.fromInt(0xFF7B1B1A);
    final bronze = PdfColor.fromInt(0xFFC68949);
    final cream = PdfColor.fromInt(0xFFFAF6EE);
    final dateFmt = DateFormat('dd MMM yyyy');
    final periodDate = DateTime.tryParse('${entry.periodMonth}-01');
    final periodLabel = periodDate != null ? DateFormat('MMMM yyyy').format(periodDate) : entry.periodMonth;

    final advances = adjustments.where((a) => a.type == PayrollAdjustmentType.advance).toList();
    final deductions = adjustments.where((a) => a.type == PayrollAdjustmentType.deduction).toList();
    final bonuses = adjustments.where((a) => a.type == PayrollAdjustmentType.bonus).toList();

    pw.Widget kvRow(String label, String value, {bool bold = false, PdfColor? valueColor}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: valueColor,
              ),
            ),
          ],
        ),
      );
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Branded Heritage Header
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: cream,
                  border: pw.Border.all(color: bronze, width: 1.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          settings.restaurantName.toUpperCase(),
                          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: maroon),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          settings.tagline.isNotEmpty ? settings.tagline : 'Since 1955 - Pure Veg Restaurant & Sweets',
                          style: pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
                        ),
                        if (settings.address.isNotEmpty)
                          pw.Text(settings.address, style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                        if (settings.phone.isNotEmpty)
                          pw.Text('Ph: ${settings.phone}', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: pw.BoxDecoration(
                            color: maroon,
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          ),
                          child: pw.Text(
                            'SALARY PAYSLIP',
                            style: pw.TextStyle(color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold),
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text('Pay Period: $periodLabel', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                        pw.Text(
                          'Status: ${entry.status == PayrollRunStatus.paid ? "PAID" : "DRAFT"}',
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: entry.status == PayrollRunStatus.paid ? PdfColors.green800 : PdfColors.orange800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 16),

              // Employee & Attendance Info
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('EMPLOYEE DETAILS', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: maroon)),
                          pw.SizedBox(height: 4),
                          kvRow('Name', entry.staffName, bold: true),
                          kvRow('Role', staff.roleDisplayName),
                          kvRow('Pay Basis', '${staff.payTypeLabel} (Rs. ${entry.baseSalary.toStringAsFixed(2)}${staff.payCycleUnit})'),
                          if (staff.phone.isNotEmpty) kvRow('Phone', staff.phone),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 24),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('ATTENDANCE SUMMARY', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: maroon)),
                          pw.SizedBox(height: 4),
                          kvRow('Days in Month', '${entry.totalDaysInPeriod} days'),
                          kvRow('Present / Half / Leave', '${entry.presentDays} P  |  ${entry.halfDays} HD  |  ${entry.paidLeaveDays + entry.weekOffDays} L/WO'),
                          kvRow('Absent / Unmarked', '${entry.absentDays} A  |  ${entry.unmarkedDays} Unmarked'),
                          kvRow('Hours / Overtime', '${entry.totalHoursWorked.toStringAsFixed(1)}h  |  ${entry.overtimeHours.toStringAsFixed(1)}h OT'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 16),

              // Earnings vs Deductions & Mid-Month Cuts
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey300),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('EARNINGS', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.green800)),
                          pw.Divider(color: PdfColors.grey300),
                          kvRow('Earned Base Wage', 'Rs. ${entry.earnedBasePay.toStringAsFixed(2)}'),
                          kvRow('Overtime Pay', 'Rs. ${entry.overtimePay.toStringAsFixed(2)}'),
                          kvRow('Bonuses & Incentives', 'Rs. ${entry.bonusAmount.toStringAsFixed(2)}'),
                          for (final b in bonuses)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
                              child: pw.Text(
                                '- ${dateFmt.format(b.date)}: ${b.reason} (+Rs. ${b.amount.toStringAsFixed(2)})',
                                style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                              ),
                            ),
                          pw.Divider(color: PdfColors.grey400),
                          kvRow('GROSS WAGE', 'Rs. ${entry.grossPay.toStringAsFixed(2)}', bold: true),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey300),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('DEDUCTIONS & MID-MONTH PAYOUTS CUT', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: maroon)),
                          pw.Divider(color: PdfColors.grey300),
                          kvRow('Mid-Month Advances Cut', '- Rs. ${entry.advanceRecovery.toStringAsFixed(2)}'),
                          for (final adv in advances)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
                              child: pw.Text(
                                '- ${dateFmt.format(adv.date)} (${adv.paymentMode.name.toUpperCase()}): Rs. ${adv.amount.toStringAsFixed(2)} - ${adv.reason}',
                                style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                              ),
                            ),
                          kvRow('Other Deductions', '- Rs. ${entry.deductionAmount.toStringAsFixed(2)}'),
                          for (final ded in deductions)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
                              child: pw.Text(
                                '- ${dateFmt.format(ded.date)}: Rs. ${ded.amount.toStringAsFixed(2)} - ${ded.reason}',
                                style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
                              ),
                            ),
                          pw.Divider(color: PdfColors.grey400),
                          kvRow(
                            'TOTAL CUT',
                            '- Rs. ${(entry.advanceRecovery + entry.deductionAmount).toStringAsFixed(2)}',
                            bold: true,
                            valueColor: maroon,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 16),

              // Net Payable Highlight Box
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: cream,
                  border: pw.Border.all(color: maroon, width: 1.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Column(
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'NET MONTHLY PAYOUT BALANCE',
                          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: maroon),
                        ),
                        pw.Text(
                          'Rs. ${entry.netPay.toStringAsFixed(2)}',
                          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: maroon),
                        ),
                      ],
                    ),
                    if (entry.carryForwardAdvance > 0) ...[
                      pw.SizedBox(height: 4),
                      kvRow(
                        'Remaining Advance Carried Forward to Next Month',
                        'Rs. ${entry.carryForwardAdvance.toStringAsFixed(2)}',
                        valueColor: PdfColors.orange900,
                      ),
                    ],
                    if (entry.status == PayrollRunStatus.paid) ...[
                      pw.Divider(color: bronze),
                      kvRow('Payment Mode', entry.paymentMode.name.toUpperCase()),
                      if (entry.paidAt != null) kvRow('Paid On', DateFormat('dd MMM yyyy, hh:mm a').format(entry.paidAt!)),
                      if (entry.paidBy != null && entry.paidBy!.isNotEmpty) kvRow('Authorized By', entry.paidBy!),
                      if (entry.transactionRef != null && entry.transactionRef!.isNotEmpty)
                        kvRow('Reference / Txn ID', entry.transactionRef!),
                    ],
                  ],
                ),
              ),
              pw.Spacer(),

              // Signatories
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    children: [
                      pw.Container(width: 150, height: 1, color: PdfColors.grey500),
                      pw.SizedBox(height: 4),
                      pw.Text('Employee Signature', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Container(width: 150, height: 1, color: PdfColors.grey500),
                      pw.SizedBox(height: 4),
                      pw.Text('Owner / Manager Signature', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  static Future<void> printSalaryPayslip({
    required StaffPayrollEntry entry,
    required StaffMember staff,
    required RestaurantSettings settings,
    List<StaffAdjustment> adjustments = const [],
  }) async {
    final bytes = await generateSalaryPayslipPdf(
      entry: entry,
      staff: staff,
      settings: settings,
      adjustments: adjustments,
    );
    final safeName = entry.staffName.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
      name: 'Payslip_${safeName}_${entry.periodMonth}',
    );
  }
}
