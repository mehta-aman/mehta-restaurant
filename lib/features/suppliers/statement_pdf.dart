import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'ledger.dart';

Future<Uint8List> statementPdf(SupplierStatement s, String restaurant) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/hind/Hind-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/hind/Hind-SemiBold.ttf'),
  );
  final doc = pw.Document(
    title: 'Supplier statement - ${s.vendor['name']}',
    author: restaurant,
  );
  const ink = PdfColor.fromInt(0xff342637),
      accent = PdfColor.fromInt(0xff782f43),
      green = PdfColor.fromInt(0xff126551),
      muted = PdfColor.fromInt(0xff605e68),
      tint = PdfColor.fromInt(0xfff6f2ee);
  pw.Widget text(
    String value, {
    double size = 10,
    bool strong = false,
    PdfColor color = ink,
    bool right = false,
  }) => pw.Text(
    value,
    textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
    style: pw.TextStyle(
      font: strong ? bold : regular,
      fontSize: size,
      color: color,
    ),
  );
  pw.TableRow row(
    List<String> values, {
    bool heading = false,
    bool detail = false,
    bool alternate = false,
  }) => pw.TableRow(
    repeat: heading,
    decoration: pw.BoxDecoration(
      color: heading
          ? accent
          : alternate
          ? tint
          : PdfColors.white,
    ),
    children: [
      for (var i = 0; i < values.length; i++)
        pw.Padding(
          padding: pw.EdgeInsets.fromLTRB(5, detail ? 0 : 6, 5, detail ? 3 : 5),
          child: text(
            values[i],
            right: i >= 2,
            strong: heading || i == 4,
            color: heading
                ? PdfColors.white
                : detail
                ? muted
                : i == 3
                ? green
                : ink,
            size: detail ? 8.5 : 9,
          ),
        ),
    ],
  );
  final rows = <pw.TableRow>[
    row(['Date', 'Transaction', 'Billed', 'Paid', 'Pending'], heading: true),
  ];
  for (var i = 0; i < s.lines.length; i++) {
    final l = s.lines[i];
    rows.add(
      row([
        l.date,
        [l.title, ...l.details.take(3)].join('\n'),
        l.purchase ? formatRupees(l.amount) : '',
        l.purchase ? '' : formatRupees(l.amount),
        formatRupees(l.pending),
      ], alternate: i.isOdd),
    );
    for (final d in l.details.skip(3)) {
      rows.add(row(['', d, '', '', ''], detail: true, alternate: i.isOdd));
    }
  }
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(34),
      maxPages: rows.length + 5,
      header: (c) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: text(restaurant, strong: true, color: accent, size: 14),
            ),
            text(
              'SUPPLIER STATEMENT    /    ${s.period}',
              color: muted,
              size: 9,
            ),
          ],
        ),
      ),
      footer: (c) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(child: text(s.vendor['name'], size: 9, color: muted)),
            text(
              'Page ${c.pageNumber} of ${c.pagesCount}',
              size: 9,
              color: muted,
            ),
          ],
        ),
      ),
      build: (c) => [
        text(s.vendor['name'], strong: true, size: 21),
        text(
          "${s.vendor['phone']}   ·   ${extractVendorGroups(s.vendor).join(', ')}",
          color: muted,
        ),
        pw.SizedBox(height: 14),
        pw.Container(
          color: tint,
          padding: const pw.EdgeInsets.all(12),
          child: pw.Row(
            children: [
              for (final item in [
                ('Opening balance', s.opening, ink),
                ('Total billed', s.billed, ink),
                ('Total paid', s.paid, green),
                ('Closing balance', s.pending, accent),
              ])
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      text(item.$1, color: muted, size: 9),
                      text(
                        formatRupees(item.$2),
                        color: item.$3,
                        strong: true,
                        size: 13,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),
        text(
          'Posted transactions only  ·  Bills before payments on the same date  ·  Cancelled entries excluded',
          size: 9,
          color: muted,
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          columnWidths: const {
            0: pw.FixedColumnWidth(66),
            1: pw.FlexColumnWidth(),
            2: pw.FixedColumnWidth(90),
            3: pw.FixedColumnWidth(90),
            4: pw.FixedColumnWidth(98),
          },
          children: rows,
        ),
        if (s.lines.isEmpty)
          text(
            'No transactions in this period. The opening balance carries forward.',
          ),
      ],
    ),
  );
  return doc.save();
}
