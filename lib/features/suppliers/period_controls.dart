import 'package:flutter/material.dart';

class SupplierPeriodControls extends StatelessWidget {
  const SupplierPeriodControls({
    super.key,
    required this.range,
    required this.busy,
    required this.selectPeriod,
  });
  final DateTimeRange? range;
  final bool busy;
  final ValueChanged<DateTimeRange?> selectPeriod;
  Future<void> pickPeriod(BuildContext context) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDateRange: range,
      helpText: 'Select dates',
      saveText: 'Apply',
    );
    if (context.mounted && picked != null) selectPeriod(picked);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateUtils.dateOnly(DateTime.now());
    final month = DateTime(now.year, now.month);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        OutlinedButton.icon(
          onPressed: busy ? null : () => pickPeriod(context),
          icon: const Icon(Icons.date_range_outlined),
          label: const Text('Select dates'),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () => selectPeriod(DateTimeRange(start: month, end: now)),
          child: const Text('This month'),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () => selectPeriod(
                  DateTimeRange(
                    start: DateTime(now.year, now.month - 1),
                    end: DateTime(now.year, now.month, 0),
                  ),
                ),
          child: const Text('Last month'),
        ),
        if (range != null)
          TextButton(
            onPressed: busy ? null : () => selectPeriod(null),
            child: const Text('All dates'),
          ),
      ],
    );
  }
}
