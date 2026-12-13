import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../billing/billing_dialog.dart';
import 'weight_dialog.dart';

class OrderScreen extends ConsumerStatefulWidget {
  final String tableNumber;

  const OrderScreen({super.key, required this.tableNumber});

  @override
  ConsumerState<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends ConsumerState<OrderScreen> {
  String _selectedCategory = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final orders = ref.read(ordersProvider);
      if (!orders.containsKey(widget.tableNumber)) {
        final settings = ref.read(settingsProvider);
        ref.read(ordersProvider.notifier).initializeOrder(
          widget.tableNumber,
          taxRate: settings.gstEnabled ? settings.taxRate : 0.0,
        );
        if (!widget.tableNumber.startsWith('Parcel')) {
          ref.read(tablesProvider.notifier).occupyTable(widget.tableNumber, 2, 'temp');
        }
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleMenu = ref.watch(salesMenuProvider);
    final orders = ref.watch(ordersProvider);
    final rawOrder = orders[widget.tableNumber];
    final settings = ref.watch(settingsProvider);
    final order = rawOrder?.copyWith(taxRate: settings.gstEnabled ? settings.taxRate : 0.0);
    final tables = ref.watch(tablesProvider);
    final currentTable = tables.where((t) => t.tableNumber == widget.tableNumber).firstOrNull;

    final categories = ref.watch(salesCategoriesProvider);
    final activeCategory = categories.contains(_selectedCategory) ? _selectedCategory : 'All';

    final filteredMenu = visibleMenu.where((item) {
      final matchesCategory = activeCategory == 'All' || item.category == activeCategory;
      final matchesSearch = item.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          item.sku.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesSearch;
    }).toList();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => _searchFocusNode.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.slash): () => _searchFocusNode.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): () {
          if (order != null && order.items.isNotEmpty) _dispatchKot(order);
        },
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () {
          if (order != null && order.items.isNotEmpty) _openBilling(order);
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: widget.tableNumber.startsWith('Parcel') ? const Color(0xFFD97706) : AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      if (widget.tableNumber.startsWith('Parcel')) ...[
                        const Icon(Icons.shopping_bag_outlined, color: Colors.white, size: 14),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        widget.tableNumber,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ],
                  ),
                ),
                if (currentTable != null && currentTable.name.isNotEmpty && currentTable.name != widget.tableNumber) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      currentTable.name,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (currentTable != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Text(
                      '${currentTable.section} • ${currentTable.capacity}p',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    order != null ? '#${order.orderNumber}' : 'New Order',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: AppColors.textSecondary),
                  ),
                ),
                if (order != null && (order.isTakeaway || widget.tableNumber.startsWith('Parcel'))) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFD97706)),
                    ),
                    child: const Text(
                      'PARCEL',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(
                  Theme.of(context).brightness == Brightness.dark
                      ? Icons.light_mode
                      : Icons.dark_mode,
                ),
                tooltip: 'Switch Theme',
                onPressed: () => ref.read(themeModeProvider.notifier).toggleTheme(),
              ),
              if (MediaQuery.of(context).size.width >= 850)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Text(
                      'Shortcuts: ⌘K Search • ⌘Enter KOT • ⌘B Bill',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isMobile = constraints.maxWidth < 750;

              final menuWidget = Column(
                children: [
                  // Search & Category Filters
                  Container(
                    color: Theme.of(context).cardColor,
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 12 : 16,
                      vertical: isMobile ? 8 : 12,
                    ),
                    child: Column(
                      children: [
                        TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onChanged: (val) => setState(() => _searchQuery = val),
                          decoration: InputDecoration(
                            hintText: isMobile
                                ? 'Search dishes or SKU...'
                                : 'Search 30+ dishes, Bikaji snacks, beverages (Press ⌘K or / to search)...',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: categories.map((cat) {
                              final isSelected = activeCategory == cat;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(cat),
                                  selected: isSelected,
                                  selectedColor: AppColors.primary,
                                  labelStyle: TextStyle(
                                    color: isSelected ? Colors.white : AppColors.textPrimary,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    fontSize: 12,
                                  ),
                                  onSelected: (_) => setState(() => _selectedCategory = cat),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // Menu Grid
                  Expanded(
                    child: filteredMenu.isEmpty
                        ? const Center(child: Text('No menu items found.'))
                        : LayoutBuilder(
                            builder: (context, gridConstraints) {
                              final width = gridConstraints.maxWidth;
                              int crossAxisCount;
                              double mainAxisExtent;
                              if (width < 450) {
                                crossAxisCount = 2;
                                mainAxisExtent = 145;
                              } else if (width < 750) {
                                crossAxisCount = 3;
                                mainAxisExtent = 140;
                              } else if (width < 1100) {
                                crossAxisCount = 3;
                                mainAxisExtent = 140;
                              } else {
                                crossAxisCount = 4;
                                mainAxisExtent = 140;
                              }

                              return GridView.builder(
                                padding: EdgeInsets.all(isMobile ? 10 : 16),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  mainAxisExtent: mainAxisExtent,
                                  crossAxisSpacing: isMobile ? 8 : 12,
                                  mainAxisSpacing: isMobile ? 8 : 12,
                                ),
                                itemCount: filteredMenu.length,
                                itemBuilder: (context, index) {
                                  final item = filteredMenu[index];
                                  return _buildMenuItemCard(item);
                                },
                              );
                            },
                          ),
                  ),
                ],
              );

              if (isMobile) {
                return Column(
                  children: [
                    Expanded(child: menuWidget),
                    _buildMobileBottomCartBar(order, settings),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(flex: 7, child: menuWidget),
                  Container(
                    width: 380,
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      border: Border(left: BorderSide(color: Theme.of(context).dividerColor)),
                    ),
                    child: _buildCartPanel(order, settings, isModal: false),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMobileBottomCartBar(Order? order, RestaurantSettings settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (order == null || order.items.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(Icons.shopping_bag_outlined, size: 18, color: AppColors.textSecondary),
              SizedBox(width: 8),
              Text(
                'Cart is empty • Tap dishes above to add',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      );
    }

    final totalItems = order.items.fold(0, (sum, i) => sum + i.quantity);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(top: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.sand)),
      ),
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.maroon, AppColors.terracotta],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
            boxShadow: [
              BoxShadow(
                color: AppColors.maroon.withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openMobileCartSheet(order, settings),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.shopping_bag_rounded, color: AppColors.gold, size: 16),
                          const SizedBox(width: 5),
                          Text(
                            '$totalItems',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '₹${order.grandTotal.toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
                        ),
                        Text(
                          settings.gstEnabled ? 'Incl. GST (${settings.taxRate}%)' : 'Subtotal • No GST',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Review Cart',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_forward_rounded, color: AppColors.gold, size: 15),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openMobileCartSheet(Order? order, RestaurantSettings settings) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final liveOrders = ref.watch(ordersProvider);
            final liveSettings = ref.watch(settingsProvider);
            final rawLive = liveOrders[widget.tableNumber];
            final liveOrder = rawLive?.copyWith(taxRate: liveSettings.gstEnabled ? liveSettings.taxRate : 0.0);
            return Container(
              height: MediaQuery.of(context).size.height * 0.86,
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                child: _buildCartPanel(liveOrder, liveSettings, isModal: true),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showItemNoteDialog(OrderItem item) async {
    final controller = TextEditingController(text: item.notes ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Kitchen Note • ${item.name}', maxLines: 2, overflow: TextOverflow.ellipsis),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'e.g. Less spicy, No onion/garlic, Extra chutney',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Save Note'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated != null && mounted) {
      ref.read(ordersProvider.notifier).updateItemNotes(widget.tableNumber, item.id, updated);
    }
  }

  Future<void> _confirmClearCart() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Clear Cart?'),
        content: Text('Remove all items currently queued for ${widget.tableNumber}?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      ref.read(ordersProvider.notifier).clearOrderItems(widget.tableNumber);
    }
  }

  Widget _buildCartPanel(Order? order, RestaurantSettings settings, {bool isModal = false}) {
    if (order == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.gold : AppColors.maroon;
    final totalItems = order.items.fold(0, (sum, i) => sum + i.quantity);

    return Column(
      children: [
        if (isModal) ...[
          const SizedBox(height: 8),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
        // Cart Header
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.nightSurface : AppColors.cream,
            border: Border(bottom: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.sand)),
          ),
          child: Row(
            children: [
              if (isModal) ...[
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 24),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 8),
              ],
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.shopping_bag_outlined, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Current Cart', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    Text(
                      '${widget.tableNumber} • $totalItems ${totalItems == 1 ? "item" : "items"}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (order.items.isNotEmpty)
                TextButton.icon(
                  onPressed: _confirmClearCart,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.expense,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: const Text('Clear', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ),

        // Items List with Modern Cards & Stepper Pills
        Expanded(
          child: order.items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.nightElevated : AppColors.cream,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.restaurant_menu_rounded,
                            size: 36,
                            color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Cart is empty',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap any dish on the menu to add it to this table.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  itemCount: order.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final item = order.items[idx];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.nightSurface : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.border),
                      ),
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
                                    Text(
                                      item.name,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, height: 1.25),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '₹${item.unitPrice.toStringAsFixed(2)} each',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '₹${item.totalPrice.toStringAsFixed(2)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                  color: isDark ? AppColors.gold : AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              // Sleek Bordered Quantity Stepper Capsule
                              Container(
                                decoration: BoxDecoration(
                                  color: isDark ? AppColors.nightElevated : AppColors.cream,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isDark ? AppColors.darkBorder : AppColors.sand,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
                                      onTap: () {
                                        ref.read(ordersProvider.notifier).updateQuantity(
                                              widget.tableNumber,
                                              item.id,
                                              item.quantity - 1,
                                            );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        child: Icon(
                                          item.quantity == 1 ? Icons.delete_outline_rounded : Icons.remove_rounded,
                                          size: 16,
                                          color: item.quantity == 1 ? AppColors.expense : accent,
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: Text(
                                        '${item.quantity}',
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                      ),
                                    ),
                                    InkWell(
                                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(20)),
                                      onTap: () {
                                        ref.read(ordersProvider.notifier).updateQuantity(
                                              widget.tableNumber,
                                              item.id,
                                              item.quantity + 1,
                                            );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        child: Icon(Icons.add_rounded, size: 16, color: accent),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _showItemNoteDialog(item),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: (item.notes != null && item.notes!.isNotEmpty)
                                        ? Colors.amber.withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: (item.notes != null && item.notes!.isNotEmpty)
                                          ? Colors.amber.shade400
                                          : (isDark ? AppColors.darkBorder : AppColors.border),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.edit_note_rounded,
                                        size: 15,
                                        color: (item.notes != null && item.notes!.isNotEmpty)
                                            ? Colors.amber.shade700
                                            : AppColors.textSecondary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        (item.notes != null && item.notes!.isNotEmpty) ? 'Edit Note' : 'Note',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: (item.notes != null && item.notes!.isNotEmpty)
                                              ? Colors.amber.shade800
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (item.notes != null && item.notes!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.shade300),
                              ),
                              child: Text(
                                'Note: ${item.notes}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark ? Colors.amber.shade200 : Colors.brown.shade800,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),

        // Checkout & Bill Summary Footer
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.nightSurface : AppColors.cream,
            border: Border(top: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.sand)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Subtotal',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                      ),
                    ),
                    Text('₹${order.subtotal.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                if (order.isTakeaway || widget.tableNumber.startsWith('Parcel')) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.takeout_dining, size: 15, color: Color(0xFFD97706)),
                          SizedBox(width: 5),
                          Text('Packaging Charge', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                      Text(
                        '₹${order.packagingCharge.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final amt in [0.0, 10.0, 15.0, 25.0])
                          ChoiceChip(
                            label: Text(amt == 0.0 ? 'Free' : '₹${amt.toInt()}', style: const TextStyle(fontSize: 11)),
                            visualDensity: VisualDensity.compact,
                            selected: order.packagingCharge == amt,
                            onSelected: (_) => ref.read(ordersProvider.notifier).updatePackagingCharge(order.tableNumber, amt),
                          ),
                      ],
                    ),
                  ),
                ],
                if (settings.gstEnabled) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'GST (${settings.taxRate}%)',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? AppColors.parchmentSecondary : AppColors.textSecondary,
                        ),
                      ),
                      Text('₹${order.taxAmount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text('Total Amount', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                    ),
                    Text(
                      '₹${order.grandTotal.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: accent),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.soup_kitchen_outlined, size: 18),
                        label: const Text('Send KOT', style: TextStyle(fontWeight: FontWeight.w700)),
                        onPressed: order.items.isEmpty
                            ? null
                            : () {
                                if (isModal) Navigator.of(context).pop();
                                _dispatchKot(order);
                              },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.maroon,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.payment_rounded, size: 18),
                        label: const Text('Bill & Pay', style: TextStyle(fontWeight: FontWeight.w700)),
                        onPressed: order.items.isEmpty
                            ? null
                            : () {
                                if (isModal) Navigator.of(context).pop();
                                _openBilling(order);
                              },
                      ),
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

  void _dispatchKot(Order order) {
    final kotNum = ref.read(kitchenTicketsProvider.notifier).sendKot(order: order);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$kotNum dispatched to Kitchen! (Chef alerted)'),
        backgroundColor: AppColors.secondary,
      ),
    );
  }

  void _openBilling(Order order) {
    showDialog(
      context: context,
      builder: (_) => BillingDialog(order: order),
    );
  }

  Widget _buildMenuItemCard(MenuItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = ref.watch(settingsProvider);
    final isSoldOut = !item.isAvailable || (settings.inventoryTrackingEnabled && item.isOutOfStock);

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: isSoldOut ? 0 : 1,
      color: isSoldOut
          ? (isDark ? AppColors.darkSurface.withValues(alpha: 0.5) : Colors.grey.shade100)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSoldOut
              ? (isDark ? AppColors.darkBorder : Colors.grey.shade300)
              : (isDark ? AppColors.darkBorder : AppColors.border),
        ),
      ),
      child: InkWell(
        onTap: isSoldOut
            ? () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${item.name} is currently SOLD OUT / Out of Stock!'),
                    backgroundColor: Colors.red,
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            : () async {
                WeighedPortion? portion;
                if (item.soldByWeight) {
                  portion = await showDialog<WeighedPortion>(
                    context: context,
                    builder: (_) => WeightDialog(item: item, canEditRate: ref.read(currentStaffProvider).canEditMenu),
                  );
                  if (!mounted || portion == null) return;
                  final current = ref.read(salesMenuProvider).where((m) => m.id == item.id).firstOrNull;
                  if (current == null || !current.isAvailable || !current.soldByWeight || current.price != item.price) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('The menu changed. Select an available item again.')),
                    );
                    return;
                  }
                }
                ref.read(ordersProvider.notifier).addItemToOrder(widget.tableNumber, item, portion: portion);
              },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        decoration: isSoldOut ? TextDecoration.lineThrough : null,
                        color: isSoldOut ? Colors.grey : null,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item.isPackaged)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF451A03) : Colors.amber.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'MRP',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.amber : Colors.brown,
                        ),
                      ),
                    ),
                ],
              ),
              if (settings.inventoryTrackingEnabled && item.isStockTracked)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      if (isSoldOut)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('Sold Out', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red)),
                        )
                      else if (item.isLowStock)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text('Only ${item.stockQuantity} left', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.orange)),
                        )
                      else
                        Text(
                          'Stock: ${item.stockQuantity}',
                          style: TextStyle(fontSize: 10, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                        ),
                    ],
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(
                    item.soldByWeight ? item.priceLabel : '₹${item.price.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isSoldOut ? Colors.grey : (isDark ? const Color(0xFFFF7043) : AppColors.primary),
                    ),
                  ))),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isSoldOut
                          ? (isDark ? AppColors.darkSurface : Colors.grey.shade200)
                          : (isDark ? AppColors.darkBorder : AppColors.primaryLight),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      isSoldOut ? Icons.block : item.soldByWeight ? Icons.scale_outlined : Icons.add,
                      size: 16,
                      color: isSoldOut
                          ? Colors.grey.shade500
                          : (isDark ? const Color(0xFFFF7043) : AppColors.primary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
