import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/payroll_calculator.dart';

/// A session-only estimate. No attendance or payments are posted from here.
class PayrollPreview extends StatefulWidget {
  final List<StaffMember> staff;
  const PayrollPreview({super.key, required this.staff});

  @override
  State<PayrollPreview> createState() => _PayrollPreviewState();
}

class _PayrollPreviewState extends State<PayrollPreview> {
  late StaffMember member = widget.staff.first;
  late StaffPayType basis = member.payType;
  DateTime month = DateUtils.dateOnly(DateTime.now());
  final days = <int, AttendanceStatus>{};
  final inputs = List.generate(5, (_) => TextEditingController());

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    days.clear();
    basis = member.payType;
    for (final input in inputs) {
      input.clear();
    }
    if (member.baseSalary > 0) {
      inputs.first.text = member.baseSalary.toStringAsFixed(2);
    }
    inputs[1].text = '8';
  }

  @override
  void dispose() {
    for (final input in inputs) {
      input.dispose();
    }
    super.dispose();
  }

  Widget _field(int index, String label) => TextField(
    controller: inputs[index],
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(labelText: label, isDense: true),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final period = PayrollCalculator.formatPeriodMonth(month);
    final count = PayrollCalculator.daysInMonth(period);
    final values = inputs
        .map(
          (input) => input.text.trim().isEmpty
              ? 0.0
              : double.tryParse(input.text.trim()) ?? double.nan,
        )
        .toList();
    final hourly = basis == StaffPayType.hourly;
    final valid =
        values.every((v) => v.isFinite && v >= 0 && v <= 99999999.99) &&
        (!hourly || (values[1] > 0 && values[1] <= 24));
    final result = !valid
        ? null
        : PayrollCalculator.computeMonthlyPayroll(
            staff: member.copyWith(payType: basis, baseSalary: values[0]),
            periodMonth: period,
            attendanceRecords: [
              for (final day in days.entries)
                StaffAttendanceRecord(
                  id: day.key.toString(),
                  staffId: member.id,
                  dateKey: PayrollCalculator.formatDateKey(
                    DateTime(month.year, month.month, day.key),
                  ),
                  status: day.value,
                  hoursWorked: !hourly
                      ? 0
                      : values[1] *
                            (day.value == AttendanceStatus.present ? 1 : 0.5),
                ),
            ],
            adjustments: [
              for (final type in PayrollAdjustmentType.values)
                StaffAdjustment(
                  id: type.name,
                  staffId: member.id,
                  type: type,
                  amount: values[2 + type.index],
                  date: month,
                  reason: 'Preview',
                ),
            ],
          );
    final currency = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    );
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      title: const Text('Payroll preview'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Estimate only. Closing discards these entries. No payment is recorded.',
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<StaffMember>(
                initialValue: member,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Staff member'),
                items: [
                  for (final person in widget.staff)
                    DropdownMenuItem(
                      value: person,
                      child: Text(person.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (person) {
                  if (person != null) {
                    setState(() {
                      member = person;
                      _reset();
                    });
                  }
                },
              ),
              Row(
                children: [
                  for (final offset in [-1, 1]) ...[
                    if (offset == 1)
                      Expanded(
                        child: Center(
                          child: Text(DateFormat('MMM yyyy').format(month)),
                        ),
                      ),
                    IconButton(
                      tooltip: offset < 0 ? 'Previous month' : 'Next month',
                      icon: Icon(
                        offset < 0 ? Icons.chevron_left : Icons.chevron_right,
                      ),
                      onPressed: () => setState(() {
                        month = DateTime(month.year, month.month + offset);
                        days.clear();
                        for (final field in inputs.skip(2)) {
                          field.clear();
                        }
                      }),
                    ),
                  ],
                ],
              ),
              DropdownButtonFormField<StaffPayType>(
                initialValue: basis,
                key: ValueKey(member.id),
                decoration: const InputDecoration(labelText: 'Pay basis'),
                items: [
                  for (final type in StaffPayType.values)
                    DropdownMenuItem(
                      value: type,
                      child: Text(member.copyWith(payType: type).payTypeLabel),
                    ),
                ],
                onChanged: (type) {
                  if (type != null && type != basis) {
                    setState(() {
                      basis = type;
                      inputs.first.clear();
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              _field(0, 'Rate (₹)'),
              if (hourly) ...[
                const SizedBox(height: 12),
                _field(1, 'Hours per full day'),
              ],
              const SizedBox(height: 12),
              const Text(
                'Tap a date once for a full day, twice for half, again to clear.',
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (days.length == count) {
                    days.clear();
                  } else {
                    for (var i = 1; i <= count; i++) {
                      days[i] = AttendanceStatus.present;
                    }
                  }
                }),
                child: Text(
                  days.length == count ? 'Clear days' : 'Select full month',
                ),
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (int i = 1; i <= count; i++)
                    SizedBox(
                      width: 48,
                      height: 44,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: days.containsKey(i)
                              ? AppColors.gold
                              : null,
                          foregroundColor: days.containsKey(i)
                              ? AppColors.maroonDeep
                              : null,
                        ),
                        onPressed: () => setState(() {
                          if (!days.containsKey(i)) {
                            days[i] = AttendanceStatus.present;
                          } else if (days[i] == AttendanceStatus.present) {
                            days[i] = AttendanceStatus.halfDay;
                          } else {
                            days.remove(i);
                          }
                        }),
                        child: Text(
                          days[i] == AttendanceStatus.halfDay ? '$i½' : '$i',
                        ),
                      ),
                    ),
                ],
              ),
              for (final type in PayrollAdjustmentType.values) ...[
                const SizedBox(height: 12),
                _field(2 + type.index, switch (type) {
                  PayrollAdjustmentType.advance => 'Outstanding advance (₹)',
                  PayrollAdjustmentType.deduction => 'Other deductions (₹)',
                  PayrollAdjustmentType.bonus => 'Bonus (₹)',
                }),
              ],
              const SizedBox(height: 12),
              if (result == null)
                const Text(
                  'Check the amounts and hours. A shift can be up to 24 hours.',
                )
              else ...[
                Text(
                  '${result.presentDays} full days • ${result.halfDays} half days',
                ),
                Text('Gross pay  ${currency.format(result.grossPay)}'),
                Text(
                  'Advance recovered  ${currency.format(result.advanceRecovery)}',
                ),
                if (result.carryForwardAdvance > 0)
                  Text(
                    'Advance remaining  ${currency.format(result.carryForwardAdvance)}',
                  ),
                if (result.unappliedDeductions > 0)
                  Text(
                    'Unapplied deductions  ${currency.format(result.unappliedDeductions)}',
                  ),
                const Divider(),
                Text(
                  'Net pay  ${currency.format(result.netPay)}',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(color: AppColors.dynamicPrimary(context)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
