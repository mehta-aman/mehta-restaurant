import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/payroll_provider.dart';
import '../../providers/restaurant_provider.dart';

final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

/// Dialog for adding a new staff member or editing an existing staff member's
/// personal KYC details, optional terminal dashboard access, and salary/wage setup.
Future<void> showStaffEditorDialog({
  required BuildContext context,
  required WidgetRef ref,
  StaffMember? existing,
}) async {
  final isEdit = existing != null;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final designationCtrl = TextEditingController(text: existing?.designation ?? '');
  final pinCtrl = TextEditingController(text: existing?.pin ?? '');
  final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
  final aadhaarCtrl = TextEditingController(text: existing?.aadhaarNumber ?? '');
  final addressCtrl = TextEditingController(text: existing?.residentialAddress ?? '');
  final emergencyCtrl = TextEditingController(text: existing?.emergencyContact ?? '');
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');
  final salaryCtrl = TextEditingController(
    text: existing != null && existing.baseSalary > 0
        ? existing.baseSalary.toStringAsFixed(0)
        : '',
  );
  final otCtrl = TextEditingController(
    text: existing != null && existing.overtimeHourlyRate > 0
        ? existing.overtimeHourlyRate.toStringAsFixed(0)
        : '',
  );

  StaffRole selectedRole = existing?.role ?? StaffRole.kitchen;
  StaffPayType selectedPayType = existing?.payType ?? StaffPayType.monthly;
  bool isActive = existing?.isActive ?? true;
  // Payroll-only helpers added by Owner do NOT require dashboard login unless turned ON
  bool hasTerminalAccess = existing?.hasTerminalAccess ?? false;
  DateTime joinedDate = existing?.joinedAt ?? DateTime.now();
  String? errorText;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            isEdit ? 'Edit Staff, KYC & Wage' : 'Add Staff Member',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Personal & KYC Details',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Full Name *',
                      hintText: 'e.g. Ramesh Kumar',
                      prefixIcon: Icon(Icons.person_outline, size: 19),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: designationCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Job Title / Designation',
                            hintText: 'e.g. Helper, Cook, Steward',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<StaffRole>(
                          initialValue: selectedRole,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Category / Role'),
                          items: StaffRole.values.map((r) {
                            final label = switch (r) {
                              StaffRole.owner => 'Owner',
                              StaffRole.manager => 'Manager (Father)',
                              StaffRole.cashier => 'Manager / Counter',
                              StaffRole.waiter => 'Waiter',
                              StaffRole.kitchen => 'Kitchen / Helper',
                            };
                            return DropdownMenuItem(
                              value: r,
                              child: Text(label, overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setDialogState(() => selectedRole = val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone / WhatsApp',
                            hintText: 'e.g. 9829012345',
                            prefixIcon: Icon(Icons.phone_outlined, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: aadhaarCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 14,
                          decoration: const InputDecoration(
                            labelText: 'Aadhaar Card No.',
                            hintText: '12-digit number',
                            counterText: '',
                            prefixIcon: Icon(Icons.badge_outlined, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addressCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Residential Address',
                      hintText: 'House / Street / Locality / City',
                      prefixIcon: Icon(Icons.home_outlined, size: 19),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: emergencyCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Emergency Contact',
                            hintText: 'Family Name & Phone',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                          ),
                          icon: const Icon(Icons.event_outlined, size: 17),
                          label: Text('Joined ${DateFormat('d MMM y').format(joinedDate)}', overflow: TextOverflow.ellipsis),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: joinedDate,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setDialogState(() => joinedDate = picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ID / Document Notes (Optional)',
                      hintText: 'e.g. Aadhaar verified, morning shift helper',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Dashboard & PIN Login Access',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Keep OFF for helpers/cooks who only need payroll & attendance.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: hasTerminalAccess,
                    onChanged: (val) => setDialogState(() => hasTerminalAccess = val),
                  ),
                  if (hasTerminalAccess) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: pinCtrl,
                      maxLength: 4,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '4-Digit Dashboard Login PIN *',
                        hintText: 'e.g. 1004',
                        counterText: '',
                        prefixIcon: Icon(Icons.pin_outlined, size: 19),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 8),
                  const Text(
                    'Salary & Wage Setup',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<StaffPayType>(
                    initialValue: selectedPayType,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pay Basis'),
                    items: const [
                      DropdownMenuItem(value: StaffPayType.monthly, child: Text('Monthly Fixed Wage', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: StaffPayType.daily, child: Text('Daily Wage', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: StaffPayType.hourly, child: Text('Hourly Rate', overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedPayType = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: salaryCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: switch (selectedPayType) {
                              StaffPayType.monthly => 'Monthly Wage (₹)',
                              StaffPayType.daily => 'Daily Rate (₹)',
                              StaffPayType.hourly => 'Hourly Rate (₹)',
                            },
                            hintText: 'e.g. 15000',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: otCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'OT Rate / Hr (₹)',
                            hintText: 'e.g. 75',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isEdit) ...[
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active Staff Member', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      value: isActive,
                      onChanged: (val) => setDialogState(() => isActive = val),
                    ),
                  ],
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: const TextStyle(color: AppColors.expense, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                final cleanPin = pinCtrl.text.trim();
                final cleanAadhaar = aadhaarCtrl.text.replaceAll(RegExp(r'\D'), '');
                final salaryText = salaryCtrl.text.trim();
                final otText = otCtrl.text.trim();
                final salary = salaryText.isEmpty ? 0.0 : double.tryParse(salaryText);
                final otRate = otText.isEmpty ? 0.0 : double.tryParse(otText);

                if (name.isEmpty) {
                  setDialogState(() => errorText = 'Staff name is required.');
                  return;
                }
                if (cleanAadhaar.isNotEmpty && cleanAadhaar.length != 12) {
                  setDialogState(() => errorText = 'Aadhaar number must be 12 digits (or leave blank).');
                  return;
                }
                if (hasTerminalAccess && cleanPin.length != 4) {
                  setDialogState(() => errorText = 'Enter a 4-digit PIN when Dashboard access is ON.');
                  return;
                }
                if (salary == null || salary < 0) {
                  setDialogState(() => errorText = 'Enter a valid non-negative salary.');
                  return;
                }
                if (otRate == null || otRate < 0) {
                  setDialogState(() => errorText = 'Enter a valid non-negative overtime rate.');
                  return;
                }

                if (isEdit) {
                  final updated = existing.copyWith(
                    name: name,
                    role: selectedRole,
                    pin: hasTerminalAccess ? (cleanPin.isEmpty ? existing.pin : cleanPin) : '',
                    phone: phoneCtrl.text.trim(),
                    payType: selectedPayType,
                    baseSalary: salary,
                    overtimeHourlyRate: otRate,
                    isActive: isActive,
                    joinedAt: joinedDate,
                    hasTerminalAccess: hasTerminalAccess,
                    designation: designationCtrl.text.trim(),
                    aadhaarNumber: cleanAadhaar,
                    residentialAddress: addressCtrl.text.trim(),
                    emergencyContact: emergencyCtrl.text.trim(),
                    notes: notesCtrl.text.trim(),
                  );
                  ref.read(staffDirectoryProvider.notifier).updateStaff(updated);
                } else {
                  ref.read(staffDirectoryProvider.notifier).addStaff(
                        name: name,
                        role: selectedRole,
                        pin: hasTerminalAccess ? cleanPin : '',
                        payType: selectedPayType,
                        baseSalary: salary,
                        overtimeHourlyRate: otRate,
                        phone: phoneCtrl.text.trim(),
                        joinedAt: joinedDate,
                        hasTerminalAccess: hasTerminalAccess,
                        designation: designationCtrl.text.trim(),
                        aadhaarNumber: cleanAadhaar,
                        residentialAddress: addressCtrl.text.trim(),
                        emergencyContact: emergencyCtrl.text.trim(),
                        notes: notesCtrl.text.trim(),
                      );
                }
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isEdit ? 'Updated "$name" compensation profile.' : 'Staff member "$name" added successfully!',
                    ),
                  ),
                );
              },
              child: Text(isEdit ? 'Save Changes' : 'Add Staff'),
            ),
          ],
        );
      },
    ),
  );
}

/// Dialog for Owner/Manager to pay ANY amount on ANY date (mid-month advance
/// payout that automatically cuts from monthly wage) or record a deduction/bonus.
/// Returns the created [StaffAdjustment] if saved, or `null` if cancelled.
Future<StaffAdjustment?> showRecordAdjustmentDialog({
  required BuildContext context,
  required WidgetRef ref,
  StaffMember? initialStaff,
  PayrollAdjustmentType initialType = PayrollAdjustmentType.advance,
}) async {
  final staffList = ref.read(staffDirectoryProvider).where((s) => s.isActive).toList();
  if (staffList.isEmpty) return null;

  StaffMember selectedStaff = initialStaff ?? staffList.first;
  PayrollAdjustmentType selectedType = initialType;
  PayrollPaymentMode paymentMode = PayrollPaymentMode.cash;
  DateTime selectedDate = DateTime.now();
  final amountCtrl = TextEditingController();
  final reasonCtrl = TextEditingController();
  String? errorText;
  StaffAdjustment? created;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final dateFmt = DateFormat('dd MMM yyyy');
        final isCutFromWage = selectedType != PayrollAdjustmentType.bonus;

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(
                selectedType == PayrollAdjustmentType.bonus
                    ? Icons.card_giftcard_rounded
                    : Icons.payments_rounded,
                color: AppColors.dynamicPrimary(context),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Pay Advance / Adjustment',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedStaff.id,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Staff Member'),
                    items: staffList
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(
                              '${s.avatarIcon} ${s.name} (${_inr.format(s.baseSalary)}${s.payCycleUnit})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      final match = staffList.where((s) => s.id == id).firstOrNull;
                      if (match != null) setDialogState(() => selectedStaff = match);
                    },
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<PayrollAdjustmentType>(
                    segments: const [
                      ButtonSegment(
                        value: PayrollAdjustmentType.advance,
                        label: Text('Mid-Month Pay', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment(
                        value: PayrollAdjustmentType.deduction,
                        label: Text('Deduction', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment(
                        value: PayrollAdjustmentType.bonus,
                        label: Text('Bonus', style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                    selected: {selectedType},
                    onSelectionChanged: (set) {
                      setDialogState(() => selectedType = set.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      hintText: 'Enter any amount, e.g. 1500',
                      prefixText: '₹ ',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [500, 1000, 2000, 5000].map((preset) {
                      return ActionChip(
                        label: Text('₹$preset'),
                        onPressed: () {
                          setDialogState(() {
                            amountCtrl.text = preset.toString();
                            errorText = null;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text(dateFmt.format(selectedDate)),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: selectedDate,
                              firstDate: DateTime(2024, 1, 1),
                              lastDate: DateTime(2030, 12, 31),
                            );
                            if (picked != null) {
                              setDialogState(() => selectedDate = picked);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<PayrollPaymentMode>(
                          initialValue: paymentMode,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Mode', isDense: true),
                          items: const [
                            DropdownMenuItem(value: PayrollPaymentMode.cash, child: Text('Cash')),
                            DropdownMenuItem(value: PayrollPaymentMode.upi, child: Text('UPI')),
                            DropdownMenuItem(value: PayrollPaymentMode.bank, child: Text('Bank')),
                          ],
                          onChanged: (mode) {
                            if (mode != null) setDialogState(() => paymentMode = mode);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonCtrl,
                    decoration: InputDecoration(
                      labelText: 'Note / Reason',
                      hintText: selectedType == PayrollAdjustmentType.advance
                          ? 'e.g. Paid mid-month cash advance'
                          : selectedType == PayrollAdjustmentType.deduction
                              ? 'e.g. Breakage / uniform deduction'
                              : 'e.g. Festival / Rush bonus',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isCutFromWage
                          ? AppColors.dynamicStatusBillBg(context)
                          : AppColors.dynamicStatusAvailBg(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isCutFromWage ? Icons.content_cut_rounded : Icons.add_circle_outline,
                          size: 16,
                          color: isCutFromWage ? AppColors.statusBilling : AppColors.income,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isCutFromWage
                                ? 'Automatically cuts from ${selectedStaff.name}\'s monthly wage payout.'
                                : 'Automatically adds to ${selectedStaff.name}\'s monthly gross payout.',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: const TextStyle(color: AppColors.expense, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final amount = double.tryParse(amountCtrl.text.trim());
                if (amount == null || amount <= 0) {
                  setDialogState(() => errorText = 'Enter an amount greater than ₹0.');
                  return;
                }
                created = ref.read(payrollAdjustmentsProvider.notifier).recordAdjustment(
                      staffId: selectedStaff.id,
                      type: selectedType,
                      amount: amount,
                      date: selectedDate,
                      reason: reasonCtrl.text.trim(),
                      paymentMode: paymentMode,
                    );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Recorded ${_inr.format(amount)} ${selectedType.name} for ${selectedStaff.name}.',
                    ),
                  ),
                );
              },
              child: const Text('Save Entry'),
            ),
          ],
        );
      },
    ),
  );
  return created;
}

/// Dialog for settling and paying the remaining monthly salary balance after
/// cutting all mid-month advances and deductions.
Future<void> showPayMonthlySalaryDialog({
  required BuildContext context,
  required WidgetRef ref,
  required StaffMember staff,
  required StaffPayrollEntry entry,
}) async {
  PayrollPaymentMode paymentMode = PayrollPaymentMode.cash;
  final refCtrl = TextEditingController();
  final notesCtrl = TextEditingController();

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Pay ${staff.name} • ${entry.periodMonth}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.isDark(context) ? AppColors.nightElevated : AppColors.cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.dynamicBorder(context)),
                    ),
                    child: Column(
                      children: [
                        _summaryLine('Earned Base + OT + Bonus', _inr.format(entry.grossPay)),
                        const SizedBox(height: 6),
                        _summaryLine(
                          'Mid-Month Advances Cut',
                          '- ${_inr.format(entry.advanceRecovery)}',
                          valueColor: AppColors.dynamicExpense(context),
                        ),
                        if (entry.deductionAmount > 0) ...[
                          const SizedBox(height: 6),
                          _summaryLine(
                            'Other Deductions',
                            '- ${_inr.format(entry.deductionAmount)}',
                            valueColor: AppColors.dynamicExpense(context),
                          ),
                        ],
                        const Divider(height: 18),
                        _summaryLine(
                          'Remaining Net Balance',
                          _inr.format(entry.netPay),
                          isBold: true,
                          valueColor: AppColors.dynamicIncome(context),
                        ),
                        if (entry.carryForwardAdvance > 0) ...[
                          const SizedBox(height: 6),
                          _summaryLine(
                            'Excess Advance Carried Forward',
                            _inr.format(entry.carryForwardAdvance),
                            valueColor: AppColors.statusBilling,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<PayrollPaymentMode>(
                    initialValue: paymentMode,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Settlement Payment Mode'),
                    items: const [
                      DropdownMenuItem(value: PayrollPaymentMode.cash, child: Text('Cash')),
                      DropdownMenuItem(value: PayrollPaymentMode.upi, child: Text('UPI Transfer')),
                      DropdownMenuItem(value: PayrollPaymentMode.bank, child: Text('Bank Transfer')),
                    ],
                    onChanged: (mode) {
                      if (mode != null) setDialogState(() => paymentMode = mode);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: refCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Transaction Ref / Voucher No. (Optional)',
                      hintText: 'e.g. UPI-9021 or Cash Voucher #14',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Remarks (Optional)',
                      hintText: 'e.g. Full and final monthly payout',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: Text('Mark Paid (${_inr.format(entry.netPay)})'),
              onPressed: () {
                final actor = ref.read(currentStaffProvider);
                ref.read(payrollRunsProvider.notifier).payMonthlySalary(
                      staff: staff,
                      periodMonth: entry.periodMonth,
                      paymentMode: paymentMode,
                      paidBy: actor.name,
                      transactionRef: refCtrl.text,
                      notes: notesCtrl.text,
                    );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Paid ${_inr.format(entry.netPay)} to ${staff.name} for ${entry.periodMonth}.',
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    ),
  );
}

Widget _summaryLine(
  String label,
  String value, {
  bool isBold = false,
  Color? valueColor,
}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Flexible(
        child: Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 13.5 : 12.5,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: isBold ? 15 : 12.5,
          fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
          color: valueColor,
        ),
      ),
    ],
  );
}
