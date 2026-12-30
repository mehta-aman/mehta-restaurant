import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme.dart';
import '../../core/workspace_header.dart';
import 'contact_import.dart';
import 'ledger.dart';
import 'products.dart';
import 'statement_screen.dart';
import 'report_screen.dart';

String money(int n) => formatRupees(n);
String day(DateTime d) => isoDay(d);
String display(String date) =>
    DateFormat('d MMM yyyy').format(DateTime.parse(date));

String _joinMeta(List<String?> parts) =>
    parts.map((p) => p?.trim() ?? '').where((p) => p.isNotEmpty).join(' · ');

class _SyncResult {
  final String? error;
  final bool retryable;
  const _SyncResult({this.error, this.retryable = false});
  static const ok = _SyncResult();
}

class SuppliersScreen extends StatefulWidget {
  final String staffId;
  final String restaurant;
  const SuppliersScreen({
    super.key,
    required this.staffId,
    this.restaurant = 'Mehta Restaurant',
  });

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  late final store = SupplierStore(widget.staffId);
  late final _searchController = TextEditingController();
  SupplierBook? data;
  String? error, selected, group;
  String search = '', filter = 'All', directoryStatus = 'All';
  bool busy = false, managing = false;

  SupplierBook get book => data!;

  @override
  void initState() {
    super.initState();
    if (!store.cloud) refresh();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<_SyncResult> sync([Entry? entry]) async {
    try {
      final result = await store.load(
        add: entry,
        revision: data?.entries.length,
      );
      if (mounted) {
        setState(() {
          data = result;
          if (!result.groups.contains(group)) group = null;
          if (selected != null && !result.vendors.containsKey(selected)) {
            selected = null;
          }
          error = null;
        });
      }
      return _SyncResult.ok;
    } on FormatException catch (e) {
      return _SyncResult(error: e.message, retryable: false);
    } catch (_) {
      return const _SyncResult(
        error: 'Could not confirm the ledger. Check your connection and Supabase migration 017. Refresh before re-entering a payment.',
        retryable: true,
      );
    }
  }

  Future<void> refresh() async {
    setState(() => busy = true);
    final result = await sync();
    if (mounted) {
      setState(() {
        busy = false;
        error = result.error;
      });
    }
  }

  Future<void> edit(String kind, {Entry? original, String? old}) async {
    final result = await showDialog<Entry?>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SupplierDialog(
        kind: kind,
        book: data,
        original: original,
        old: old,
        activeGroup: group,
        selectedVendorId: selected,
        onUnlockPin: (pin) => store.pin = pin,
        onSync: sync,
      ),
    );
    if (!mounted || result == null) return;
    if (kind == 'vendor') {
      setState(() {
        selected = result['vendor'] as String?;
        group = null;
        filter = 'All';
      });
    } else if ([
      'bill',
      'edit_bill',
      'edit_payment',
      'void',
      'payment',
      'account_payment',
      'edit_account_payment',
      'delete_account_payment',
    ].contains(kind)) {
      setState(() => filter = 'All');
    }
  }

  Future<void> importContacts() async {
    if (data == null || book.groups.isEmpty) return;
    final imported = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ImportContactsDialog(
        getBook: () => book,
        activeGroup: group,
        onSync: sync,
      ),
    );
    if (!mounted || imported == null || imported == 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          imported == 1
              ? 'Imported 1 supplier.'
              : 'Imported $imported suppliers.',
        ),
      ),
    );
  }

  bool lateBill(Entry b) => book.isOverdue(b);

  Future<void> _copyText(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _openExternal(Uri uri, String fallback) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(fallback)));
  }

  Uri _whatsAppUri(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final intlDigits = digits.length == 10 ? '91$digits' : digits;
    return Uri.parse('https://wa.me/$intlDigits');
  }

  Widget summary(List<Entry> bills) {
    final isDark = AppColors.isDark(context);
    final total = bills
        .where(book.active)
        .fold<int>(0, (n, b) => n + (b['amount'] as int));
    final pending = bills.fold<int>(0, (n, b) => n + book.pending(b));
    final overdue = bills
        .where(lateBill)
        .fold<int>(0, (n, b) => n + book.pending(b));
    final paid = total - pending;

    final stats = [
      (
        label: 'Pending',
        amount: pending,
        color: pending > 0
            ? AppColors.dynamicPrimary(context)
            : AppColors.dynamicText(context),
      ),
      (
        label: 'Overdue',
        amount: overdue,
        color: overdue > 0
            ? (isDark ? AppColors.expenseDark : AppColors.expense)
            : AppColors.dynamicTextMuted(context),
      ),
      (
        label: 'Paid',
        amount: paid,
        color: isDark ? AppColors.incomeDark : AppColors.income,
      ),
      (label: 'Billed', amount: total, color: AppColors.dynamicText(context)),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.nightElevated : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: overdue > 0
              ? (isDark ? AppColors.expenseDark : AppColors.expense).withValues(
                  alpha: 0.45,
                )
              : AppColors.dynamicBorder(context),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 24,
        runSpacing: 12,
        children: [
          for (final item in stats)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dynamicTextMuted(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  money(item.amount),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: item.color,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _categoryPills(List<String> cats) {
    final primary = AppColors.dynamicPrimary(context);
    final isDark = AppColors.isDark(context);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final cat in cats)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: isDark
                  ? primary.withValues(alpha: 0.16)
                  : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: primary.withValues(alpha: 0.25)),
            ),
            child: Text(
              cat,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = data?.vendors[selected];
    return Scaffold(
      appBar: WorkspaceHeader(
        v?['name'] ?? 'Suppliers',
        subtitle: store.cloud
            ? 'Cloud ledger'
            : 'Local ledger · this browser or device only',
        leading: v == null
            ? null
            : IconButton(
                onPressed: () => setState(() => selected = null),
                icon: const Icon(Icons.arrow_back),
              ),
        actions: [
          if (data != null || !store.cloud)
            IconButton(
              tooltip: 'Refresh',
              onPressed: busy ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 40,
                      color: AppColors.dynamicTextMuted(context),
                    ),
                    const SizedBox(height: 12),
                    Text(error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                        if (store.cloud)
                          OutlinedButton(
                            onPressed: () => edit('unlock'),
                            child: const Text('Unlock suppliers'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : data == null
          ? Center(
              child: FilledButton.icon(
                onPressed: () => edit('unlock'),
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Unlock suppliers'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: v == null ? directory() : account(v),
            ),
    );
  }

  List<Widget> directory() {
    final isDark = AppColors.isDark(context);
    final expenseColor = isDark ? AppColors.expenseDark : AppColors.expense;
    final list =
        book.vendors.values.where((v) {
          final vendorId = v['vendor'] as String;
          final cats = book.vendorCategories(v);
          final matchesGroup = group == null || cats.contains(group);
          if (!matchesGroup) return false;
          final balance = book.balance(vendorId);
          final overdue = book.overdueBalance(vendorId);
          final matchesStatus = switch (directoryStatus) {
            'Pending' => balance > 0,
            'Overdue' => overdue > 0,
            'Settled' => balance == 0,
            _ => true,
          };
          if (!matchesStatus) return false;
          if (search.isEmpty) return true;
          final haystack =
              '${v['name']} ${v['phone']} ${v['note']} ${cats.join(' ')} ${productsOf(v).map((p) => p['name']).join(' ')}'
                  .toLowerCase();
          return haystack.contains(search);
        }).toList()..sort((a, b) {
          final overdueCmp = book
              .overdueBalance(b['vendor'] as String)
              .compareTo(book.overdueBalance(a['vendor'] as String));
          if (overdueCmp != 0) return overdueCmp;
          final balCmp = book
              .balance(b['vendor'] as String)
              .compareTo(book.balance(a['vendor'] as String));
          if (balCmp != 0) return balCmp;
          return (a['name'] ?? '').toString().toLowerCase().compareTo(
            (b['name'] ?? '').toString().toLowerCase(),
          );
        });

    return [
      summary([for (final v in list) ...book.invoices(v['vendor'] as String)]),
      const SizedBox(height: 16),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: book.groups.isEmpty ? null : () => edit('vendor'),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('New supplier'),
          ),
          OutlinedButton.icon(
            onPressed: book.groups.isEmpty ? null : importContacts,
            icon: const Icon(Icons.contacts_outlined),
            label: const Text('Import contacts'),
          ),
          OutlinedButton.icon(
            onPressed: () => edit('category'),
            icon: const Icon(Icons.add),
            label: const Text('New category'),
          ),
          OutlinedButton.icon(
            onPressed: () => setState(() => managing = !managing),
            icon: Icon(managing ? Icons.close : Icons.table_rows_outlined),
            label: Text(managing ? 'Done' : 'Manage categories'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.summarize_outlined),
            label: const Text('Category report'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SupplierReportScreen(
                  book: book,
                  restaurant: widget.restaurant,
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (book.groups.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('Create a category before adding suppliers.'),
        ),
      if (managing)
        categoryTable()
      else ...[
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search name, phone, category or product',
            suffixIcon: search.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => search = '');
                    },
                  ),
          ),
          onChanged: (s) => setState(() => search = s.trim().toLowerCase()),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final g in [null, ...book.groups])
              ChoiceChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(g ?? 'All'),
                    const SizedBox(width: 4),
                    Text(
                      '${g == null ? book.vendors.length : book.members(g).length}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.dynamicTextMuted(context),
                      ),
                    ),
                  ],
                ),
                selected: group == g,
                onSelected: (_) => setState(() => group = g),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in ['All', 'Pending', 'Overdue', 'Settled'])
              FilterChip(
                label: Text(s),
                selected: directoryStatus == s,
                onSelected: (_) => setState(() => directoryStatus = s),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              book.vendors.isEmpty
                  ? 'Add your first supplier to start tracking bills and payments.'
                  : 'No matching suppliers.',
              style: TextStyle(color: AppColors.dynamicTextMuted(context)),
            ),
          ),
        for (final supplier in list) _vendorCard(supplier, expenseColor),
      ],
    ];
  }

  Widget _vendorCard(Entry supplier, Color expenseColor) {
    final vendorId = supplier['vendor'] as String;
    final cats = book.vendorCategories(supplier);
    final bal = book.balance(vendorId);
    final overdue = book.overdueBalance(vendorId);
    final openBills = book.pendingBillCount(vendorId);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: overdue > 0
              ? expenseColor.withValues(alpha: 0.45)
              : AppColors.dynamicBorder(context),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() {
          selected = vendorId;
          filter = 'All';
        }),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                supplier['name'] as String,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (overdue > 0) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: expenseColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'OVERDUE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: expenseColor,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _joinMeta([
                            supplier['phone']?.toString(),
                            if (openBills > 0)
                              '$openBills open ${openBills == 1 ? 'bill' : 'bills'}',
                          ]),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.dynamicTextMuted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(bal),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: overdue > 0
                              ? expenseColor
                              : bal > 0
                              ? AppColors.dynamicPrimary(context)
                              : AppColors.dynamicTextMuted(context),
                        ),
                      ),
                      Text(
                        bal > 0 ? 'pending' : 'settled',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.dynamicTextMuted(context),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (cats.isNotEmpty) ...[
                const SizedBox(height: 8),
                _categoryPills(cats),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget categoryTable() {
    TableRow row(Widget label, Widget count, Widget pending, Widget actions) =>
        TableRow(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: label,
            ),
            Center(child: count),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Align(alignment: Alignment.centerRight, child: pending),
            ),
            actions,
          ],
        );
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.dynamicBorder(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {
            1: FixedColumnWidth(64),
            2: FixedColumnWidth(92),
            3: FixedColumnWidth(96),
          },
          border: TableBorder(
            horizontalInside: BorderSide(
              color: AppColors.dynamicBorder(context),
            ),
          ),
          children: [
            row(
              const Text(
                'Category',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              const Text(
                'Suppliers',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const Text(
                'Pending',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const Center(
                child: Text(
                  'Actions',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ),
            for (final g in book.groups)
              row(
                InkWell(
                  onTap: () => setState(() {
                    group = g;
                    managing = false;
                  }),
                  child: Text(
                    g,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text('${book.members(g).length}'),
                Text(
                  money(book.pendingForCategory(g)),
                  style: const TextStyle(fontSize: 12),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Rename $g',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => edit('rename', old: g),
                    ),
                    IconButton(
                      tooltip: 'Delete $g',
                      icon: Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      onPressed: () {
                        if (book.groups.length == 1 &&
                            book.exclusiveMembers(g).isNotEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Create another category first to move these suppliers.',
                              ),
                            ),
                          );
                          return;
                        }
                        edit('delete', old: g);
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> account(Entry v) {
    final vendorId = selected!;
    final bills = book.sortedInvoices(vendorId);
    final receipts = book.accountReceipts(vendorId)
      ..sort((a, b) {
        final cmp = b['date'].compareTo(a['date']) as int;
        return cmp != 0 ? cmp : (b['order'] as int).compareTo(a['order']);
      });
    final cats = book.vendorCategories(v);
    final phone = v['phone']?.toString() ?? '';
    final note = v['note']?.toString().trim() ?? '';

    return [
      if (productsOf(v).isNotEmpty) ...[
        for (final p in productsOf(v))
          Text(
            "${p['name']} · ${p['rate'] == 0 ? p['unit'] : '${money(p['rate'])} / ${p['unit']}'}",
          ),
        const SizedBox(height: 8),
      ],
      if (cats.isNotEmpty) ...[
        _categoryPills(cats),
        const SizedBox(height: 10),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SelectableText(
            phone,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          IconButton(
            tooltip: 'Call',
            icon: const Icon(Icons.call_outlined),
            onPressed: () => _openExternal(
              Uri(scheme: 'tel', path: phone),
              'No calling app available.',
            ),
          ),
          IconButton(
            tooltip: 'WhatsApp',
            icon: const Icon(Icons.chat_outlined),
            onPressed: () =>
                _openExternal(_whatsAppUri(phone), 'Could not open WhatsApp.'),
          ),
          IconButton(
            tooltip: 'Copy phone',
            icon: const Icon(Icons.copy_outlined, size: 20),
            onPressed: () => _copyText(phone, 'Phone number copied.'),
          ),
          TextButton.icon(
            onPressed: () => edit('vendor', original: v),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit supplier'),
          ),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => StatementScreen(
                  book: book,
                  vendor: v,
                  restaurant: widget.restaurant,
                  chat: _whatsAppUri(phone),
                ),
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('View statement'),
          ),
          TextButton.icon(
            onPressed: () => _copyText(
              book.statementText(v),
              'Supplier statement copied — ready to share.',
            ),
            icon: const Icon(Icons.share_outlined, size: 18),
            label: const Text('Copy statement'),
          ),
        ],
      ),
      if (note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            note,
            style: TextStyle(color: AppColors.dynamicTextMuted(context)),
          ),
        ),
      const SizedBox(height: 6),
      summary(bills),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: () => edit('bill'),
            icon: const Icon(Icons.add),
            label: const Text('Add bill'),
          ),
          FilledButton.tonalIcon(
            onPressed: book.balance(vendorId) > 0
                ? () => edit('account_payment', original: v)
                : null,
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Pay supplier'),
          ),
          for (final f in ['Active', 'Pending', 'Overdue', 'Paid', 'Voided'])
            ChoiceChip(
              label: Text(f),
              selected: filter == f || (filter == 'All' && f == 'Active'),
              onSelected: (_) => setState(() => filter = f),
            ),
        ],
      ),
      const SizedBox(height: 12),
      if (receipts.isNotEmpty) ...[
        Text('Direct payments', style: Theme.of(context).textTheme.titleMedium),
        for (final r in receipts)
          Card(
            child: ExpansionTile(
              key: ValueKey(r['id']),
              title: Text("${money(r['amount'])} · ${r['method']}"),
              subtitle: Text(
                _joinMeta([
                  display(r['date']),
                  r['note'],
                  r['id'].toString().substring(0, 8),
                ]),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              childrenPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              children: [
                for (final p
                    in book
                        .directParts(vendorId)
                        .where((p) => p['accountPayment'] == r['id']))
                  Text(
                    "${book.bills[p['bill']]!['name']} · ${money(p['amount'])}",
                  ),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () =>
                          edit('edit_account_payment', original: r),
                      child: const Text('Edit direct payment'),
                    ),
                    TextButton(
                      onPressed: () =>
                          edit('delete_account_payment', original: r),
                      child: const Text('Delete direct payment'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text('Bills', style: Theme.of(context).textTheme.titleMedium),
      ],
      if (filter == 'Voided' && bills.every(book.active))
        const Text('No voided bills.')
      else if (filter != 'Voided' && !bills.any(book.active))
        Text(
          'Add a purchase bill or enter an opening balance as a bill.',
          style: TextStyle(color: AppColors.dynamicTextMuted(context)),
        ),
      for (final b in bills)
        if (switch (filter) {
          'Pending' => book.pending(b) > 0,
          'Overdue' => lateBill(b),
          'Paid' => book.active(b) && book.pending(b) == 0,
          'Voided' => !book.active(b),
          _ => book.active(b),
        })
          invoice(b),
    ];
  }

  Widget invoice(Entry b) {
    final isDark = AppColors.isDark(context);
    final pending = book.pending(b), paid = book.paid(b);
    final linkedDirect = (book.payments[b['id']] ?? <Entry>[]).any(
      (p) => book.active(p) && p['accountPayment'] != null,
    );
    final overdue = lateBill(b);
    final status = !book.active(b)
        ? 'Voided'
        : pending == 0
        ? 'Paid'
        : overdue
        ? 'Overdue'
        : paid > 0
        ? 'Part paid'
        : 'Pending';
    final statusColor = !book.active(b)
        ? AppColors.dynamicTextMuted(context)
        : pending == 0
        ? (isDark ? AppColors.incomeDark : AppColors.income)
        : overdue
        ? (isDark ? AppColors.expenseDark : AppColors.expense)
        : AppColors.dynamicPrimary(context);
    final meta = _joinMeta([
      b['note']?.toString(),
      if (b['target'] == b['id']) 'Edited',
      if ((b['staff']?.toString() ?? '').isNotEmpty) 'Staff ${b['staff']}',
    ]);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: overdue
              ? statusColor.withValues(alpha: 0.45)
              : AppColors.dynamicBorder(context),
        ),
      ),
      child: ExpansionTile(
        key: ValueKey(b['id']),
        title: Text(
          "${b['name']} · $status",
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: !book.active(b)
                ? AppColors.dynamicTextMuted(context)
                : statusColor,
          ),
        ),
        subtitle: Text(
          "${display(b['date'])} · ${money(b['amount'])}"
          "${b['due'] == null ? '' : ' · Due ${display(b['due'])}'}\n"
          "${money(pending)} pending${paid > 0 ? ' · ${money(paid)} paid' : ''}",
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          if (meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                meta,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.dynamicTextMuted(context),
                ),
              ),
            ),
          for (final line in itemsOf(b))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      "${line['name']}\n${line['quantity']} ${line['unit']} × ${money(line['rate'])}",
                    ),
                  ),
                  Text(
                    money(line['amount']),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          if (!book.active(b)) reason(b),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (pending > 0)
                FilledButton(
                  onPressed: () => edit('payment', original: b),
                  child: const Text('Record payment'),
                ),
              if (book.active(b))
                TextButton(
                  onPressed: () => edit('edit_bill', original: b),
                  child: const Text('Edit bill'),
                ),
              if (linkedDirect)
                const Text(
                  'Manage this allocation under Direct payments before deleting the bill.',
                )
              else if (book.active(b))
                TextButton(
                  onPressed: () => edit('void', original: b),
                  child: const Text('Delete bill'),
                ),
            ],
          ),
          for (final p in book.payments[b['id']] ?? <Entry>[])
            if (book.voids[p['id']]?['reallocation'] == null) ...[
              const Divider(),
              Text(
                _joinMeta([
                  display(p['date']),
                  money(p['amount']),
                  if (p['target'] == p['id']) 'Edited',
                  p['method']?.toString(),
                  if (p['accountPayment'] != null)
                    'Account payment · ${p['accountPayment'].toString().substring(0, 8)}',
                  p['note']?.toString(),
                  if ((p['staff']?.toString() ?? '').isNotEmpty)
                    'Staff ${p['staff']}',
                ]),
              ),
              if (book.active(p) && p['accountPayment'] == null)
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => edit('edit_payment', original: p),
                      child: const Text('Edit payment'),
                    ),
                    TextButton(
                      onPressed: () => edit('void', original: p),
                      child: const Text('Delete payment'),
                    ),
                  ],
                )
              else if (!book.active(p))
                reason(p),
            ],
        ],
      ),
    );
  }

  Widget reason(Entry e) {
    final correction = book.voids[e['id']]!;
    final color = AppColors.isDark(context)
        ? AppColors.expenseDark
        : AppColors.expense;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        "Cancelled by ${correction['staff']} · ${correction['note']}",
        style: TextStyle(fontSize: 12.5, color: color),
      ),
    );
  }
}

class _SupplierDialog extends StatefulWidget {
  final String kind;
  final SupplierBook? book;
  final Entry? original;
  final String? old;
  final String? activeGroup;
  final String? selectedVendorId;
  final ValueChanged<String> onUnlockPin;
  final Future<_SyncResult> Function([Entry? entry]) onSync;

  const _SupplierDialog({
    required this.kind,
    required this.book,
    required this.original,
    required this.old,
    required this.activeGroup,
    required this.selectedVendorId,
    required this.onUnlockPin,
    required this.onSync,
  });

  @override
  State<_SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends State<_SupplierDialog> {
  final _formKey = GlobalKey<FormState>();
  final _id = const Uuid().v4();
  late final _amountController = TextEditingController();
  late final _nameController = TextEditingController();
  late final _phoneController = TextEditingController();
  late final _noteController = TextEditingController();

  late String name;
  late String phone;
  late String note;
  late String methodChoice;
  late List<String> selectedGroups;
  String? destination;
  DateTime date = DateTime.now();
  DateTime? due;
  bool saving = false;
  bool importingContact = false;
  String? message;
  Entry? retry;

  final rows = <ProductDraft>[];
  bool get vendor => widget.kind == 'vendor';
  bool get editing => widget.kind.startsWith('edit_');
  bool get bill => widget.kind == 'bill' || widget.kind == 'edit_bill';
  bool get direct =>
      widget.kind == 'account_payment' || widget.kind == 'edit_account_payment';
  bool get removeDirect => widget.kind == 'delete_account_payment';
  bool get payment =>
      direct || widget.kind == 'payment' || widget.kind == 'edit_payment';
  Entry get linkedBill => widget.original!['kind'] == 'bill'
      ? widget.original!
      : book.bills[widget.original!['bill']]!;
  int get available => direct
      ? editing
            ? book.editLimit(widget.original!, day(date))
            : book.eligible(widget.selectedVendorId!, day(date))
      : book.pending(linkedBill) +
            (editing && payment ? widget.original!['amount'] as int : 0);
  String get deletePreview {
    if (removeDirect) {
      final r = widget.original!;
      return "Delete ${money(r['amount'])} paid by ${r['method']} on ${display(r['date'])}? Remaining direct payments will cover the oldest bills first.\nSupplier pending after deletion  ${money(book.balance(r['vendor']) + (r['amount'] as int))}";
    }
    final b = linkedBill;
    final removingBill = widget.original!['kind'] == 'bill';
    final balance =
        book.balance(b['vendor']) +
        (removingBill ? -book.pending(b) : widget.original!['amount'] as int);
    final description = removingBill
        ? 'Delete bill ${b['name']} for ${money(b['amount'])} and all linked payments (${money(book.paid(b))})?'
        : 'Delete the ${money(widget.original!['amount'])} ${widget.original!['method']} payment for bill ${b['name']}?';
    return '$description\nSupplier pending after deletion  ${money(balance)}\nCancelled entries remain in the history.';
  }

  bool get unlock => widget.kind == 'unlock';
  bool get deleting => widget.kind == 'delete';
  bool get renaming => widget.kind == 'rename';
  bool get isCategory => widget.kind == 'category';
  bool get isVoid => removeDirect || widget.kind == 'void';

  SupplierBook get book => widget.book!;

  @override
  void initState() {
    super.initState();
    name = widget.original != null && vendor
        ? widget.original!['name'].toString()
        : widget.old ?? '';
    phone = vendor ? (widget.original?['phone']?.toString() ?? '') : '';
    note = vendor ? (widget.original?['note']?.toString() ?? '') : '';
    if (vendor) {
      rows.addAll(productsOf(widget.original).map(ProductDraft.fromProduct));
    }
    _nameController.text = name;
    _phoneController.text = phone;
    _noteController.text = note;
    methodChoice = methods.first;
    if (editing) {
      final old = widget.original!;
      date = DateTime.parse(old['date']);
      note = old['note'] ?? '';
      _amountController.text = (old['amount'] / 100).toStringAsFixed(2);
      if (bill) {
        name = old['name'];
        due = DateTime.tryParse(old['due'] ?? '');
        for (final item in itemsOf(old)) {
          rows.add(
            ProductDraft.fromProduct(item)
              ..quantity = item['quantity'].toString(),
          );
        }
      } else {
        methodChoice = old['method'];
      }
    }

    if (vendor && widget.book != null) {
      if (widget.original != null) {
        selectedGroups = book
            .vendorCategories(widget.original!)
            .where((g) => book.groups.contains(g))
            .toList();
      } else if (widget.activeGroup != null &&
          book.groups.contains(widget.activeGroup)) {
        selectedGroups = [widget.activeGroup!];
      } else if (book.groups.isNotEmpty) {
        selectedGroups = [book.groups.first];
      } else {
        selectedGroups = [];
      }
    } else {
      selectedGroups = [];
    }
  }

  @override
  void dispose() {
    _paidController.dispose();
    _amountController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _applyContact(ImportedContact c) {
    setState(() {
      name = c.name;
      phone = c.phone;
      _nameController.text = c.name;
      _phoneController.text = c.phone;
      if (c.note.isNotEmpty && note.isEmpty) {
        note = c.note;
        _noteController.text = c.note;
      }
      message = null;
    });
  }

  Future<void> _pickSingleContact({required bool fromPhone}) async {
    if (importingContact || saving) return;
    setState(() {
      importingContact = true;
      message = null;
    });
    try {
      final picked = fromPhone
          ? await ContactImportService.pickFromPhone(multiple: false)
          : await ContactImportService.pickVCardFile();
      if (!mounted) return;
      if (picked != null && picked.isNotEmpty) {
        _applyContact(picked.first);
      } else if (picked != null && picked.isEmpty && !fromPhone) {
        setState(
          () => message = 'No valid phone number found in the selected file.',
        );
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => message = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Could not read contact. Try typing or pasting instead.',
        );
      }
    } finally {
      if (mounted) setState(() => importingContact = false);
    }
  }

  String get _title => switch (widget.kind) {
    'vendor' => widget.original == null ? 'New supplier' : 'Edit supplier',
    'category' => 'New category',
    'rename' => 'Rename category',
    'delete' => 'Delete category?',
    'edit_bill' => 'Edit bill',
    'edit_payment' => 'Edit payment',
    'bill' => 'Add bill',
    'payment' => 'Record payment',
    'account_payment' => 'Pay supplier',
    'edit_account_payment' => 'Edit direct payment',
    'delete_account_payment' => 'Delete direct payment?',
    'unlock' => 'Unlock suppliers',
    _ =>
      widget.original!['kind'] == 'bill' ? 'Delete bill?' : 'Delete payment?',
  };

  Widget _field(
    String label,
    String initial,
    ValueChanged<String> onChange, {
    TextEditingController? controller,
    TextInputType? type,
    bool optional = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      initialValue: controller == null ? initial : null,
      keyboardType: type,
      obscureText: unlock,
      maxLength: unlock ? 4 : 200,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator: (v) =>
          !optional && (v ?? '').trim().isEmpty ? 'Required' : null,
      onChanged: (v) => onChange(v.trim()),
    ),
  );

  Widget _picker(bool deadline) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      deadline
          ? 'Due date (optional)'
          : bill
          ? 'Bill date'
          : 'Payment date',
    ),
    subtitle: Text(
      deadline && due == null
          ? 'Choose date'
          : display(day(deadline ? due! : date)),
    ),
    trailing: deadline && due != null
        ? IconButton(
            onPressed: () => setState(() => due = null),
            icon: const Icon(Icons.clear),
          )
        : const Icon(Icons.calendar_today_outlined),
    onTap: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: deadline ? due ?? date : date,
        firstDate: DateTime(2000),
        lastDate: deadline ? DateTime(2100) : DateTime.now(),
      );
      if (d != null && mounted) {
        setState(() {
          if (deadline) {
            due = d;
          } else {
            date = d;
          }
        });
      }
    },
  );

  final _paidController = TextEditingController();
  final _paymentId = const Uuid().v4();
  int get billTotal => rows.isEmpty
      ? paise(_amountController.text)
      : rows.fold<int>(0, (sum, r) => sum + r.total);
  int get paidNow => paise(_paidController.text);

  Widget _mode() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: methodChoice,
      decoration: const InputDecoration(labelText: 'Payment method'),
      items: [
        for (final c in methods)
          DropdownMenuItem(
            value: c,
            child: Text(c, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => methodChoice = v!,
    ),
  );

  Widget _allocationPreview() {
    final vendor = widget.selectedVendorId!;
    final amount = paise(_amountController.text);
    final total =
        book.balance(vendor) +
        (editing ? widget.original!['amount'] as int : 0);
    final revised = editing && amount > 0 && amount <= available
        ? book.redistribution({
            'kind': 'edit_account_payment',
            'vendor': vendor,
            'target': widget.original!['id'],
            'date': day(date),
            'amount': amount,
          })
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Oldest bills first',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (available < total)
            Text('On this date, ${money(available)} can be applied.'),
          if (amount > available)
            Text(
              'Payment exceeds the eligible balance.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else if (amount > 0) ...[
            if (editing) ...[
              const Text(
                'Direct payments will be reapplied in date order. Your revised allocation is shown below.',
              ),
              for (final p in revised ?? <Entry>[])
                if (p['accountPayment'] == widget.original!['id'])
                  Text(
                    "${book.bills[p['bill']]!['name']} · ${money(p['amount'])}",
                  ),
            ] else
              for (final part in book.allocate(vendor, day(date), amount))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          "${part.bill['name']} · ${display(part.bill['date'])}\n${part.amount == book.pending(part.bill) ? 'Paid in full' : '${money(book.pending(part.bill) - part.amount)} left'}",
                        ),
                      ),
                      Text(money(part.amount)),
                    ],
                  ),
                ),
            const Divider(),
            Text(
              'Supplier pending after save  ${money(total - amount)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ] else
            const Text('Enter an amount to preview the split.'),
        ],
      ),
    );
  }

  Widget _editPreview() {
    final b = linkedBill;
    final remaining = bill
        ? billTotal - book.paid(b)
        : available - paise(_amountController.text);
    final projected = book.balance(b['vendor']) - book.pending(b) + remaining;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        remaining < 0
            ? 'Payments exceed the bill amount.'
            : 'Bill pending  ${money(remaining)}\nSupplier pending after save  ${money(projected)}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
  }

  Widget _billPayment() {
    final remaining = billTotal - paidNow;
    final current = book.balance(widget.selectedVendorId!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Row(
          children: [
            Expanded(
              child: Text(
                'Payment on bill date',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            TextButton(
              onPressed: billTotal <= 0
                  ? null
                  : () => setState(() {
                      _paidController.text = (billTotal / 100).toStringAsFixed(
                        2,
                      );
                    }),
              child: const Text('Pay in full'),
            ),
          ],
        ),
        TextFormField(
          controller: _paidController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Amount paid (₹)',
            hintText: '0.00',
          ),
          onChanged: (_) => setState(() {}),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) {
            final raw = value?.trim() ?? '';
            if (raw.isEmpty) return null;
            if (!RegExp(
                  r'^([0-9]{1,9}|[0-9]{1,3}(,[0-9]{2})*,[0-9]{3})([.][0-9]{1,2})?$',
                ).hasMatch(raw) ||
                raw.replaceAll(',', '').split('.').first.length > 9) {
              return 'Enter a valid amount in rupees.';
            }
            if (remaining < 0) return 'Payment exceeds the bill total.';
            return null;
          },
        ),
        const SizedBox(height: 12),
        if (paidNow > 0) _mode(),
        if (remaining >= 0) ...[
          Text('Bill pending  ${money(remaining)}'),
          Text(
            'Supplier pending after save  ${money(current + remaining)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }

  Future<void> _save() async {
    if (saving || !_formKey.currentState!.validate()) return;
    Entry? e;
    if (unlock) {
      widget.onUnlockPin(name);
    } else {
      final orderedGroups = book.groups
          .where((g) => selectedGroups.contains(g))
          .toList();
      final amountText = _amountController.text.trim();
      e =
          retry ??
          {
            'kind': widget.kind,
            'id': _id,
            if (vendor || bill || isCategory || renaming) 'name': name,
            if (widget.old != null) 'old': widget.old,
            if (deleting)
              'name':
                  widget.old != null &&
                      book.exclusiveMembers(widget.old!).isNotEmpty
                  ? destination
                  : null,
            if (vendor) ...{
              'vendor': widget.original?['vendor'] ?? _id,
              'phone': normalizePhone(phone),
              'products': [for (final r in rows) r.snapshot(false)],
              'groups': orderedGroups,
              'group': orderedGroups.isEmpty ? '' : orderedGroups.first,
            },
            if (bill) ...{
              'vendor': widget.selectedVendorId,
              if (rows.isNotEmpty)
                'items': [for (final r in rows) r.snapshot(true)],
              'due': due == null ? null : day(due!),
            },
            if (payment) ...{
              if (direct)
                'vendor': widget.selectedVendorId
              else
                'bill': linkedBill['id'],
              'method': methodChoice,
            },
            if (payment || bill) ...{
              'date': day(date),
              'amount': bill ? billTotal : paise(amountText),
              if (bill && paidNow > 0)
                'initialPayment': {
                  'id': _paymentId,
                  'amount': paidNow,
                  'method': methodChoice,
                },
            },
            if (removeDirect) 'vendor': widget.selectedVendorId,
            if (isVoid || editing) 'target': widget.original!['id'],
            if (isVoid && widget.original!['kind'] == 'bill')
              'includePayments': true,
            'note': note,
          };
      final problem = book.validate(e);
      if (problem != null) {
        setState(() => message = problem);
        return;
      }
    }

    setState(() {
      saving = true;
      message = null;
    });
    final result = await widget.onSync(e);
    if (!mounted) return;
    if (result.error != null) {
      setState(() {
        saving = false;
        message = result.error;
        retry = result.retryable ? e : null;
      });
      return;
    }
    Navigator.pop(context, e);
  }

  @override
  Widget build(BuildContext context) {
    final oldName = widget.old;
    final exclusiveCount = oldName == null
        ? 0
        : book.exclusiveMembers(oldName).length;
    final totalCount = oldName == null ? 0 : book.members(oldName).length;
    final sharedCount = totalCount - exclusiveCount;

    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        title: Text(_title),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IgnorePointer(
                    ignoring: saving || retry != null,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (direct)
                          Text(
                            '${book.vendors[widget.selectedVendorId]!['name']} · ${money(book.balance(widget.selectedVendorId!))} pending\n',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        if ((payment && !direct) || isVoid)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              payment
                                  ? '${linkedBill['name']} · ${money(available)} available'
                                  : deletePreview,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (deleting) ...[
                          Text(
                            totalCount == 0
                                ? 'Delete “$oldName”? No suppliers use this category.'
                                : exclusiveCount == 0
                                ? 'Delete “$oldName”? $sharedCount multi-category supplier(s) also have other categories and will keep them.'
                                : sharedCount == 0
                                ? 'Delete “$oldName”? Move $exclusiveCount supplier(s) first. Bills and payments stay with each supplier.'
                                : 'Delete “$oldName”? $exclusiveCount supplier(s) only use this category and will be moved. $sharedCount multi-category supplier(s) will keep their other categories.',
                          ),
                          if (exclusiveCount > 0) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: destination,
                              decoration: const InputDecoration(
                                labelText: 'Move suppliers to',
                              ),
                              isExpanded: true,
                              items: [
                                for (final g in book.groups)
                                  if (g != oldName)
                                    DropdownMenuItem(
                                      value: g,
                                      child: Text(
                                        g,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                              ],
                              onChanged: (v) => setState(() => destination = v),
                              validator: (v) =>
                                  v == null ? 'Select a category' : null,
                            ),
                          ],
                        ],
                        if (unlock)
                          _field(
                            'Your staff PIN',
                            '',
                            (v) => name = v,
                            type: TextInputType.number,
                          ),
                        if (vendor &&
                            widget.original == null &&
                            (ContactImportService.supportsNativePicker ||
                                ContactImportService.supportsFilePicker))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (ContactImportService
                                        .supportsNativePicker)
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.contact_phone_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('Pick from phone'),
                                        onPressed: importingContact
                                            ? null
                                            : () => _pickSingleContact(
                                                fromPhone: true,
                                              ),
                                      ),
                                    if (ContactImportService.supportsFilePicker)
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.upload_file_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          ContactImportService
                                                  .supportsNativePicker
                                              ? 'Import .vcf'
                                              : 'Import contact (.vcf)',
                                        ),
                                        onPressed: importingContact
                                            ? null
                                            : () => _pickSingleContact(
                                                fromPhone: false,
                                              ),
                                      ),
                                  ],
                                ),
                                if (!ContactImportService.supportsNativePicker)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Direct phonebook picker works on Android Chrome (HTTPS). On iPhone/desktop, pick a .vcf file or paste in Import contacts.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.dynamicTextMuted(
                                          context,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        if (vendor || bill || isCategory || renaming)
                          _field(
                            vendor
                                ? 'Supplier name'
                                : bill
                                ? 'Bill number / reference'
                                : 'Category name',
                            name,
                            (v) => name = v,
                            controller: vendor ? _nameController : null,
                          ),
                        if (vendor) ...[
                          _field(
                            'Contact number',
                            phone,
                            (v) => phone = v,
                            controller: _phoneController,
                            type: TextInputType.phone,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Flexible(
                                      child: Text(
                                        'Categories',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${selectedGroups.length} selected',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: selectedGroups.isEmpty
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .error
                                            : AppColors.dynamicTextMuted(
                                                context,
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final g in book.groups)
                                      FilterChip(
                                        label: Text(g),
                                        selected: selectedGroups.contains(g),
                                        onSelected: (selected) {
                                          setState(() {
                                            if (selected) {
                                              if (!selectedGroups.contains(g)) {
                                                selectedGroups.add(g);
                                              }
                                            } else {
                                              selectedGroups.remove(g);
                                            }
                                            message = null;
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (payment) _mode(),
                        if (vendor || bill)
                          ProductEditor(
                            rows: rows,
                            bill: bill,
                            catalog: bill
                                ? productsOf(
                                    book.vendors[widget.selectedVendorId],
                                  )
                                : [],
                            changed: () => setState(() {}),
                          ),
                        if (bill || payment) ...[
                          if (rows.isEmpty)
                            _field(
                              bill ? 'Total without items (₹)' : 'Amount (₹)',
                              '',
                              (_) => setState(() {}),
                              controller: _amountController,
                              type: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                            ),
                          if (payment)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ActionChip(
                                  avatar: const Icon(Icons.done_all, size: 16),
                                  label: Text('Full ${money(available)}'),
                                  onPressed: () {
                                    final pendingPaise = available;
                                    final formatted = (pendingPaise / 100)
                                        .toStringAsFixed(2);
                                    setState(() {
                                      _amountController.text = formatted;
                                      message = null;
                                    });
                                  },
                                ),
                              ),
                            ),
                          _picker(false),
                          if (direct) _allocationPreview(),
                        ],
                        if (bill) ...[
                          _picker(true),
                          if (!editing) _billPayment(),
                        ],
                        if (editing && !direct) _editPreview(),
                        if (!unlock && !isCategory && !renaming && !deleting)
                          _field(
                            isVoid
                                ? 'Reason'
                                : vendor
                                ? 'Contact person / address (optional)'
                                : payment
                                ? 'Transaction reference (optional)'
                                : 'Goods / notes (optional)',
                            note,
                            (v) => note = v,
                            controller: vendor ? _noteController : null,
                            optional: !isVoid,
                          ),
                      ],
                    ),
                  ),
                  if (message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        message!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: saving ? null : _save,
            child: Text(
              saving
                  ? 'Saving…'
                  : retry != null
                  ? 'Retry'
                  : unlock
                  ? 'Unlock'
                  : deleting
                  ? 'Delete'
                  : isVoid
                  ? 'Delete'
                  : 'Save',
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportContactsDialog extends StatefulWidget {
  final SupplierBook Function() getBook;
  final String? activeGroup;
  final Future<_SyncResult> Function([Entry? entry]) onSync;

  const _ImportContactsDialog({
    required this.getBook,
    required this.activeGroup,
    required this.onSync,
  });

  @override
  State<_ImportContactsDialog> createState() => _ImportContactsDialogState();
}

class _ImportContactsDialogState extends State<_ImportContactsDialog> {
  final _pasteController = TextEditingController();
  late List<String> selectedGroups;
  List<ImportedContact> candidates = [];
  final Set<String> selectedKeys = {};
  bool loading = false;
  bool saving = false;
  int savedCount = 0;
  int totalToSave = 0;
  String? message;

  SupplierBook get book => widget.getBook();

  @override
  void initState() {
    super.initState();
    if (widget.activeGroup != null &&
        book.groups.contains(widget.activeGroup)) {
      selectedGroups = [widget.activeGroup!];
    } else if (book.groups.isNotEmpty) {
      selectedGroups = [book.groups.first];
    } else {
      selectedGroups = [];
    }
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  bool _isDuplicate(ImportedContact c) {
    final lowerName = c.name.trim().toLowerCase();
    final phone = normalizePhone(c.phone);
    return book.vendors.values.any(
      (v) =>
          (v['name']?.toString().trim().toLowerCase() ?? '') == lowerName &&
          normalizePhone(v['phone']?.toString() ?? '') == phone,
    );
  }

  void _addCandidates(List<ImportedContact> incoming) {
    final existingKeys = candidates.map((c) => c.dedupeKey).toSet();
    final added = <ImportedContact>[];
    for (final c in incoming) {
      if (existingKeys.add(c.dedupeKey)) {
        added.add(c);
      }
    }
    setState(() {
      candidates = [...candidates, ...added];
      for (final c in added) {
        if (!_isDuplicate(c)) {
          selectedKeys.add(c.dedupeKey);
        }
      }
      if (incoming.isEmpty) {
        message =
            'No valid contacts found. Include a name and 7–15 digit phone.';
      } else if (added.isEmpty) {
        message = 'Those contacts are already in the list below.';
      } else {
        message = null;
      }
    });
  }

  Future<void> _pickFromPhone() async {
    if (loading || saving) return;
    setState(() {
      loading = true;
      message = null;
    });
    try {
      final list = await ContactImportService.pickFromPhone(multiple: true);
      if (!mounted) return;
      if (list.isNotEmpty) _addCandidates(list);
    } on FormatException catch (e) {
      if (mounted) setState(() => message = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Could not open phone contacts. Try Import .vcf or Paste.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _pickFile() async {
    if (loading || saving) return;
    setState(() {
      loading = true;
      message = null;
    });
    try {
      final list = await ContactImportService.pickVCardFile();
      if (!mounted) return;
      if (list != null) _addCandidates(list);
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Could not read contact file. Try pasting text instead.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _parsePasted() {
    final text = _pasteController.text.trim();
    if (text.isEmpty) {
      setState(
        () => message =
            'Paste contacts (e.g. "Sharma Dairy, 9876543210") or vCard text.',
      );
      return;
    }
    final list = parseContactsText(text);
    _addCandidates(list);
    if (list.isNotEmpty) {
      _pasteController.clear();
    }
  }

  Future<void> _importSelected() async {
    if (saving || loading) return;
    final orderedGroups = book.groups
        .where((g) => selectedGroups.contains(g))
        .toList();
    if (orderedGroups.isEmpty) {
      setState(() => message = 'Select at least one category.');
      return;
    }
    final toImport = candidates
        .where((c) => selectedKeys.contains(c.dedupeKey) && !_isDuplicate(c))
        .toList();
    if (toImport.isEmpty) {
      setState(() => message = 'Select at least one new contact to import.');
      return;
    }

    setState(() {
      saving = true;
      savedCount = 0;
      totalToSave = toImport.length;
      message = null;
    });

    for (final c in toImport) {
      final id = const Uuid().v4();
      final entry = <String, dynamic>{
        'kind': 'vendor',
        'id': id,
        'vendor': id,
        'name': c.name.trim(),
        'phone': normalizePhone(c.phone),
        'groups': orderedGroups,
        'group': orderedGroups.first,
        'note': c.note.trim(),
      };
      final problem = book.validate(entry);
      if (problem != null) {
        // Skip duplicate/invalid gracefully if another entry collided mid-batch
        continue;
      }
      final result = await widget.onSync(entry);
      if (!mounted) return;
      if (result.error != null) {
        setState(() {
          saving = false;
          message =
              'Saved $savedCount of $totalToSave. Stopped: ${result.error}';
        });
        return;
      }
      setState(() => savedCount++);
    }

    if (mounted) Navigator.pop(context, savedCount);
  }

  @override
  Widget build(BuildContext context) {
    final selectable = candidates.where((c) => !_isDuplicate(c)).toList();
    final selectedCount = selectable
        .where((c) => selectedKeys.contains(c.dedupeKey))
        .length;

    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        title: const Text('Import supplier contacts'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (ContactImportService.supportsNativePicker)
                      FilledButton.icon(
                        onPressed: (loading || saving) ? null : _pickFromPhone,
                        icon: const Icon(
                          Icons.contact_phone_outlined,
                          size: 18,
                        ),
                        label: const Text('Pick from phone'),
                      ),
                    if (ContactImportService.supportsFilePicker)
                      OutlinedButton.icon(
                        onPressed: (loading || saving) ? null : _pickFile,
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text('Choose .vcf / .csv'),
                      ),
                  ],
                ),
                if (ContactImportService.supportsNativePicker ||
                    ContactImportService.supportsFilePicker)
                  const SizedBox(height: 12),
                TextField(
                  controller: _pasteController,
                  minLines: 2,
                  maxLines: 4,
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Paste contacts or vCard text',
                    hintText:
                        'Sharma Dairy, 9876543210\nGupta Traders, 9811122233',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: (loading || saving) ? null : _parsePasted,
                    icon: const Icon(Icons.playlist_add_check, size: 18),
                    label: const Text('Read contacts'),
                  ),
                ),
                if (candidates.isNotEmpty) ...[
                  const Divider(),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        const Text(
                          'Assign categories',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '${selectedGroups.length} selected',
                          style: TextStyle(
                            fontSize: 12,
                            color: selectedGroups.isEmpty
                                ? Theme.of(context).colorScheme.error
                                : AppColors.dynamicTextMuted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final g in book.groups)
                        FilterChip(
                          label: Text(g),
                          selected: selectedGroups.contains(g),
                          onSelected: saving
                              ? null
                              : (sel) => setState(() {
                                  if (sel) {
                                    if (!selectedGroups.contains(g)) {
                                      selectedGroups.add(g);
                                    }
                                  } else {
                                    selectedGroups.remove(g);
                                  }
                                  message = null;
                                }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Contacts (${candidates.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (selectable.isNotEmpty)
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => setState(() {
                                    if (selectedCount == selectable.length) {
                                      selectedKeys.clear();
                                    } else {
                                      for (final c in selectable) {
                                        selectedKeys.add(c.dedupeKey);
                                      }
                                    }
                                  }),
                            child: Text(
                              selectedCount == selectable.length
                                  ? 'Clear all'
                                  : 'Select all',
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final c in candidates)
                    Builder(
                      builder: (context) {
                        final duplicate = _isDuplicate(c);
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value:
                              !duplicate && selectedKeys.contains(c.dedupeKey),
                          onChanged: (duplicate || saving)
                              ? null
                              : (val) => setState(() {
                                  if (val == true) {
                                    selectedKeys.add(c.dedupeKey);
                                  } else {
                                    selectedKeys.remove(c.dedupeKey);
                                  }
                                }),
                          title: Text(
                            c.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: duplicate
                                  ? AppColors.dynamicTextMuted(context)
                                  : null,
                            ),
                          ),
                          subtitle: Text(
                            duplicate
                                ? '${c.phone} · Already added'
                                : c.note.isEmpty
                                ? c.phone
                                : '${c.phone} · ${c.note}',
                          ),
                        );
                      },
                    ),
                ],
                if (saving)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Importing $savedCount of $totalToSave…',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.dynamicTextMuted(context),
                      ),
                    ),
                  ),
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context, savedCount),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: (saving || loading || selectedCount == 0)
                ? null
                : _importSelected,
            child: Text(
              saving
                  ? 'Importing…'
                  : selectedCount == 0
                  ? 'Import'
                  : 'Import $selectedCount',
            ),
          ),
        ],
      ),
    );
  }
}
