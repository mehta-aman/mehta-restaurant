import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'ledger.dart';
import 'supplier_report.dart';

Future<Uint8List> supplierReportPdf(
  SupplierReport report,
  String restaurant,
) async {
  final normal = pw.Font.ttf(
    await rootBundle.load('assets/fonts/hind/Hind-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/hind/Hind-SemiBold.ttf'),
  );
  const wine = PdfColor.fromInt(0xff782f43),
      ink = PdfColor.fromInt(0xff332b36),
      tint = PdfColor.fromInt(0xfff6efec),
      green = PdfColor.fromInt(0xff126551);
  final doc = pw.Document(
    title: 'Supplier category report - ${report.period}',
    author: restaurant,
  );
  pw.Widget txt(
    String text, {
    bool strong = false,
    double size = 10,
    PdfColor color = ink,
    bool right = false,
  }) => pw.Text(
    text,
    style: pw.TextStyle(
      font: strong ? bold : normal,
      fontSize: size,
      color: color,
    ),
    textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
  );
  final rows = <pw.TableRow>[];
  void row(
    String category,
    String label,
    ReportAmounts? amounts, {
    bool subtotal = false,
    bool grand = false,
  }) {
    final header = amounts == null;
    final dark = header || grand;
    final cells = [
      category,
      label,
      ...header ? ReportAmounts.labels : amounts.values.map(formatRupees),
    ];
    rows.add(
      pw.TableRow(
        repeat: header,
        decoration: pw.BoxDecoration(
          color: dark
              ? wine
              : subtotal
              ? tint
              : PdfColors.white,
          border: const pw.Border(
            bottom: pw.BorderSide(width: 0.4, color: PdfColors.grey300),
          ),
        ),
        children: [
          for (var i = 0; i < cells.length; i++)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              child: txt(
                cells[i],
                strong: dark || subtotal || i == 5,
                right: i >= 2,
                color: dark
                    ? PdfColors.white
                    : i == 4
                    ? green
                    : i == 5
                    ? wine
                    : ink,
              ),
            ),
        ],
      ),
    );
  }

  row('Category', 'Supplier', null);
  for (final g in report.groups) {
    for (final r in g.rows) {
      row(g.name, "${r.vendor['name']}\n${r.vendor['phone'] ?? ''}", r.amounts);
    }
    row(g.name, 'Subtotal (${g.rows.length})', g.total, subtotal: true);
  }
  row(
    'All categories',
    'Grand total (${report.count})',
    report.total,
    grand: true,
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(30),
      maxPages: rows.length + 5,
      header: (c) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 12),
        child: pw.Row(
          children: [
            pw.Expanded(
              child: txt(restaurant, strong: true, color: wine, size: 15),
            ),
            txt(report.period, strong: true),
          ],
        ),
      ),
      footer: (c) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            txt(
              'Supplier category report   ·   ${report.count} suppliers',
              size: 9,
            ),
            txt('Page ${c.pageNumber} of ${c.pagesCount}', size: 9),
          ],
        ),
      ),
      build: (c) => [
        txt('Supplier category report', size: 20, strong: true),
        txt(SupplierReport.grouping, size: 9),
        pw.SizedBox(height: 10),
        pw.Container(
          color: tint,
          padding: const pw.EdgeInsets.all(12),
          child: pw.Row(
            children: [
              for (var i = 0; i < 4; i++)
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      txt(ReportAmounts.labels[i]),
                      txt(
                        formatRupees(report.total.values[i]),
                        size: 15,
                        strong: true,
                        color: i == 3
                            ? wine
                            : i == 2
                            ? green
                            : ink,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(1),
            1: pw.FlexColumnWidth(1.45),
            2: pw.FixedColumnWidth(113),
            3: pw.FixedColumnWidth(113),
            4: pw.FixedColumnWidth(113),
            5: pw.FixedColumnWidth(113),
          },
          children: rows,
        ),
      ],
    ),
  );
  return doc.save();
}
