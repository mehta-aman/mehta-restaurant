import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../core/theme.dart';
import '../../core/workspace_header.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../../services/export_service.dart';
import '../../services/printer_service.dart';
import '../../services/whatsapp_service.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _selectedReportType = 'Sales Report';
  String _selectedTimeFilter = 'Day'; // 'Day', 'Week', 'Month'

  final List<String> _reportTypes = [
    'Sales Report',
    'Item Performance',
    'Customer Report',
    'Payment Report',
    'Tax Report',
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, switch (_selectedTimeFilter) {
      'Week' => now.day - now.weekday + 1,
      'Month' => 1,
      _ => now.day,
    });
    final invoices = ref
        .watch(invoicesProvider)
        .where((invoice) => !invoice.issuedAt.isBefore(start) && !invoice.issuedAt.isAfter(now))
        .toList();
    final hourly = List<double>.filled(8, 0);
    final settings = ref.watch(settingsProvider);
    final currentStaff = ref.watch(currentStaffProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    double totalSales = 0.0;
    double totalCash = 0.0;
    double totalUpi = 0.0;
    double totalCredit = 0.0;
    int validBillsCount = 0;

    for (final inv in invoices) {
      if (inv.isVoided) continue;
      hourly[inv.issuedAt.toLocal().hour ~/ 3] += inv.grandTotal;
      totalSales += inv.grandTotal;
      totalCash += inv.cashPaid;
      totalUpi += inv.upiPaid;
      totalCredit += inv.creditAmount;
      validBillsCount++;
    }

    final avgOrderValue = validBillsCount > 0 ? (totalSales / validBillsCount) : 0.0;

    final dateStr = DateFormat('d MMM y').format(DateTime.now());

    return LayoutBuilder(
      builder: (context, bounds) {
        final isMobile = bounds.maxWidth < 860;
        return Scaffold(
          backgroundColor: isDark ? AppColors.darkBackground : AppColors.background,
          appBar: WorkspaceHeader(
            'Reports',
            subtitle: _selectedTimeFilter == 'Day'
                ? dateStr
                : "${DateFormat('d MMM').format(start)} – $dateStr",
            actions: [
              if (isMobile) ...[
                IconButton(
                  icon: const Icon(Icons.send_to_mobile, color: Color(0xFF16A34A)),
                  tooltip: 'Send EOD WhatsApp Digest',
                  onPressed: validBillsCount == 0 || _selectedTimeFilter != 'Day'
                      ? null
                      : () => _showDailyWhatsappDigestDialog(
                          context,
                          ref,
                          settings: settings,
                          totalSales: totalSales,
                          totalBills: validBillsCount,
                          cashCollected: totalCash,
                          upiCollected: totalUpi,
                          creditGiven: totalCredit,
                        ),
                ),
                IconButton(
                  icon: const Icon(Icons.download),
                  tooltip: 'Export Sales (CSV)',
                  onPressed: invoices.isEmpty ? null : () => _exportCsv(context, invoices, start),
                ),
              ] else ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.chat, size: 16),
                  label: const Text('Daily WhatsApp Digest', style: WorkspaceHeader.actionStyle),
                  onPressed: validBillsCount == 0 || _selectedTimeFilter != 'Day'
                      ? null
                      : () => _showDailyWhatsappDigestDialog(
                          context,
                          ref,
                          settings: settings,
                          totalSales: totalSales,
                          totalBills: validBillsCount,
                          cashCollected: totalCash,
                          upiCollected: totalUpi,
                          creditGiven: totalCredit,
                        ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Export CSV', style: WorkspaceHeader.actionStyle),
                  onPressed: invoices.isEmpty ? null : () => _exportCsv(context, invoices, start),
                ),
              ],
            ],
          ),
          body: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              bounds.maxWidth < 680 ? 12 : 24,
              4,
              bounds.maxWidth < 680 ? 12 : 24,
              100,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DropdownButton<String>(
                      value: _selectedReportType,
                      items: [
                        for (final type in _reportTypes)
                          DropdownMenuItem(
                            value: type,
                            child: Text(
                              type,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                      onChanged: (type) => setState(() => _selectedReportType = type!),
                    ),
                    // Filter Pills (Day / Week / Month)
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : AppColors.surfaceSecondary,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                      ),
                      child: Wrap(
                        children: ['Day', 'Week', 'Month'].map((filter) {
                          final isSel = _selectedTimeFilter == filter;
                          return InkWell(
                            onTap: () => setState(() => _selectedTimeFilter = filter),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSel ? AppColors.navActiveBg : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                filter,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                                  color: isSel
                                      ? Colors.white
                                      : (isDark ? AppColors.darkTextSecondary : AppColors.textSecondary),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                Flex(
                  direction: bounds.maxWidth < 540 ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: bounds.maxWidth < 540
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    for (final metric in [
                      ('Total Sales', '₹${NumberFormat('#,##0.00').format(totalSales)}'),
                      ('Total Orders', '$validBillsCount'),
                      ('Avg. Order Value', '₹${NumberFormat('#,##0.00').format(avgOrderValue)}'),
                    ])
                      if (bounds.maxWidth < 540)
                        _buildMetricCard(metric.$1, metric.$2, isDark)
                      else
                        Expanded(child: _buildMetricCard(metric.$1, metric.$2, isDark)),
                  ],
                ),
                const SizedBox(height: 24),

                // Charts Row: Hourly Bar Chart + Payment Methods Donut Chart
                if (isMobile) ...[
                  _buildHourlySalesCard(isDark, hourly),
                  const SizedBox(height: 20),
                  _buildPaymentMethodsCard(totalCash, totalUpi, totalCredit, isDark),
                ] else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: _buildHourlySalesCard(isDark, hourly)),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 2,
                        child: _buildPaymentMethodsCard(totalCash, totalUpi, totalCredit, isDark),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 28),

                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(
                      'Completed Invoices',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${invoices.length} Bills Issued',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (invoices.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                    ),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(Icons.receipt_outlined, size: 44, color: AppColors.textSecondary),
                          const SizedBox(height: 12),
                          Text(
                            'No bills for this period.',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: invoices.length,
                        separatorBuilder: (context, index) =>
                            Divider(height: 1, color: isDark ? AppColors.darkBorder : AppColors.border),
                        itemBuilder: (context, index) {
                          final inv = invoices[index];
                          final timeStr = DateFormat('hh:mm a').format(inv.issuedAt);

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            leading: CircleAvatar(
                              backgroundColor: inv.isVoided
                                  ? Colors.grey.shade300
                                  : AppColors.primary.withValues(alpha: 0.12),
                              child: Icon(
                                inv.isVoided ? Icons.block : Icons.receipt_long,
                                color: inv.isVoided ? Colors.grey : AppColors.primary,
                                size: 18,
                              ),
                            ),
                            title: Row(
                              children: [
                                Text(
                                  inv.invoiceNumber,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                    decoration: inv.isVoided ? TextDecoration.lineThrough : null,
                                    color: inv.isVoided
                                        ? Colors.grey
                                        : (isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isDark ? AppColors.darkSurface : AppColors.surfaceSecondary,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Table ${inv.tableNumber}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (inv.isVoided) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.red.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'VOIDED',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.red,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '$timeStr • ${inv.items.length} items • ${inv.customerName ?? "Guest"}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                                ),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '₹${inv.grandTotal.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    decoration: inv.isVoided ? TextDecoration.lineThrough : null,
                                    color: inv.isVoided
                                        ? Colors.grey
                                        : (isDark ? AppColors.darkTextPrimary : AppColors.textPrimary),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert, size: 18),
                                  onSelected: (val) {
                                    if (val == 'reprint') {
                                      PrinterService.printReceipt(invoice: inv, settings: settings);
                                    } else if (val == 'void' && !inv.isVoided) {
                                      _showVoidDialog(context, ref, inv);
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    const PopupMenuItem(
                                      value: 'reprint',
                                      child: Row(
                                        children: [
                                          Icon(Icons.print, size: 16),
                                          SizedBox(width: 8),
                                          Text('Reprint Bill'),
                                        ],
                                      ),
                                    ),
                                    if (!inv.isVoided &&
                                        ref.read(rolePermissionsProvider).isCapabilityAllowed(
                                              currentStaff.role,
                                              StaffCapability.manageBills,
                                            ))
                                      const PopupMenuItem(
                                        value: 'void',
                                        child: Row(
                                          children: [
                                            Icon(Icons.cancel_outlined, size: 16, color: Colors.red),
                                            SizedBox(width: 8),
                                            Text('Void Bill', style: TextStyle(color: Colors.red)),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMetricCard(String title, String value, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(18),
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
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHourlySalesCard(bool isDark, List<double> hourly) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sales by time • 3-hour intervals',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 160,
            width: double.infinity,
            child: hourly.every((value) => value == 0)
                ? const Center(child: Text('No sales for this period'))
                : CustomPaint(
                    painter: _HourlyBarChartPainter(isDark: isDark, values: hourly),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodsCard(double cash, double upi, double credit, bool isDark) {
    final total = cash + upi + credit;
    final upiPercent = total > 0 ? ((upi / total) * 100).round() : 0;
    final cashPercent = total > 0 ? ((cash / total) * 100).round() : 0;
    final creditPercent = total > 0 ? ((credit / total) * 100).round() : 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Payment Methods',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          if (total == 0)
            const SizedBox(height: 160, child: Center(child: Text('No payments for this period')))
          else
            Wrap(
              spacing: 20,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 100,
                  height: 100,
                  child: CustomPaint(
                    painter: _DonutChartPainter(
                      isDark: isDark,
                      upiRatio: total > 0 ? upi / total : 0,
                      cashRatio: total > 0 ? cash / total : 0,
                      creditRatio: total > 0 ? credit / total : 0,
                    ),
                  ),
                ),
                SizedBox(
                  width: 136,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPaymentLegend(
                        'UPI',
                        '$upiPercent%',
                        isDark ? AppColors.paymentUpiDark : AppColors.paymentUpi,
                        isDark,
                      ),
                      const SizedBox(height: 8),
                      _buildPaymentLegend(
                        'Cash',
                        '$cashPercent%',
                        isDark ? AppColors.paymentCashDark : AppColors.paymentCash,
                        isDark,
                      ),
                      const SizedBox(height: 8),
                      _buildPaymentLegend(
                        'Credit',
                        '$creditPercent%',
                        isDark ? AppColors.terracottaDark : AppColors.primary,
                        isDark,
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPaymentLegend(String title, String percent, Color color, bool isDark) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        Text(
          percent,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  void _exportCsv(BuildContext context, List<Invoice> invoices, DateTime start) {
    final csvData = ExportService.generateDailySalesCsv(
      invoices: invoices,
      date: DateTime.now(),
      startDate: start,
    );
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sales Export (CSV / Excel)'),
        content: SizedBox(width: 600, child: SingleChildScrollView(child: SelectableText(csvData))),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      ),
    );
  }

  void _showDailyWhatsappDigestDialog(
    BuildContext context,
    WidgetRef ref, {
    required RestaurantSettings settings,
    required double totalSales,
    required int totalBills,
    required double cashCollected,
    required double upiCollected,
    required double creditGiven,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Send End-of-Day WhatsApp Summary'),
        content: Text(
          'This will compose a WhatsApp digest with total sales of ₹${totalSales.toStringAsFixed(2)} '
          'across $totalBills bills to ${settings.phone}.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
            onPressed: () async {
              Navigator.pop(ctx);
              await WhatsAppService.sendDailyReportDigest(
                recipientPhone: settings.phone,
                restaurantName: settings.restaurantName,
                totalSales: totalSales,
                totalBills: totalBills,
                cashTotal: cashCollected,
                upiTotal: upiCollected,
                creditTotal: creditGiven,
              );
            },
            child: const Text('Send via WhatsApp', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showVoidDialog(BuildContext context, WidgetRef ref, Invoice invoice) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text('Void Bill: ${invoice.invoiceNumber}?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to void this invoice of ₹${invoice.grandTotal.toStringAsFixed(2)}?\n'
              '${invoice.creditAmount > 0 ? "Customer Khata credit of ₹${invoice.creditAmount.toStringAsFixed(2)} will be reversed." : ""}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason for Voiding',
                hintText: 'e.g. Wrong items entered / Disputed bill',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final reason = reasonController.text.trim().isNotEmpty
                  ? reasonController.text.trim()
                  : 'Voided by Manager';
              Navigator.of(ctx).pop();
              final res = await ref
                  .read(invoicesProvider.notifier)
                  .voidInvoice(invoice.invoiceNumber, reason);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(res.message),
                    backgroundColor: res.success ? Colors.green : Colors.red,
                  ),
                );
              }
            },
            child: const Text('Confirm Void'),
          ),
        ],
      ),
    );
  }
}

// Hourly Bar Chart Painter
class _HourlyBarChartPainter extends CustomPainter {
  final bool isDark;

  final List<double> values;
  _HourlyBarChartPainter({required this.isDark, required this.values});

  @override
  void paint(Canvas canvas, Size size) {
    final peak = values.reduce((a, b) => a > b ? a : b);
    final bars = values.map((v) => peak == 0 ? 0.0 : v / peak).toList();
    final labels = ['00h', '03h', '06h', '09h', '12h', '15h', '18h', '21h'];
    final bottomOffset = 20.0;
    final chartHeight = size.height - bottomOffset;

    final barWidth = 14.0;
    final gap = (size.width - (bars.length * barWidth)) / (bars.length + 1);

    final paintBar = Paint()
      ..color = isDark ? AppColors.terracottaDark : AppColors.primary
      ..style = PaintingStyle.fill;

    final textStyle = TextStyle(
      color: isDark ? AppColors.darkTextSecondary : AppColors.textMuted,
      fontSize: 9,
      fontWeight: FontWeight.w600,
    );

    for (int i = 0; i < bars.length; i++) {
      final x = gap + (i * (barWidth + gap));
      final h = bars[i] * chartHeight;
      final y = chartHeight - h;

      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, barWidth, h), const Radius.circular(4));
      canvas.drawRRect(rect, paintBar);

      // Label
      final span = TextSpan(text: labels[i], style: textStyle);
      final tp = TextPainter(text: span, textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(x + (barWidth / 2) - (tp.width / 2), chartHeight + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _HourlyBarChartPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.values != values;
}

// Donut Chart Painter
class _DonutChartPainter extends CustomPainter {
  final bool isDark;
  final double upiRatio;
  final double cashRatio;
  final double creditRatio;

  _DonutChartPainter({
    required this.isDark,
    required this.upiRatio,
    required this.cashRatio,
    required this.creditRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final strokeWidth = 14.0;

    final rect = Rect.fromCircle(center: center, radius: radius - (strokeWidth / 2));

    double startAngle = -math.pi / 2;

    // UPI Arc
    final upiPaint = Paint()
      ..color = isDark ? AppColors.paymentUpiDark : AppColors.paymentUpi
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    final upiSweep = upiRatio * 2 * math.pi;
    canvas.drawArc(rect, startAngle, upiSweep, false, upiPaint);
    startAngle += upiSweep;

    // Cash Arc
    final cashPaint = Paint()
      ..color = isDark ? AppColors.paymentCashDark : AppColors.paymentCash
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    final cashSweep = cashRatio * 2 * math.pi;
    canvas.drawArc(rect, startAngle, cashSweep, false, cashPaint);
    startAngle += cashSweep;

    // Credit Arc
    final creditPaint = Paint()
      ..color = isDark ? AppColors.terracottaDark : AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    final creditSweep = creditRatio * 2 * math.pi;
    canvas.drawArc(rect, startAngle, creditSweep, false, creditPaint);
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.upiRatio != upiRatio ||
      oldDelegate.cashRatio != cashRatio ||
      oldDelegate.creditRatio != creditRatio;
}
