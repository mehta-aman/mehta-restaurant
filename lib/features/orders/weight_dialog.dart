import 'package:flutter/material.dart';
import '../../core/app_typography.dart';

import '../../models/models.dart';

class WeightDialog extends StatefulWidget {
  const WeightDialog({super.key, required this.item, required this.canEditRate});
  final MenuItem item;
  final bool canEditRate;
  @override
  State<WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<WeightDialog> {
  final _weight = TextEditingController();
  late final _rate = TextEditingController(text: widget.item.price.toStringAsFixed(2));
  bool _kg = false;

  @override
  void dispose() {
    _weight.dispose();
    _rate.dispose();
    super.dispose();
  }

  void _setGrams(int grams) {
    _weight.text = _kg ? (grams / 1000).toString() : grams.toString();
  }

  @override
  Widget build(BuildContext context) {
    final portion = WeighedPortion.parse(_weight.text, _rate.text, kilograms: _kg);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      title: Text(
        widget.item.name,
        style: AppTypography.section,
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _rate,
              readOnly: !widget.canEditRate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Price per kg',
                prefixText: '₹ ',
                helperText: widget.canEditRate ? 'Applies to this portion only' : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _weight,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Weight', hintText: '0'),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      if (portion != null) Navigator.pop(context, portion);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<bool>(
                  value: _kg,
                  items: const [
                    DropdownMenuItem(value: false, child: Text('g')),
                    DropdownMenuItem(value: true, child: Text('kg')),
                  ],
                  onChanged: (v) => setState(() {
                    _kg = v!;
                    if (portion != null) {
                      _setGrams(portion.grams);
                    } else {
                      _weight.clear();
                    }
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final grams in [100, 250, 500, 1000])
                  ChoiceChip(
                    label: Text(grams == 1000 ? '1 kg' : '$grams g'),
                    showCheckmark: false,
                    selected: portion?.grams == grams,
                    onSelected: (_) => setState(() => _setGrams(grams)),
                  ),
              ],
            ),
            const Divider(height: 24),
            Text(
              portion == null
                  ? 'Enter a positive rate and weight in whole grams.'
                  : '${portion.label}  =  ₹${(portion.paise / 100).toStringAsFixed(2)}',
              style: TextStyle(fontSize: portion == null ? 13 : 17, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: portion == null ? null : () => Navigator.pop(context, portion),
          child: const Text('Add to order'),
        ),
      ],
    );
  }
}
