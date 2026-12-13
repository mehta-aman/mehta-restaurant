import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/brand_logo.dart';
import '../../core/theme.dart';
import '../../core/workspace_header.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../../services/kitchen_audio_service.dart';
import '../../services/supabase_schema_source.dart';
import '../../services/supabase_service.dart';
import '../menu/digital_menu_screen.dart';
import '../tables/add_edit_table_dialog.dart';
import '../tables/delete_table_dialog.dart';
import '../tables/table_qr_dialog.dart';
import 'dashboard_rules_sheet.dart';

enum _SettingsSection {
  storeBrand('Store & Brand', Icons.storefront_outlined, 'Logo, name, contact & theme'),
  billingTax('Billing & UPI', Icons.receipt_long_outlined, 'GST, receipts, thermal & UPI QR'),
  tablesQr('Tables & QR', Icons.table_restaurant_outlined, 'Floor layout & guest menu QR'),
  kitchenStock('Kitchen & Stock', Icons.soup_kitchen_outlined, 'Inventory tracking & KDS audio'),
  cloudSync('Cloud Database', Icons.cloud_done_outlined, 'Supabase sync & schema setup');

  final String label;
  final IconData icon;
  final String subtitle;
  const _SettingsSection(this.label, this.icon, this.subtitle);
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  _SettingsSection _activeSection = _SettingsSection.storeBrand;

  late TextEditingController _nameController;
  late TextEditingController _taglineController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;
  late TextEditingController _gstinController;
  late TextEditingController _taxRateController;
  late TextEditingController _serviceChargeController;
  late TextEditingController _prefixController;
  late TextEditingController _upiIdController;
  late TextEditingController _upiNameController;
  late TextEditingController _receiptFooterController;
  late TextEditingController _supabaseUrlController;
  late TextEditingController _supabaseKeyController;
  final TextEditingController _tableSearchController = TextEditingController();

  late int _selectedPaperWidth;
  late bool _autoPrintReceipt;

  String _tableSearchQuery = '';
  String _tableFilterSection = 'All';

  bool _isKeyObscured = true;
  bool _isConnecting = false;
  bool _isSyncing = false;
  String? _connectionFeedback;
  bool? _lastConnectionSuccess;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _nameController = TextEditingController(text: settings.restaurantName);
    _taglineController = TextEditingController(text: settings.tagline);
    _addressController = TextEditingController(text: settings.address);
    _phoneController = TextEditingController(text: settings.phone);
    _emailController = TextEditingController(text: settings.email);
    _gstinController = TextEditingController(text: settings.gstin);
    _taxRateController = TextEditingController(text: settings.taxRate.toString());
    _serviceChargeController = TextEditingController(text: settings.serviceChargeRate.toString());
    _prefixController = TextEditingController(text: settings.invoicePrefix);
    _upiIdController = TextEditingController(text: settings.upiId);
    _upiNameController = TextEditingController(text: settings.upiPayeeName);
    _receiptFooterController = TextEditingController(text: settings.receiptFooterNote);
    _selectedPaperWidth = settings.thermalPaperWidth;
    _autoPrintReceipt = settings.autoPrintReceipt;
    _supabaseUrlController = TextEditingController(text: SupabaseService.supabaseUrl);
    _supabaseKeyController = TextEditingController(text: SupabaseService.supabaseAnonKey);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _taglineController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _gstinController.dispose();
    _taxRateController.dispose();
    _serviceChargeController.dispose();
    _prefixController.dispose();
    _upiIdController.dispose();
    _upiNameController.dispose();
    _receiptFooterController.dispose();
    _supabaseUrlController.dispose();
    _supabaseKeyController.dispose();
    _tableSearchController.dispose();
    super.dispose();
  }

  bool _isSavingSettings = false;

  Future<void> _saveAllSettings() async {
    if (_isSavingSettings) return;
    setState(() => _isSavingSettings = true);
    final tax = double.tryParse(_taxRateController.text.trim()) ?? 5.0;
    final serviceCharge = double.tryParse(_serviceChargeController.text.trim()) ?? 0.0;
    final saved = await ref.read(settingsProvider.notifier).updateSettings(
          name: _nameController.text.trim(),
          tagline: _taglineController.text.trim(),
          address: _addressController.text.trim(),
          phone: _phoneController.text.trim(),
          email: _emailController.text.trim(),
          gstin: _gstinController.text.trim(),
          taxRate: tax,
          serviceChargeRate: serviceCharge,
          invoicePrefix: _prefixController.text.trim(),
          upiId: _upiIdController.text.trim(),
          upiPayeeName: _upiNameController.text.trim(),
          receiptFooterNote: _receiptFooterController.text.trim(),
          thermalPaperWidth: _selectedPaperWidth,
          autoPrintReceipt: _autoPrintReceipt,
        );
    if (!mounted) return;
    setState(() => _isSavingSettings = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Settings saved & synced.'
              : 'Database sync failed: ${SupabaseService.lastSettingsError ?? "Check connection and migration 015."}',
        ),
        backgroundColor: saved ? AppColors.statusAvailable : AppColors.expense,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<RestaurantSettings>(settingsProvider, (prev, next) {
      if (next != prev) {
        if (_nameController.text != next.restaurantName) _nameController.text = next.restaurantName;
        if (_taglineController.text != next.tagline) _taglineController.text = next.tagline;
        if (_addressController.text != next.address) _addressController.text = next.address;
        if (_phoneController.text != next.phone) _phoneController.text = next.phone;
        if (_emailController.text != next.email) _emailController.text = next.email;
        if (_gstinController.text != next.gstin) _gstinController.text = next.gstin;
        if (_taxRateController.text != next.taxRate.toString()) _taxRateController.text = next.taxRate.toString();
        if (_serviceChargeController.text != next.serviceChargeRate.toString()) {
          _serviceChargeController.text = next.serviceChargeRate.toString();
        }
        if (_prefixController.text != next.invoicePrefix) _prefixController.text = next.invoicePrefix;
        if (_upiIdController.text != next.upiId) _upiIdController.text = next.upiId;
        if (_upiNameController.text != next.upiPayeeName) _upiNameController.text = next.upiPayeeName;
        if (_receiptFooterController.text != next.receiptFooterNote) {
          _receiptFooterController.text = next.receiptFooterNote;
        }
        setState(() {
          _selectedPaperWidth = next.thermalPaperWidth;
          _autoPrintReceipt = next.autoPrintReceipt;
        });
      }
    });

    final settings = ref.watch(settingsProvider);
    final isCloudConnected = ref.watch(supabaseConnectionProvider);
    final showSaveInHeader =
        _activeSection == _SettingsSection.storeBrand || _activeSection == _SettingsSection.billingTax;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;
        final isCompact = constraints.maxWidth < 560;

        return Scaffold(
          backgroundColor: AppColors.dynamicBg(context),
          appBar: WorkspaceHeader(
            'Settings',
            subtitle: _activeSection.subtitle,
            actions: [
              if (showSaveInHeader)
                FilledButton.icon(
                  icon: _isSavingSettings
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_outlined, size: 17),
                  label: Text(
                    isCompact ? 'Save' : 'Save Changes',
                    style: WorkspaceHeader.actionStyle,
                  ),
                  onPressed: _isSavingSettings ? null : _saveAllSettings,
                ),
            ],
          ),
          body: SafeArea(
            child: isWide
                ? _buildDesktopSplit(context, settings, isCloudConnected)
                : _buildMobileLayout(context, settings, isCloudConnected),
          ),
        );
      },
    );
  }

  Widget _buildDesktopSplit(
    BuildContext context,
    RestaurantSettings settings,
    bool isCloudConnected,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Category Navigation Rail
        Container(
          width: 248,
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final section in _SettingsSection.values) ...[
                _buildCategoryTile(section, isCloudConnected: isCloudConnected),
                const SizedBox(height: 6),
              ],
            ],
          ),
        ),
        VerticalDivider(width: 1, color: AppColors.dynamicBorder(context)),
        // Focused Right Pane
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: _buildActiveSectionContent(context, settings, isCloudConnected, isCompact: false),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    RestaurantSettings settings,
    bool isCloudConnected,
  ) {
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            itemCount: _SettingsSection.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final section = _SettingsSection.values[index];
              final isSelected = _activeSection == section;
              return ChoiceChip(
                avatar: Icon(
                  section.icon,
                  size: 16,
                  color: isSelected ? Colors.white : AppColors.dynamicTextMuted(context),
                ),
                label: Text(section.label),
                selected: isSelected,
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.dynamicText(context),
                ),
                onSelected: (_) => setState(() => _activeSection = section),
              );
            },
          ),
        ),
        Divider(height: 1, color: AppColors.dynamicBorder(context)),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
            child: _buildActiveSectionContent(context, settings, isCloudConnected, isCompact: true),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryTile(_SettingsSection section, {required bool isCloudConnected}) {
    final isSelected = _activeSection == section;
    final primary = AppColors.dynamicPrimary(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _activeSection = section),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? primary.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? primary.withValues(alpha: 0.35) : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(
              section.icon,
              size: 20,
              color: isSelected ? primary : AppColors.dynamicTextMuted(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? primary : AppColors.dynamicText(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    section.subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.dynamicTextMuted(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (section == _SettingsSection.cloudSync)
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: isCloudConnected ? AppColors.income : AppColors.statusBilling,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveSectionContent(
    BuildContext context,
    RestaurantSettings settings,
    bool isCloudConnected, {
    required bool isCompact,
  }) {
    switch (_activeSection) {
      case _SettingsSection.storeBrand:
        return _buildStoreBrandSection(context, isCompact: isCompact);
      case _SettingsSection.billingTax:
        return _buildBillingTaxSection(context, settings, isCompact: isCompact);
      case _SettingsSection.tablesQr:
        return _buildTablesQrSection(context, isCompact: isCompact);
      case _SettingsSection.kitchenStock:
        return _buildKitchenStockSection(context, settings, isCompact: isCompact);
      case _SettingsSection.cloudSync:
        return _buildCloudSection(context, isCloudConnected, isCompact: isCompact);
    }
  }

  // ===========================================================================
  // 1. STORE & BRAND
  // ===========================================================================
  Widget _buildStoreBrandSection(BuildContext context, {required bool isCompact}) {
    final currentTheme = ref.watch(themeModeProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BrandLogo(size: 58, borderRadius: 14),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Store Identity & Brand',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Shown in the sidebar, guest menu, invoices, and salary payslips.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Restaurant Name',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _taglineController,
                  decoration: const InputDecoration(
                    labelText: 'Tagline / Heritage Slogan',
                    hintText: 'Since 1955 • Pure Veg Restaurant & Sweets',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addressController,
                  decoration: const InputDecoration(
                    labelText: 'Address (printed on receipts & payslips)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                if (isCompact) ...[
                  TextField(
                    controller: _phoneController,
                    decoration: const InputDecoration(labelText: 'Contact Phone', isDense: true),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailController,
                    decoration: const InputDecoration(labelText: 'Email (Optional)', isDense: true),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          decoration: const InputDecoration(labelText: 'Contact Phone', isDense: true),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _emailController,
                          decoration: const InputDecoration(labelText: 'Email (Optional)', isDense: true),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Appearance Mode',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Switch between warm daylight heritage cream and low-glare evening mode.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                ),
                const SizedBox(height: 14),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined, size: 17),
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined, size: 17),
                      label: Text('Dark'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.settings_brightness_outlined, size: 17),
                      label: Text('Auto'),
                    ),
                  ],
                  selected: {currentTheme},
                  onSelectionChanged: (sel) {
                    ref.read(themeModeProvider.notifier).setTheme(sel.first);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (ref.watch(currentStaffProvider).role == StaffRole.owner) ...[
          Card(
            child: Padding(
              padding: EdgeInsets.all(isCompact ? 16 : 22),
              child: const DashboardRulesCard(),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            icon: const Icon(Icons.save_outlined, size: 18),
            label: Text(_isSavingSettings ? 'Saving...' : 'Save Brand & Contact Settings'),
            onPressed: _isSavingSettings ? null : _saveAllSettings,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 2. BILLING, TAX & UPI
  // ===========================================================================
  Widget _buildBillingTaxSection(
    BuildContext context,
    RestaurantSettings settings, {
    required bool isCompact,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // GST Card
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Goods & Services Tax (GST)',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            settings.gstEnabled
                                ? 'Active on new bills and thermal receipts'
                                : 'Off — running without tax line items',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: settings.gstEnabled ? AppColors.income : AppColors.dynamicTextMuted(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: settings.gstEnabled,
                      activeThumbColor: AppColors.primary,
                      onChanged: (val) async {
                        final saved = await ref.read(settingsProvider.notifier).toggleGst(val);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              saved
                                  ? (val
                                        ? 'GST (${settings.taxRate}%) enabled on active & new bills.'
                                        : 'GST turned OFF — removed from active & new bills.')
                                  : 'Could not sync GST setting to database.',
                            ),
                            backgroundColor: saved ? AppColors.statusAvailable : AppColors.expense,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                if (settings.gstEnabled) ...[
                  const SizedBox(height: 14),
                  if (isCompact) ...[
                    TextField(
                      controller: _gstinController,
                      decoration: const InputDecoration(
                        labelText: 'GSTIN Number',
                        hintText: '08AAAAA0000A1Z5',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _taxRateController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'GST Rate %',
                        suffixText: '%',
                        isDense: true,
                      ),
                    ),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _gstinController,
                            decoration: const InputDecoration(
                              labelText: 'GSTIN Number',
                              hintText: '08AAAAA0000A1Z5',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: TextField(
                            controller: _taxRateController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'GST Rate %',
                              suffixText: '%',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // UPI Card
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'UPI Digital Payments',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  'Generates exact-amount UPI QR codes at checkout.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _upiIdController,
                  decoration: const InputDecoration(
                    labelText: 'UPI VPA / ID',
                    hintText: 'mehtarestaurant@okhdfcbank',
                    prefixIcon: Icon(Icons.alternate_email, size: 19),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _upiNameController,
                  decoration: const InputDecoration(
                    labelText: 'Payee Display Name',
                    prefixIcon: Icon(Icons.storefront_outlined, size: 19),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Receipt & Printer Card
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Invoices & Thermal Printer',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                if (isCompact) ...[
                  TextField(
                    controller: _prefixController,
                    decoration: const InputDecoration(
                      labelText: 'Invoice Prefix (e.g. MR-)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _selectedPaperWidth,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Thermal Roll Width', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 80, child: Text('80mm / 3-inch (Standard)')),
                      DropdownMenuItem(value: 58, child: Text('58mm / 2-inch (Compact)')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedPaperWidth = val);
                    },
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _prefixController,
                          decoration: const InputDecoration(
                            labelText: 'Invoice Prefix (e.g. MR-)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _selectedPaperWidth,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Thermal Roll Width', isDense: true),
                          items: const [
                            DropdownMenuItem(value: 80, child: Text('80mm / 3-inch (Standard)')),
                            DropdownMenuItem(value: 58, child: Text('58mm / 2-inch (Compact)')),
                          ],
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedPaperWidth = val);
                          },
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: _receiptFooterController,
                  decoration: const InputDecoration(
                    labelText: 'Receipt Footer Greeting',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-Open Print Dialog on Settlement',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Triggers receipt printing immediately after finalizing a bill',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: _autoPrintReceipt,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _autoPrintReceipt = val),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            icon: const Icon(Icons.save_outlined, size: 18),
            label: Text(_isSavingSettings ? 'Saving...' : 'Save Billing & UPI Settings'),
            onPressed: _isSavingSettings ? null : _saveAllSettings,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 3. TABLES & GUEST QR
  // ===========================================================================
  Widget _buildTablesQrSection(BuildContext context, {required bool isCompact}) {
    final tables = ref.watch(tablesProvider);
    final orders = ref.watch(ordersProvider);
    final allSections = ['All', ...{...tables.map((t) => t.section)}];
    final filteredTables = tables.where((t) {
      final matchesSection = _tableFilterSection == 'All' || t.section == _tableFilterSection;
      final q = _tableSearchQuery.toLowerCase();
      final matchesSearch = q.isEmpty ||
          t.tableNumber.toLowerCase().contains(q) ||
          t.name.toLowerCase().contains(q) ||
          t.section.toLowerCase().contains(q);
      return matchesSection && matchesSearch;
    }).toList();

    final totalSeats = tables.fold<int>(0, (sum, t) => sum + t.capacity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Guest Digital Menu & Table QR Cards',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Preview the live mobile guest menu or print table tent QR cards.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.phone_iphone, size: 17),
                      label: const Text('Preview Guest Menu'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const DigitalMenuScreen(tableNumber: 'T01')),
                        );
                      },
                    ),
                    FilledButton.icon(
                      icon: const Icon(Icons.qr_code_2, size: 17),
                      label: const Text('Print Table QR Cards'),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => TableQrCardsDialog(tables: tables),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Floor & Table Management
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Dining Tables & Floor Zones',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${tables.length} tables • $totalSeats total seats',
                            style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      icon: const Icon(Icons.add, size: 17),
                      label: Text(isCompact ? 'Add' : 'Add Table'),
                      onPressed: () => showDialog(
                        context: context,
                        builder: (_) => const AddEditTableDialog(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _tableSearchController,
                  decoration: const InputDecoration(
                    hintText: 'Search tables or floor sections...',
                    prefixIcon: Icon(Icons.search, size: 19),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _tableSearchQuery = v),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final sec in allSections) ...[
                        ChoiceChip(
                          label: Text(sec, style: const TextStyle(fontSize: 12)),
                          selected: _tableFilterSection == sec,
                          onSelected: (_) => setState(() => _tableFilterSection = sec),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (filteredTables.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No tables match the current filter.',
                        style: TextStyle(color: AppColors.dynamicTextMuted(context)),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredTables.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.dynamicBorder(context)),
                    itemBuilder: (context, index) {
                      final table = filteredTables[index];
                      final hasOrder = orders.containsKey(table.tableNumber);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.dynamicPrimary(context).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                table.tableNumber,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: AppColors.dynamicPrimary(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    table.name.isNotEmpty && table.name != table.tableNumber
                                        ? table.name
                                        : 'Table ${table.tableNumber}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                  ),
                                  Text(
                                    '${table.section} • ${table.capacity} seats${hasOrder ? " • Active Order" : ""}',
                                    style: TextStyle(fontSize: 11.5, color: AppColors.dynamicTextMuted(context)),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: table.isEnabled,
                              activeThumbColor: AppColors.primary,
                              onChanged: hasOrder
                                  ? null
                                  : (_) => ref.read(tablesProvider.notifier).toggleTableEnabled(table.tableNumber),
                            ),
                            IconButton(
                              tooltip: 'Edit Table',
                              icon: const Icon(Icons.edit_outlined, size: 19),
                              onPressed: () => showDialog(
                                context: context,
                                builder: (_) => AddEditTableDialog(table: table),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Delete Table',
                              icon: const Icon(Icons.delete_outline, size: 19, color: AppColors.expense),
                              onPressed: hasOrder
                                  ? null
                                  : () => showDialog(
                                        context: context,
                                        builder: (_) => DeleteTableDialog(table: table),
                                      ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 4. KITCHEN & STOCK
  // ===========================================================================
  Widget _buildKitchenStockSection(
    BuildContext context,
    RestaurantSettings settings, {
    required bool isCompact,
  }) {
    final isAudioEnabled = !ref.watch(kitchenAudioMutedProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Live Inventory & Stock Tracking',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              subtitle: const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Automatically decrement stock counts on packaged goods & drinks when billed, and show low-stock alerts.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              value: settings.inventoryTrackingEnabled,
              activeThumbColor: AppColors.primary,
              onChanged: (val) async {
                final saved = await ref.read(settingsProvider.notifier).toggleInventoryTracking(val);
                if (!context.mounted) return;
                if (!saved) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not sync inventory setting to database.'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 16 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Kitchen Display Audio Alerts (KDS)',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Play chimes on new KOT orders and alert when prep exceeds 15 minutes.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.dynamicTextMuted(context)),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: isAudioEnabled,
                      activeThumbColor: AppColors.primary,
                      onChanged: (enabled) => ref.read(kitchenAudioMutedProvider.notifier).setMuted(!enabled),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.notifications_active_outlined, size: 17),
                      label: const Text('Test Order Bell'),
                      onPressed: () async {
                        await KitchenAudioService.playNewOrderChime();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Kitchen Bell Chime Played!'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.warning_amber_rounded, size: 17, color: AppColors.expense),
                      label: const Text('Test Delay Alert'),
                      onPressed: () async {
                        await KitchenAudioService.playDelayedOrderAlert();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Kitchen Delay Alert Played!'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 5. CLOUD DATABASE
  // ===========================================================================
  Widget _buildCloudSection(
    BuildContext context,
    bool isCloudConnected, {
    required bool isCompact,
  }) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(isCompact ? 16 : 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isCloudConnected ? AppColors.income : AppColors.statusBilling).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isCloudConnected ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                    color: isCloudConnected ? AppColors.income : AppColors.statusBilling,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Supabase Cloud Sync',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        isCloudConnected ? 'Connected — real-time sync active' : 'Offline — running in local storage mode',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isCloudConnected ? AppColors.income : AppColors.statusBilling,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (isCloudConnected)
                  FilledButton.icon(
                    icon: _isSyncing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.sync, size: 17),
                    label: Text(_isSyncing ? 'Syncing...' : 'Sync All Data Now'),
                    onPressed: _isSyncing
                        ? null
                        : () async {
                            setState(() => _isSyncing = true);
                            await syncAllCloudData(ref);
                            setState(() => _isSyncing = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Cloud data synchronized.'),
                                  backgroundColor: AppColors.statusAvailable,
                                ),
                              );
                            }
                          },
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.code_rounded, size: 17),
                  label: const Text('SQL Schema & Setup Guide'),
                  onPressed: () => _showSupabaseGuideDialog(context),
                ),
                if (isCloudConnected)
                  TextButton.icon(
                    icon: const Icon(Icons.link_off, size: 17, color: AppColors.expense),
                    label: const Text('Disconnect', style: TextStyle(color: AppColors.expense)),
                    onPressed: () async {
                      await SupabaseService.disconnect();
                      ref.read(supabaseConnectionProvider.notifier).setConnected(false);
                      setState(() {
                        _connectionFeedback = 'Disconnected. Returned to local mode.';
                        _lastConnectionSuccess = null;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            ExpansionTile(
              initiallyExpanded: !isCloudConnected,
              tilePadding: EdgeInsets.zero,
              title: const Text(
                'Database Connection Credentials',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              children: [
                const SizedBox(height: 8),
                TextField(
                  controller: _supabaseUrlController,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Project URL',
                    hintText: 'https://xxxxxxxxxxxx.supabase.co',
                    prefixIcon: Icon(Icons.link, size: 19),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _supabaseKeyController,
                  obscureText: _isKeyObscured,
                  decoration: InputDecoration(
                    labelText: 'Supabase Anon Public Key',
                    prefixIcon: const Icon(Icons.key, size: 19),
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(_isKeyObscured ? Icons.visibility : Icons.visibility_off, size: 19),
                      onPressed: () => setState(() => _isKeyObscured = !_isKeyObscured),
                    ),
                  ),
                ),
                if (_connectionFeedback != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _connectionFeedback!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _lastConnectionSuccess == true ? AppColors.income : AppColors.expense,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton.icon(
                    icon: _isConnecting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.cable, size: 17),
                    label: Text(_isConnecting ? 'Testing...' : 'Test & Connect Database'),
                    onPressed: _isConnecting
                        ? null
                        : () async {
                            final url = _supabaseUrlController.text.trim();
                            final key = _supabaseKeyController.text.trim();
                            if (url.isEmpty || key.isEmpty) {
                              setState(() {
                                _lastConnectionSuccess = false;
                                _connectionFeedback = 'Please enter both the Supabase URL and Anon Key.';
                              });
                              return;
                            }
                            setState(() {
                              _isConnecting = true;
                              _connectionFeedback = null;
                            });
                            final result = await SupabaseService.testConnection(url: url, anonKey: key);
                            if (result.success) {
                              final saved = await SupabaseService.saveAndInitialize(url: url, anonKey: key);
                              if (saved) {
                                ref.read(supabaseConnectionProvider.notifier).setConnected(true);
                                await syncAllCloudData(ref);
                              }
                            }
                            setState(() {
                              _isConnecting = false;
                              _lastConnectionSuccess = result.success;
                              _connectionFeedback = result.message;
                            });
                          },
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showSupabaseGuideDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Supabase Setup Guide', style: TextStyle(fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '1. Open your Supabase Dashboard -> SQL Editor.\n'
                '2. To fix Menu Collections & category edits online right away, copy & run the Collection Fix SQL (014).\n'
                '3. For a brand-new database, run the Full Schema Script (and migration 013 for cloud payroll tables).',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.playlist_add_check_rounded, size: 17),
                    label: const Text('Copy Collection Fix SQL (014)'),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: kMenuCollectionsFixSql));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Collection Fix SQL (014) copied to clipboard.')),
                      );
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.tune_rounded, size: 17),
                    label: const Text('Copy Settings Fix SQL (015)'),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: kDynamicSettingsFixSql));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Settings Fix SQL (015) copied to clipboard.')),
                      );
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.admin_panel_settings_outlined, size: 17),
                    label: const Text('Copy Staff KYC & Bell SQL (016)'),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: kStaffRulesWaiterCallSql));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Staff KYC & Waiter Call SQL (016) copied to clipboard.')),
                      );
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 17),
                    label: const Text('Copy Full SQL Schema'),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: kSupabaseSchemaSql));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Full SQL Schema copied to clipboard.')),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }
}
