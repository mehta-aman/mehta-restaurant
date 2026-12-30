import 'package:flutter/material.dart';

import 'ledger.dart';

class ProductDraft {
  String name, unit, rate, quantity;
  ProductDraft({
    this.name = '',
    this.unit = '',
    this.rate = '',
    this.quantity = '',
  });
  factory ProductDraft.fromProduct(Entry p) => ProductDraft(
    name: p['name'],
    unit: p['unit'],
    rate: p['rate'] == 0 ? '' : (p['rate'] / 100).toStringAsFixed(2),
  );

  int get total => lineAmount(quantity, paise(rate));
  Entry snapshot(bool bill) => {
    'name': name.trim(),
    'unit': unit.trim(),
    'rate': paise(rate),
    if (bill) ...{'quantity': quantity.trim(), 'amount': total},
  };
}

class ProductEditor extends StatelessWidget {
  const ProductEditor({
    super.key,
    required this.rows,
    required this.bill,
    required this.catalog,
    required this.changed,
  });
  final List<ProductDraft> rows;
  final bool bill;
  final List<Entry> catalog;
  final VoidCallback changed;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget input(
      String label,
      String initial,
      ValueChanged<String> setter, {
      bool numeric = false,
      String? hint,
      bool optional = false,
    }) => TextFormField(
      initialValue: initial,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      maxLength: numeric ? 14 : 80,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        counterText: '',
        isDense: true,
      ),
      onChanged: (s) {
        setter(s);
        changed();
      },
      validator: (s) {
        final value = s?.trim() ?? '';
        if (value.isEmpty) return optional ? null : 'Required';
        if (numeric && label == 'Quantity' && lineAmount(value, 1000) == 0) {
          return 'Up to 3 decimals';
        }
        if (numeric &&
            label != 'Quantity' &&
            (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value) ||
                paise(value) == 0)) {
          return 'Invalid rate';
        }
        return null;
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          bill ? 'Bill items' : 'Products supplied',
          style: theme.textTheme.titleMedium,
        ),
        if (bill && catalog.isNotEmpty)
          Wrap(
            spacing: 6,
            children: [
              for (final p in catalog)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(p['name']),
                  onPressed: () {
                    rows.add(ProductDraft.fromProduct(p));
                    changed();
                  },
                ),
            ],
          ),
        for (final r in rows)
          Container(
            key: ObjectKey(r),
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.dividerColor),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: input(
                        'Product name',
                        r.name,
                        (s) => r.name = s,
                        hint: 'e.g. Chana dal',
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove product',
                      onPressed: () {
                        rows.remove(r);
                        changed();
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (bill) ...[
                      Expanded(
                        child: input(
                          'Quantity',
                          r.quantity,
                          (s) => r.quantity = s,
                          numeric: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: input(
                        'Unit',
                        r.unit,
                        (s) => r.unit = s,
                        hint: 'kg, L, box',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                input(
                  bill
                      ? 'Rate per unit (₹)'
                      : 'Usual rate per unit (₹, optional)',
                  r.rate,
                  (s) => r.rate = s,
                  numeric: true,
                  optional: !bill,
                ),
                if (bill)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Item total  ${formatRupees(r.total)}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              rows.add(ProductDraft());
              changed();
            },
            icon: const Icon(Icons.add),
            label: Text(bill ? 'Add item' : 'Add product'),
          ),
        ),
        if (bill && rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Bill total  ${formatRupees(rows.fold<int>(0, (sum, r) => sum + r.total))}',
              style: theme.textTheme.titleMedium,
            ),
          ),
      ],
    );
  }
}
