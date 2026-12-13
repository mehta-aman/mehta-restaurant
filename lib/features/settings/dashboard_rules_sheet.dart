import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';

/// Owner-managed Dashboard Rules & Role Permissions panel.
/// Allows the Owner to configure which dashboard screens (tabs) and actions
/// each staff role (Father / Manager / Counter / Waiter / Kitchen) can use.
class DashboardRulesCard extends ConsumerStatefulWidget {
  const DashboardRulesCard({super.key});

  @override
  ConsumerState<DashboardRulesCard> createState() => _DashboardRulesCardState();
}

class _DashboardRulesCardState extends ConsumerState<DashboardRulesCard> {
  StaffRole _selectedRole = StaffRole.waiter;

  static const _configurableRoles = [
    StaffRole.manager,
    StaffRole.cashier,
    StaffRole.waiter,
    StaffRole.kitchen,
  ];

  String _roleLabel(StaffRole role) {
    switch (role) {
      case StaffRole.owner:
        return 'Owner';
      case StaffRole.manager:
        return 'Father / Co-Owner';
      case StaffRole.cashier:
        return 'Manager / Counter';
      case StaffRole.waiter:
        return 'Waiter';
      case StaffRole.kitchen:
        return 'Kitchen / Helper';
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentStaff = ref.watch(currentStaffProvider);
    final config = ref.watch(rolePermissionsProvider);
    final isOwner = currentStaff.role == StaffRole.owner;
    final ruleSet = config.rulesFor(_selectedRole);
    final primary = AppColors.dynamicPrimary(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.admin_panel_settings_outlined, size: 20, color: primary),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Dashboard Rules & Role Permissions',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
            ),
            if (isOwner)
              TextButton.icon(
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: const Text('Reset Role', style: TextStyle(fontSize: 12)),
                onPressed: () {
                  ref.read(rolePermissionsProvider.notifier).resetRoleToDefault(_selectedRole);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Reset ${_roleLabel(_selectedRole)} rules to default.')),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          isOwner
              ? 'Control which dashboard menus and actions are visible to Father, Manager, Waiter, and Kitchen profiles. Owner always keeps full access.'
              : 'Only the Owner can change dashboard rules and role permissions.',
          style: TextStyle(fontSize: 12, color: AppColors.dynamicTextMuted(context)),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final role in _configurableRoles)
              ChoiceChip(
                label: Text(_roleLabel(role)),
                selected: _selectedRole == role,
                selectedColor: primary.withValues(alpha: 0.16),
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: _selectedRole == role ? FontWeight.w800 : FontWeight.w600,
                  color: _selectedRole == role ? primary : AppColors.dynamicText(context),
                ),
                onSelected: (_) => setState(() => _selectedRole = role),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'VISIBLE DASHBOARD SCREENS (${_roleLabel(_selectedRole).toUpperCase()})',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.dynamicTextMuted(context),
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: AppColors.isDark(context) ? AppColors.nightElevated : AppColors.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.dynamicBorder(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0; i < DashboardModule.values.length; i++) ...[
                if (i > 0) Divider(height: 1, color: AppColors.dynamicBorder(context)),
                SwitchListTile.adaptive(
                  dense: true,
                  title: Text(
                    DashboardModule.values[i].label,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    DashboardModule.values[i].description,
                    style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                  ),
                  value: ruleSet.modules.contains(DashboardModule.values[i]),
                  onChanged: isOwner
                      ? (val) => ref
                          .read(rolePermissionsProvider.notifier)
                          .toggleModule(_selectedRole, DashboardModule.values[i], val)
                      : null,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'ALLOWED FUNCTIONS & ACTIONS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.dynamicTextMuted(context),
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: AppColors.isDark(context) ? AppColors.nightElevated : AppColors.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.dynamicBorder(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0; i < StaffCapability.values.length; i++) ...[
                if (i > 0) Divider(height: 1, color: AppColors.dynamicBorder(context)),
                SwitchListTile.adaptive(
                  dense: true,
                  title: Text(
                    StaffCapability.values[i].label,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    StaffCapability.values[i].description,
                    style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                  ),
                  value: ruleSet.capabilities.contains(StaffCapability.values[i]),
                  onChanged: isOwner
                      ? (val) => ref
                          .read(rolePermissionsProvider.notifier)
                          .toggleCapability(_selectedRole, StaffCapability.values[i], val)
                      : null,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Modal dialog wrapper so Owner can edit Dashboard Rules directly from Staff or Settings.
Future<void> showDashboardRulesDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: Column(
          children: [
            const Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(20),
                child: DashboardRulesCard(),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
