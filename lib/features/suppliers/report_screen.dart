import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ledger.dart';
import 'period_controls.dart';
import 'report_pdf.dart';
import 'supplier_report.dart';
import 'statement_native.dart'
    if (dart.library.js_interop) 'statement_web.dart';

class SupplierReportScreen extends StatefulWidget {
  final SupplierBook book;
  final String restaurant;
  const SupplierReportScreen({
    super.key,
    required this.book,
    required this.restaurant,
  });
  @override
  State<SupplierReportScreen> createState() => _SupplierReportScreenState();
}

class _SupplierReportScreenState extends State<SupplierReportScreen> {
  DateTimeRange? range;
  bool busy = false;
  late SupplierReport report = SupplierReport(
    widget.book,
    end: isoDay(DateTime.now()),
  );
  void selectPeriod(DateTimeRange? value) {
    setState(() {
      range = value;
      report = SupplierReport(
        widget.book,
        start: value == null ? null : isoDay(value.start),
        end: isoDay(value?.end ?? DateTime.now()),
      );
    });
  }

  Future<void> download() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = await supplierReportPdf(report, widget.restaurant);
      if (mounted) {
        await downloadStatement(
          bytes,
          'Supplier-report-${report.start ?? "all"}-${report.end}.pdf',
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save the PDF. Please retry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget amounts(ReportAmounts totals, {bool emphasis = false}) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth >= 660
            ? 4
            : box.maxWidth >= 235
            ? 2
            : 1;
        return Wrap(
          runSpacing: 10,
          children: [
            for (var i = 0; i < 4; i++)
              SizedBox(
                width: box.maxWidth / cols,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ReportAmounts.labels[i],
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      formatRupees(totals.values[i]),
                      style:
                          (emphasis
                                  ? theme.textTheme.titleMedium
                                  : theme.textTheme.bodyMedium)
                              ?.copyWith(
                                fontWeight: i == 3 || emphasis
                                    ? FontWeight.bold
                                    : FontWeight.w500,
                                color: i == 3
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Supplier category report')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 60),
              children: [
                Text(report.period, style: theme.textTheme.titleMedium),
                SupplierPeriodControls(
                  range: range,
                  busy: busy,
                  selectPeriod: selectPeriod,
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'All suppliers (${report.count})',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      amounts(report.total, emphasis: true),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: busy || report.count == 0 ? null : download,
                    icon: const Icon(Icons.download_outlined),
                    label: Text(
                      busy
                          ? 'Preparing PDF…'
                          : kIsWeb
                          ? 'Download PDF'
                          : 'Print / Save PDF',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(SupplierReport.grouping, style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                if (report.groups.isEmpty)
                  const Text('No supplier accounts yet.'),
                for (final group in report.groups)
                  Card(
                    child: ExpansionTile(
                      key: PageStorageKey(group.name),
                      title: Text(
                        '${group.name} (${group.rows.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: amounts(group.total),
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      children: [
                        for (final row in group.rows) ...[
                          const Divider(height: 24),
                          Text(
                            row.vendor['name'],
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            row.vendor['phone'] ?? '',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          amounts(row.amounts),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
