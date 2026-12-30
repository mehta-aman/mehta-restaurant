import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ledger.dart';
import 'period_controls.dart';
import 'statement_pdf.dart';
import 'statement_native.dart'
    if (dart.library.js_interop) 'statement_web.dart';

class StatementScreen extends StatefulWidget {
  const StatementScreen({
    super.key,
    required this.book,
    required this.vendor,
    required this.restaurant,
    required this.chat,
  });
  final SupplierBook book;
  final Entry vendor;
  final String restaurant;
  final Uri chat;
  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  late SupplierStatement s;
  DateTimeRange? range;
  int generation = 0;
  void selectPeriod(DateTimeRange? value) {
    setState(() {
      range = value;
      s = widget.book.statement(
        widget.vendor,
        value == null ? null : isoDay(value.end),
        value == null ? null : isoDay(value.start),
      );
      failed = false;
      bytes = null;
    });
    prepare();
  }

  Uint8List? bytes;
  bool failed = false, busy = false;
  String get filename =>
      "Supplier-${s.vendor['name'].toString().replaceAll(RegExp(r'[^a-zA-Z0-9\u0900-\u097F-]+'), '-')}-${s.from ?? 'all'}-${s.asOf}.pdf";
  @override
  void initState() {
    super.initState();
    s = widget.book.statement(widget.vendor);
    prepare();
  }

  Future<void> prepare() async {
    final request = ++generation;
    try {
      final pdf = await statementPdf(s, widget.restaurant);
      if (mounted && request == generation) setState(() => bytes = pdf);
    } catch (e) {
      debugPrint('Statement PDF: $e');
      if (mounted && request == generation) setState(() => failed = true);
    }
  }

  void notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  Future<void> export(bool whatsapp) async {
    if (bytes == null || busy) return;
    setState(() => busy = true);
    try {
      if (!whatsapp) {
        await downloadStatement(bytes!, filename);
        return;
      }
      if (await shareStatement(bytes!, filename) || !mounted) return;
      if (kIsWeb) await downloadStatement(bytes!, filename);
      if (!mounted) return;
      final open = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Attach the PDF in WhatsApp'),
          content: Text(
            "This device cannot share the file directly. ${kIsWeb ? 'The PDF download has started.' : 'Save the PDF first.'} Attach $filename as a document in the chat with ${s.vendor['name']} (${s.vendor['phone']}).",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Open WhatsApp'),
            ),
          ],
        ),
      );
      if (open == true && mounted) {
        final uri = widget.chat.replace(
          queryParameters: {
            'text':
                '${widget.restaurant} · Supplier statement · ${s.period}\n${s.summary}',
          },
        );
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
            mounted) {
          notice('Could not open WhatsApp.');
        }
      }
    } catch (_) {
      if (mounted) {
        notice(
          'Could not open the PDF action. Try saving the statement instead.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = bytes != null && !busy;
    return Scaffold(
      appBar: AppBar(title: const Text('Supplier statement')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 64),
              itemCount: s.lines.length + 2,
              itemBuilder: (ctx, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.vendor['name'],
                        style: theme.textTheme.headlineSmall,
                      ),
                      Text("${s.vendor['phone']} · ${s.period}"),
                      const SizedBox(height: 8),
                      SupplierPeriodControls(
                        range: range,
                        busy: busy,
                        selectPeriod: selectPeriod,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 20,
                          runSpacing: 8,
                          children: [
                            for (final item in [
                              ('Opening', s.opening),
                              ('Billed', s.billed),
                              ('Paid', s.paid),
                              ('Closing', s.pending),
                            ])
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.$1),
                                  Text(
                                    formatRupees(item.$2),
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: ready ? () => export(false) : null,
                            icon: const Icon(Icons.download_outlined),
                            label: Text(
                              kIsWeb ? 'Download PDF' : 'Print / Save PDF',
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: ready ? () => export(true) : null,
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('Share on WhatsApp'),
                          ),
                        ],
                      ),
                      if (failed)
                        TextButton(
                          onPressed: () {
                            setState(() => failed = false);
                            prepare();
                          },
                          child: const Text('PDF unavailable · Retry'),
                        )
                      else if (bytes == null)
                        const LinearProgressIndicator()
                      else
                        Text(
                          'Choose WhatsApp in the share menu, then select the supplier.',
                          style: theme.textTheme.bodySmall,
                        ),
                      const SizedBox(height: 20),
                      Text(
                        'Opening balance  ${formatRupees(s.opening)}',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        'Oldest first · Bills before payments on the same date · Cancelled entries excluded',
                        style: theme.textTheme.bodySmall,
                      ),
                      const Divider(),
                      if (s.lines.isEmpty)
                        const Text('No transactions in this period.'),
                    ],
                  );
                }
                if (i > s.lines.length) {
                  return Text(
                    'Closing balance  ${formatRupees(s.pending)}',
                    textAlign: TextAlign.end,
                    style: theme.textTheme.titleMedium,
                  );
                }
                final line = s.lines[i - 1];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat('d MMM yyyy')
                          .format(DateTime.parse(line.date)),
                      style: theme.textTheme.bodySmall,
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(line.title, style: theme.textTheme.titleMedium),
                        Text(
                          "${line.purchase ? '+' : '−'}${formatRupees(line.amount)}",
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: line.purchase
                                ? theme.colorScheme.primary
                                : theme.brightness == Brightness.dark
                                ? Colors.tealAccent
                                : Colors.teal.shade800,
                          ),
                        ),
                      ],
                    ),
                    for (final d in line.details)
                      Text(d, style: theme.textTheme.bodySmall),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'Pending  ${formatRupees(line.pending)}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const Divider(height: 22),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
