import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/supabase_service.dart';

typedef Entry = Map<String, dynamic>;

const categories = [
  'Milk / Dairy',
  'Dal',
  'Besan',
  'Grocery',
  'Cold drinks',
  'Biscuits',
  'Gajak',
];

const methods = ['Cash', 'UPI', 'Bank transfer', 'Cheque'];

final _amountPattern = RegExp(r'^\d{1,9}(\.\d{1,2})?$');
final _phonePattern = RegExp(r'^\+?\d{7,15}$');
final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Parses a rupee string (e.g. "500", "1,250.5", "12.34") into integer paise.
/// Returns 0 if the input is invalid or non-positive.
int paise(String value) {
  final cleaned = value.trim().replaceAll(',', '').replaceAll(' ', '');
  if (!_amountPattern.hasMatch(cleaned)) return 0;
  final parts = cleaned.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

// Fixed-point thousandths for weights and volumes. Round each line half up.
int lineAmount(String quantity, int rate) {
  final q = quantity.trim();
  if (!RegExp(r'^\d{1,7}(\.\d{1,3})?$').hasMatch(q) || rate <= 0) return 0;
  final parts = q.split('.');
  final units = int.parse(parts.first);
  final fraction = parts.length == 1
      ? 0
      : int.parse(parts.last.padRight(3, '0'));
  if (units > 99999999999 ~/ rate) return 0;
  final value = units * rate + (fraction * rate + 500) ~/ 1000;
  return value > 99999999999 ? 0 : value;
}

List<Entry> productsOf(Entry? v) =>
    (v?['products'] as List? ?? const []).cast<Entry>();
List<Entry> itemsOf(Entry b) => (b['items'] as List? ?? const []).cast<Entry>();

String? validateProducts(Entry e, bool bill) {
  final rows = bill ? itemsOf(e) : productsOf(e);
  if (rows.length > 100) return 'Use up to 100 products.';
  var sum = 0;
  final seen = <String>{};
  for (final row in rows) {
    final name = row['name'], unit = row['unit'], rate = row['rate'];
    if (name is! String ||
        name.trim().isEmpty ||
        unit is! String ||
        unit.trim().isEmpty ||
        name.length > 80 ||
        unit.length > 80) {
      return 'Enter a product name and unit.';
    }
    if (rate is! int || rate < 0 || rate > 99999999999) {
      return 'Invalid unit rate.';
    }
    if (!bill && !seen.add([name, unit].join('|').toLowerCase())) {
      return 'Duplicate product and unit.';
    }
    if (bill) {
      final total = lineAmount(row['quantity']?.toString() ?? '', rate);
      if (total == 0 || row['amount'] != total) {
        return 'Check the quantity and rate for $name.';
      }
      sum += total;
    }
  }
  if (bill &&
      e.containsKey('items') &&
      (rows.isEmpty || sum != e['amount'] || sum > 99999999999)) {
    return 'Check the bill total.';
  }
  return null;
}

/// Normalizes a phone string by removing spaces, dashes, and parentheses.
String normalizePhone(String phone) =>
    phone.trim().replaceAll(RegExp(r'[\s()-]'), '');

/// Formats integer paise as Indian Rupees (e.g. ₹1,250.50).
String formatRupees(int paiseAmount) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
).format(paiseAmount / 100);

/// Formats a DateTime as ISO date string yyyy-MM-dd.
String isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Extracts unique, ordered category names from a vendor entry.
/// Supports both new multi-category `'groups'` lists and legacy single `'group'`.
List<String> extractVendorGroups(Entry v) {
  final seen = <String>{};
  final result = <String>[];
  void addName(dynamic raw) {
    final name = raw?.toString().trim() ?? '';
    if (name.isEmpty) return;
    if (seen.add(name.toLowerCase())) {
      result.add(name);
    }
  }

  final rawGroups = v['groups'];
  if (rawGroups is List && rawGroups.isNotEmpty) {
    for (final item in rawGroups) {
      addName(item);
    }
  } else {
    addName(v['group']);
  }
  return result;
}

class SupplierBook {
  final List<Entry> entries;
  final groups = [...categories];
  final vendors = <String, Entry>{};
  final bills = <String, Entry>{};
  final billOrder = <String, int>{};
  final payments = <String, List<Entry>>{};
  final voids = <String, Entry>{};

  final directPayments = <String, Entry>{};

  Iterable<Entry> directParts(String vendor) => payments.values
      .expand((list) => list)
      .where(
        (p) =>
            p['accountPayment'] != null &&
            active(p) &&
            bills[p['bill']]?['vendor'] == vendor,
      );

  // Legacy shares could be reversed individually. Use only money still posted.
  List<Entry> accountReceipts(String vendor) {
    final totals = <String, int>{};
    for (final p in directParts(vendor)) {
      final id = p['accountPayment'] as String;
      totals[id] = (totals[id] ?? 0) + (p['amount'] as int);
    }
    return [
      for (final receipt in directPayments.values)
        if (receipt['vendor'] == vendor && totals.containsKey(receipt['id']))
          {...receipt, 'amount': totals[receipt['id']]},
    ];
  }

  int _capacity(Entry b) =>
      pending(b) +
      (payments[b['id']] ?? <Entry>[])
          .where((p) => p['accountPayment'] != null && active(p))
          .fold<int>(0, (n, p) => n + (p['amount'] as int));

  // Each payment date must have enough eligible purchases for all receipts up to that date.
  int editLimit(Entry old, String date) {
    final vendor = old['vendor'] as String;
    final rest = accountReceipts(vendor)
        .where((r) => r['id'] != old['id'])
        .toList();
    var limit = 99999999999;
    for (final cutoff in {
      date,
      for (final r in rest)
        if (r['date'].compareTo(date) > 0) r['date'] as String,
    }) {
      final capacity = invoices(vendor)
          .where((b) => b['date'].compareTo(cutoff) <= 0)
          .fold<int>(0, (n, b) => n + _capacity(b));
      final committed = rest
          .where((r) => r['date'].compareTo(cutoff) <= 0)
          .fold<int>(0, (n, r) => n + (r['amount'] as int));
      if (capacity - committed < limit) limit = capacity - committed;
    }
    return limit;
  }

  List<Entry>? redistribution(Entry change) {
    final vendor = change['vendor'] as String;
    final receipts = accountReceipts(vendor);
    final idx = receipts.indexWhere((r) => r['id'] == change['target']);
    if (idx < 0) return null;
    if (change['kind'] == 'delete_account_payment') {
      receipts.removeAt(idx);
    } else {
      receipts[idx] = {...receipts[idx], ...change, 'id': change['target']};
    }
    receipts.sort((a, b) {
      final byDate = a['date'].compareTo(b['date']) as int;
      return byDate != 0 ? byDate : (a['order'] as int).compareTo(b['order']);
    });
    final open = sortedInvoices(vendor).reversed.where(active).toList();
    final free = [for (final b in open) _capacity(b)];
    var i = 0;
    final result = <Entry>[];
    for (final r in receipts) {
      var amount = r['amount'] as int;
      while (amount > 0) {
        while (i < free.length && free[i] == 0) {
          i++;
        }
        if (i == open.length || open[i]['date'].compareTo(r['date']) > 0) {
          return null;
        }
        final part = amount < free[i] ? amount : free[i];
        result.add({
          'kind': 'payment',
          'bill': open[i]['id'],
          'accountPayment': r['id'],
          'method': r['method'],
          'date': r['date'],
          'note': r['note'],
          'amount': part,
        });
        free[i] -= part;
        amount -= part;
      }
    }
    return result;
  }

  SupplierBook(this.entries) {
    for (int i = 0; i < entries.length; i++) {
      final e = entries[i];
      switch (e['kind']) {
        case 'category':
          final name = e['name']?.toString().trim() ?? '';
          if (name.isNotEmpty &&
              !groups.any((g) => g.toLowerCase() == name.toLowerCase())) {
            groups.add(name);
          }
        case 'rename':
        case 'delete':
          final old = e['old']?.toString() ?? '';
          final newName = e['name']?.toString().trim();
          final isRename = e['kind'] == 'rename';
          final idx = groups.indexOf(old);
          if (isRename) {
            if (idx != -1 && newName != null && newName.isNotEmpty) {
              groups[idx] = newName;
            }
          } else {
            groups.remove(old);
          }
          vendors.updateAll((id, v) {
            final current = extractVendorGroups(v);
            if (!current.contains(old)) return v;
            final updated = <String>[];
            final seen = <String>{};
            void push(String val) {
              if (val.isNotEmpty && seen.add(val.toLowerCase())) {
                updated.add(val);
              }
            }

            for (final c in current) {
              if (c == old) {
                if (isRename && newName != null && newName.isNotEmpty) {
                  push(newName);
                }
              } else {
                push(c);
              }
            }
            if (!isRename &&
                updated.isEmpty &&
                newName != null &&
                newName.isNotEmpty) {
              push(newName);
            }
            return {
              ...v,
              'groups': updated,
              'group': updated.isEmpty ? '' : updated.first,
            };
          });
        case 'vendor':
          final normalizedGroups = extractVendorGroups(e);
          vendors[e['vendor']] = {
            ...e,
            'groups': normalizedGroups,
            'group': normalizedGroups.isEmpty ? '' : normalizedGroups.first,
          };
        case 'bill':
          bills[e['id']] = e;
          billOrder[e['id']] = i;
        case 'payment':
          (payments[e['bill']] ??= []).add(e);
        case 'account_payment':
          directPayments[e['id']] = {...e, 'order': i};
        case 'edit_account_payment':
          directPayments[e['target']] = {
            ...e,
            'id': e['target'],
            'order': directPayments[e['target']]!['order'],
          };
        case 'delete_account_payment':
          directPayments.remove(e['target']);
        case 'edit_bill':
          bills[e['target']] = {...e, 'id': e['target'], 'kind': 'bill'};
        case 'edit_payment':
          final list = payments[e['bill']]!;
          final index = list.indexWhere((p) => p['id'] == e['target']);
          list[index] = {
            ...list[index],
            ...e,
            'id': e['target'],
            'kind': 'payment',
          };
        case 'void':
          voids[e['target']] = e;
          if (e['includePayments'] == true) {
            for (final p in payments[e['target']] ?? <Entry>[]) {
              voids.putIfAbsent(p['id'], () => e);
            }
          }
      }
    }
  }

  /// Returns all category names assigned to a vendor.
  List<String> vendorCategories(Entry v) => extractVendorGroups(v);

  /// Vendors belonging to [group] (includes multi-category vendors).
  Iterable<Entry> members(String group) =>
      vendors.values.where((v) => extractVendorGroups(v).contains(group));

  /// Vendors whose *only* category is [group] (must be reassigned on delete).
  Iterable<Entry> exclusiveMembers(String group) => vendors.values.where((v) {
    final cats = extractVendorGroups(v);
    return cats.length == 1 && cats.first == group;
  });

  /// Total pending balance (in paise) across all vendors in [group].
  int pendingForCategory(String group) =>
      members(group)
          .fold<int>(0, (sum, v) => sum + balance(v['vendor'] as String));

  bool active(Entry e) => !voids.containsKey(e['id']);

  int paid(Entry b) => (payments[b['id']] ?? <Entry>[])
      .where(active)
      .fold<int>(0, (s, e) => s + (e['amount'] as int));

  int pending(Entry b) => active(b) ? (b['amount'] as int) - paid(b) : 0;

  bool isOverdue(Entry b, [String? today]) {
    final due = b['due']?.toString();
    if (due == null || due.isEmpty) return false;
    return pending(b) > 0 && due.compareTo(today ?? isoDay(DateTime.now())) < 0;
  }

  Iterable<Entry> invoices(String vendor) =>
      bills.values.where((b) => b['vendor'] == vendor);

  List<Entry> sortedInvoices(String vendor) {
    final list = invoices(vendor).toList();
    list.sort((a, b) {
      final dateCompare = (b['date'] ?? '').toString().compareTo(
        (a['date'] ?? '').toString(),
      );
      if (dateCompare != 0) return dateCompare;
      return (billOrder[b['id']] ?? 0).compareTo(billOrder[a['id']] ?? 0);
    });
    return list;
  }

  // Same-day bills use original posting order, even after an edit.
  Iterable<({Entry bill, int amount})> allocate(
    String vendor,
    String date,
    int amount,
  ) sync* {
    var remaining = amount;
    for (final b in sortedInvoices(vendor).reversed) {
      if (remaining <= 0 || b['date'].compareTo(date) > 0) break;
      final due = pending(b);
      if (due <= 0) continue;
      final applied = remaining < due ? remaining : due;
      yield (bill: b, amount: applied);
      remaining -= applied;
    }
  }

  int eligible(String vendor, String date) =>
      invoices(vendor)
          .where((b) => b['date'].compareTo(date) <= 0)
          .fold<int>(0, (sum, b) => sum + pending(b));

  int balance(String vendor) =>
      invoices(vendor).fold(0, (s, b) => s + pending(b));

  int overdueBalance(String vendor, [String? today]) =>
      invoices(vendor)
          .where((b) => isOverdue(b, today))
          .fold(0, (s, b) => s + pending(b));

  int pendingBillCount(String vendor) =>
      invoices(vendor).where((b) => pending(b) > 0).length;

  SupplierStatement statement(Entry v, [String? today, String? from]) {
    final vendor = v['vendor'] as String;
    final asOf = today ?? isoDay(DateTime.now());
    if (from != null && from.compareTo(asOf) > 0) {
      throw ArgumentError('Start date must not follow end date.');
    }
    final events =
        <({Entry entry, bool purchase, String title, List<String> details})>[];
    final order = <String, int>{};
    for (var i = 0; i < entries.length; i++) {
      final id = entries[i]['id'];
      if (id is String) order[id] = i;
    }
    final shares = <String, List<String>>{};
    for (final b in sortedInvoices(vendor).reversed.where(active)) {
      if (b['date'].compareTo(asOf) > 0) continue;
      final posted = (payments[b['id']] ?? <Entry>[]).where(
        (p) => active(p) && p['date'].compareTo(asOf) <= 0,
      );
      final overdue =
          b['due'] != null &&
          b['due'].compareTo(asOf) < 0 &&
          posted.fold<int>(0, (sum, p) => sum + (p['amount'] as int)) <
              b['amount'];
      events.add((
        entry: b,
        purchase: true,
        title: "Bill ${b['name']}",
        details: [
          if (b['due'] != null) "Due ${b['due']}${overdue ? ' · Overdue' : ''}",
          if ((b['note'] ?? '').isNotEmpty) b['note'],
          for (final item in itemsOf(b))
            "${item['name']} · ${item['quantity']} ${item['unit']} × ${formatRupees(item['rate'])} = ${formatRupees(item['amount'])}",
        ],
      ));
      for (final p in posted) {
        final receipt = p['accountPayment'];
        if (receipt != null) {
          (shares[receipt] ??= []).add(
            "Bill ${b['name']} · ${formatRupees(p['amount'])}",
          );
        } else {
          events.add((
            entry: p,
            purchase: false,
            title: "Payment · ${p['method'] ?? ''}",
            details: [
              "Bill ${b['name']}",
              if ((p['note'] ?? '').isNotEmpty) p['note'],
            ],
          ));
        }
      }
    }
    for (final r in accountReceipts(vendor)) {
      events.add((
        entry: r,
        purchase: false,
        title: "Direct payment · ${r['method']}",
        details: [
          if ((r['note'] ?? '').isNotEmpty) r['note'],
          ...shares[r['id']] ?? <String>[],
        ],
      ));
    }
    events.sort((a, b) {
      final cmp = a.entry['date'].compareTo(b.entry['date']) as int;
      if (cmp != 0) return cmp;
      if (a.purchase != b.purchase) return a.purchase ? -1 : 1;
      return (order[a.entry['id']] ?? 0).compareTo(order[b.entry['id']] ?? 0);
    });
    var billed = 0, paid = 0, opening = 0;
    final lines = <StatementLine>[];
    for (final event in events) {
      final date = event.entry['date'] as String;
      if (date.compareTo(asOf) > 0) break;
      final amount = event.entry['amount'] as int;
      if (from != null && date.compareTo(from) < 0) {
        opening += event.purchase ? amount : -amount;
        continue;
      }
      if (event.purchase) {
        billed += amount;
      } else {
        paid += amount;
      }
      lines.add(
        StatementLine(
          date: event.entry['date'],
          title: event.title,
          details: event.details,
          purchase: event.purchase,
          amount: amount,
          pending: opening + billed - paid,
        ),
      );
    }
    return SupplierStatement(
      vendor: v,
      asOf: asOf,
      from: from,
      opening: opening,
      lines: lines,
      billed: billed,
      paid: paid,
    );
  }

  String statementText(Entry v, [String? today]) => statement(v, today).text;
  String? validate(Entry e, {String? today}) {
    final editing = e['kind'] == 'edit_bill' || e['kind'] == 'edit_payment';
    final kind = editing ? e['kind'].substring(5) : e['kind']?.toString();
    if (editing && e.containsKey('initialPayment')) {
      return 'Edit payments separately.';
    }
    final name = (e['name'] ?? '').toString().trim();
    final nameLower = name.toLowerCase();
    final todayStr = today ?? isoDay(DateTime.now());

    switch (kind) {
      case 'delete':
        final old = e['old']?.toString() ?? '';
        if (!groups.contains(old)) return 'Category no longer exists.';
        final needsMove = exclusiveMembers(old).isNotEmpty;
        final dest = e['name']?.toString();
        if (needsMove) {
          if (dest == null || !groups.contains(dest) || dest == old) {
            return 'Choose a different category for suppliers that only use this one.';
          }
        } else if (dest != null &&
            dest.isNotEmpty &&
            (!groups.contains(dest) || dest == old)) {
          return 'Choose a valid destination category.';
        }
      case 'rename':
      case 'category':
        final old = e['old']?.toString();
        if (kind == 'rename' && !groups.contains(old)) {
          return 'Category no longer exists.';
        }
        if (name.isEmpty) {
          return 'Enter a category name.';
        }
        if (groups.any(
          (g) =>
              (kind == 'category' || g != old) && g.toLowerCase() == nameLower,
        )) {
          return 'Category already exists.';
        }
      case 'vendor':
        final productError = validateProducts(e, false);
        if (productError != null) return productError;
        if (name.isEmpty) return 'Enter a supplier name.';
        final phone = normalizePhone(e['phone']?.toString() ?? '');
        if (!_phonePattern.hasMatch(phone)) {
          return 'Enter 7–15 digits, optionally starting with +.';
        }
        final selectedGroups = extractVendorGroups(e);
        if (selectedGroups.isEmpty) {
          return 'Select at least one category.';
        }
        for (final g in selectedGroups) {
          if (!groups.contains(g)) {
            return 'Category "$g" no longer exists. Refresh and try again.';
          }
        }
        if (vendors.values.any(
          (v) =>
              v['vendor'] != e['vendor'] &&
              normalizePhone(v['phone']?.toString() ?? '') == phone &&
              (v['name']?.toString().trim().toLowerCase() ?? '') == nameLower,
        )) {
          return 'Supplier already exists with the same name and phone.';
        }
      case 'bill':
        final first = e['initialPayment'];
        if (first != null) {
          if (first is! Entry ||
              first['id'] is! String ||
              first['id'] == e['id'] ||
              entries.any((row) => row['id'] == first['id'])) {
            return 'Invalid payment ID.';
          }
          if (first['amount'] is! int ||
              first['amount'] <= 0 ||
              e['amount'] is! int ||
              first['amount'] > e['amount']) {
            return 'Enter a payment within the bill total.';
          }
          if (!methods.contains(first['method'])) {
            return 'Choose a valid payment method.';
          }
        }
        final itemError = validateProducts(e, true);
        if (itemError != null) return itemError;
        final vendorId = e['vendor']?.toString() ?? '';
        if (!vendors.containsKey(vendorId)) {
          return 'Supplier no longer exists. Refresh and try again.';
        }
        if (editing) {
          final old = bills[e['target']];
          if (old == null || old['vendor'] != vendorId || !active(old)) {
            return 'Bill is no longer available.';
          }
          if (e['amount'] is! int || e['amount'] < paid(old)) {
            return 'Reduce or delete linked payments before lowering the bill below the amount paid.';
          }
          if ((payments[old['id']] ?? <Entry>[])
              .where(active)
              .any((p) => p['date'].compareTo(e['date'] ?? '') < 0)) {
            return 'Bill date cannot be after a linked payment.';
          }
        }
        if (name.isEmpty) return 'Enter a bill number or reference.';
        if (invoices(vendorId)
            .where((b) => active(b) && (!editing || b['id'] != e['target']))
            .any(
              (b) =>
                  (b['name']?.toString().trim().toLowerCase() ?? '') ==
                  nameLower,
            )) {
          return 'Bill number already used for this supplier.';
        }
        final billDate = e['date']?.toString() ?? '';
        if (!_datePattern.hasMatch(billDate)) {
          return 'Choose a valid bill date.';
        }
        if (billDate.compareTo(todayStr) > 0) {
          return 'Bill date cannot be in the future.';
        }
        final due = e['due']?.toString();
        if (due != null && due.isNotEmpty) {
          if (!_datePattern.hasMatch(due)) {
            return 'Choose a valid due date.';
          }
          if (due.compareTo(billDate) < 0) {
            return 'Due date is before the bill date.';
          }
        }
      case 'delete_account_payment':
        if ((e['note'] ?? '').trim().isEmpty) return 'Enter a reason.';
        if (!vendors.containsKey(e['vendor']) || redistribution(e) == null) {
          return 'Payment no longer available.';
        }
      case 'edit_account_payment':
      case 'account_payment':
        final vendor = e['vendor'];
        if (!vendors.containsKey(vendor)) return 'Supplier not found.';
        final date = e['date']?.toString() ?? '';
        if (!_datePattern.hasMatch(date) || date.compareTo(todayStr) > 0) {
          return 'Choose a valid payment date.';
        }
        if (!methods.contains(e['method'])) return 'Choose a payment method.';
        final amount = e['amount'];
        if (amount is! int || amount <= 0 || amount > 99999999999) {
          return 'Enter a positive payment amount.';
        }
        if (kind == 'edit_account_payment') {
          if (redistribution(e) == null) {
            return 'Payment exceeds the balance eligible on this date.';
          }
        } else if (amount > eligible(vendor, date)) {
          return 'Payment exceeds the balance eligible on this date.';
        }
      case 'payment':
        final billId = e['bill']?.toString() ?? '';
        final b = bills[billId];
        if (b == null) {
          return 'Bill not found. Refresh and try again.';
        }
        if (!active(b)) {
          return 'Cannot record a payment on a voided bill.';
        }
        final amount = e['amount'];
        if (amount is! int || amount <= 0) {
          return 'Enter a positive amount with up to two decimal places.';
        }
        var available = pending(b);
        if (editing) {
          final old = payments[billId]
              ?.where((p) => p['id'] == e['target'])
              .firstOrNull;
          if (old == null || !active(old)) {
            return 'Payment is no longer available.';
          }
          if (old['accountPayment'] != null) {
            return 'Edit the direct payment in the supplier account.';
          }
          available += old['amount'] as int;
        }
        if (amount > available) {
          return 'Payment exceeds the outstanding balance.';
        }
        final method = e['method']?.toString() ?? '';
        if (!methods.contains(method)) {
          return 'Choose a valid payment method.';
        }
        final payDate = e['date']?.toString() ?? '';
        if (!_datePattern.hasMatch(payDate)) {
          return 'Choose a valid payment date.';
        }
        if (payDate.compareTo(todayStr) > 0) {
          return 'Payment date cannot be in the future.';
        }
        if (payDate.compareTo(b['date']?.toString() ?? '') < 0) {
          return 'Payment date is before the bill date.';
        }
      case 'void':
        final targetId = e['target']?.toString() ?? '';
        final b = bills[targetId];
        Entry? target = b;
        if (target == null) {
          for (final list in payments.values) {
            for (final p in list) {
              if (p['id'] == targetId) {
                target = p;
                break;
              }
            }
            if (target != null) break;
          }
        }
        if (target == null) {
          return 'Entry no longer exists. Refresh and try again.';
        }
        if (target['accountPayment'] != null ||
            (b != null &&
                (payments[targetId] ?? <Entry>[]).any(
                  (p) => active(p) && p['accountPayment'] != null,
                ))) {
          return 'Edit or delete the direct payment in the supplier account first.';
        }
        if (!active(target)) {
          return 'This entry has already been cancelled.';
        }
        if (b != null && paid(b) > 0 && e['includePayments'] != true) {
          return 'Reverse the payments first.';
        }
        if ((e['note']?.toString().trim() ?? '').isEmpty) {
          return 'Enter a reason for this correction.';
        }
    }
    if (e.containsKey('amount')) {
      final amt = e['amount'];
      if (amt is! int || amt <= 0) {
        return 'Enter a positive amount with up to two decimal places.';
      }
    }
    return null;
  }
}

class SupplierStore {
  final String staff;
  SupplierStore(this.staff);
  String pin = '';
  static const key = 'supplier_history_v1';
  final cloud = SupabaseService.requiresCloud;

  Future<SupplierBook> load({Entry? add, int? revision}) async {
    if (cloud != SupabaseService.requiresCloud) {
      throw const FormatException(
        'Reopen Suppliers after changing database settings.',
      );
    }
    List rows;
    if (cloud) {
      if (!SupabaseService.isInitialized) {
        throw const FormatException('Check the cloud connection.');
      }
      final response = await SupabaseService.supplierLedger({
        'p_staff': staff,
        'p_pin': pin,
        'p_revision': revision,
        // Older servers must reject the whole operation, never save just the bill.
        'p_entry': add?['initialPayment'] != null
            ? {...add!, 'kind': 'bill_with_payment'}
            : add,
      });
      if (response['error'] != null) throw FormatException(response['error']);
      rows = response['entries'];
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      rows = jsonDecode(prefs.getString(key) ?? '[]');
      if (add != null && !rows.any((e) => e['id'] == add['id'])) {
        if (revision != rows.length) {
          throw const FormatException(
            'Accounts changed. Refresh and try again.',
          );
        }
        final current = SupplierBook(rows.cast<Entry>());
        final problem = current.validate(add);
        if (problem != null) {
          throw FormatException(problem);
        }
        rows.add({...add, 'staff': staff});
        if (add['kind'] == 'edit_account_payment' ||
            add['kind'] == 'delete_account_payment') {
          for (final p in current.directParts(add['vendor'])) {
            rows.add({
              'id': const Uuid().v4(),
              'kind': 'void',
              'target': p['id'],
              'reallocation': add['id'],
              'staff': staff,
              'note': 'Direct payment reallocated',
            });
          }
          for (final part in current.redistribution(add)!) {
            rows.add({...part, 'id': const Uuid().v4(), 'staff': staff});
          }
        }
        if (add['kind'] == 'account_payment') {
          for (final part in current.allocate(
            add['vendor'],
            add['date'],
            add['amount'],
          )) {
            rows.add({
              'kind': 'payment',
              'id': const Uuid().v4(),
              'accountPayment': add['id'],
              'bill': part.bill['id'],
              'amount': part.amount,
              'date': add['date'],
              'method': add['method'],
              'note': add['note'],
              'staff': staff,
            });
          }
        }
        if (add['kind'] == 'bill' && add['initialPayment'] != null) {
          final first = add['initialPayment'] as Entry;
          rows.add({
            'kind': 'payment',
            'id': first['id'],
            'bill': add['id'],
            'date': add['date'],
            'method': first['method'],
            'amount': first['amount'],
            'staff': staff,
            'note': 'Paid with bill',
          });
        }
        if (!await prefs.setString(key, jsonEncode(rows))) {
          throw const FormatException('Could not save on this device.');
        }
      }
    }
    return SupplierBook(rows.cast<Entry>());
  }
}

class StatementLine {
  final String date, title;
  final List<String> details;
  final bool purchase;
  final int amount, pending;
  const StatementLine({
    required this.date,
    required this.title,
    required this.details,
    required this.purchase,
    required this.amount,
    required this.pending,
  });
}

class SupplierStatement {
  final Entry vendor;
  final String asOf;
  final String? from;
  final int opening;
  String get period => from == null ? 'Through $asOf' : '$from to $asOf';
  final List<StatementLine> lines;
  final int billed, paid;
  int get pending => opening + billed - paid;
  const SupplierStatement({
    required this.vendor,
    required this.asOf,
    required this.from,
    required this.opening,
    required this.lines,
    required this.billed,
    required this.paid,
  });
  String get summary =>
      'Opening ${formatRupees(opening)} · Billed ${formatRupees(billed)} · Paid ${formatRupees(paid)} · Closing ${formatRupees(pending)}';
  String get text => [
    "Supplier statement · ${vendor['name']} · $period",
    "${vendor['phone']} · ${extractVendorGroups(vendor).join(', ')}",
    summary,
    for (final l in lines) ...[
      '\n${l.date} · ${l.title} · ${formatRupees(l.amount)}',
      ...l.details,
      'Pending ${formatRupees(l.pending)}',
    ],
  ].join('\n');
}
