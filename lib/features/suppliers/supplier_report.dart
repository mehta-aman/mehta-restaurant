import 'ledger.dart';

class ReportAmounts {
  final int opening, purchases, payments;
  int get closing => opening + purchases - payments;
  const ReportAmounts([
    this.opening = 0,
    this.purchases = 0,
    this.payments = 0,
  ]);
  ReportAmounts operator +(ReportAmounts other) => ReportAmounts(
    opening + other.opening,
    purchases + other.purchases,
    payments + other.payments,
  );
  List<int> get values => [opening, purchases, payments, closing];
  static const labels = [
    'Opening balance',
    'Purchases',
    'Payments',
    'Closing pending',
  ];
}

typedef VendorRow = ({Entry vendor, ReportAmounts amounts});

class SupplierGroup {
  final String name;
  final List<VendorRow> rows;
  late final ReportAmounts total = rows.fold(
    const ReportAmounts(),
    (sum, r) => sum + r.amounts,
  );
  SupplierGroup(this.name, this.rows);
}

class SupplierReport {
  static const grouping =
      'Each supplier is counted once, under its first current category. Cancelled entries are excluded.';
  final String? start;
  final String end;
  String get period => start == null ? 'Through $end' : '$start to $end';
  final List<SupplierGroup> groups = [];
  late final ReportAmounts total = groups.fold(
    const ReportAmounts(),
    (sum, g) => sum + g.total,
  );
  int get count => groups.fold(0, (sum, g) => sum + g.rows.length);
  SupplierReport(SupplierBook book, {this.start, required this.end}) {
    if (start != null && start!.compareTo(end) > 0) {
      throw ArgumentError('Invalid date range');
    }
    final sums = <String, ReportAmounts>{};
    void post(String vendor, Entry e, bool purchase) {
      final date = e['date'] as String;
      if (date.compareTo(end) > 0) return;
      final amount = e['amount'] as int;
      final earlier = start != null && date.compareTo(start!) < 0;
      final change = earlier
          ? ReportAmounts(purchase ? amount : -amount)
          : ReportAmounts(0, purchase ? amount : 0, purchase ? 0 : amount);
      sums[vendor] = (sums[vendor] ?? const ReportAmounts()) + change;
    }

    // Use the active allocations only. The receipt itself would count payment twice.
    for (final bill in book.bills.values.where(book.active)) {
      final vendor = bill['vendor'] as String;
      post(vendor, bill, true);
      for (final payment in (book.payments[bill['id']] ?? <Entry>[]).where(
        book.active,
      )) {
        post(vendor, payment, false);
      }
    }
    final grouped = <String, List<VendorRow>>{};
    for (final v in book.vendors.values) {
      final category = book.vendorCategories(v).firstOrNull ?? 'Uncategorised';
      (grouped[category] ??= []).add((
        vendor: v,
        amounts: sums[v['vendor']] ?? const ReportAmounts(),
      ));
    }
    for (final category in {...book.groups, ...grouped.keys}) {
      final rows = grouped[category];
      if (rows == null) continue;
      rows.sort(
        (a, b) => a.vendor['name'].toString().toLowerCase().compareTo(
          b.vendor['name'].toString().toLowerCase(),
        ),
      );
      groups.add(SupplierGroup(category, rows));
    }
  }
}
