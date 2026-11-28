import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';

class ManageCollectionsDialog extends ConsumerStatefulWidget {
  const ManageCollectionsDialog({super.key});

  @override
  ConsumerState<ManageCollectionsDialog> createState() => _ManageCollectionsDialogState();
}

class _ManageCollectionsDialogState extends ConsumerState<ManageCollectionsDialog> {
  final TextEditingController _newCollectionController = TextEditingController();
  String? _inlineError;
  bool _isBusy = false;

  @override
  void dispose() {
    _newCollectionController.dispose();
    super.dispose();
  }

  Future<void> _handleAddCollection() async {
    final name = _newCollectionController.text.trim();
    if (name.isEmpty) {
      setState(() => _inlineError = 'Enter a collection name (e.g. Combos, Sweets)');
      return;
    }

    setState(() {
      _inlineError = null;
      _isBusy = true;
    });

    final res = await ref.read(menuCollectionsProvider.notifier).addCollection(name);
    if (!mounted) return;

    setState(() => _isBusy = false);
    if (!res.success) {
      setState(() => _inlineError = res.message);
      return;
    }

    _newCollectionController.clear();
    _showStatusSnack(res.message ?? 'Collection "$name" added');
  }

  Future<void> _showRenameDialog(MenuCollection collection) async {
    final renamed = await showDialog<String>(
      context: context,
      builder: (_) => CollectionNamePromptDialog(
        title: 'Rename Collection',
        subtitle: 'All menu items in "${collection.name}" will move to the new name automatically.',
        initialValue: collection.name,
        confirmLabel: 'Rename',
      ),
    );

    if (renamed == null || renamed == collection.name || !mounted) return;

    final res = await ref.read(menuCollectionsProvider.notifier).renameCollection(collection.id, renamed);
    if (!mounted) return;
    if (!res.success) {
      _showStatusSnack(res.message ?? 'Could not rename collection', isError: true);
      return;
    }
    _showStatusSnack(res.message ?? 'Renamed "${collection.name}" to "$renamed"');
  }

  Future<void> _showDeleteDialog(
    MenuCollection collection,
    int itemCount,
    List<MenuCollection> otherCollections,
  ) async {
    if (itemCount > 0 && otherCollections.isEmpty) {
      _showStatusSnack(
        'Cannot delete the only collection while it has $itemCount item(s). Add another collection first.',
        isError: true,
      );
      return;
    }

    String? targetCategory = otherCollections.isNotEmpty ? otherCollections.first.name : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              title: Row(
                children: [
                  const Icon(Icons.delete_outline, color: Colors.red),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Delete "${collection.name}"?')),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (itemCount == 0)
                    const Text('This collection is empty and will be removed from the menu.')
                  else ...[
                    Text(
                      'This collection has $itemCount menu item(s). Choose where to move them before deleting:',
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: targetCategory,
                      decoration: const InputDecoration(
                        labelText: 'Move items to collection',
                        border: OutlineInputBorder(),
                      ),
                      items: otherCollections
                          .map((c) => DropdownMenuItem(value: c.name, child: Text(c.name)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => targetCategory = val);
                      },
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(itemCount > 0 ? 'Move Items & Delete' : 'Delete'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final res = await ref.read(menuCollectionsProvider.notifier).deleteCollection(
          collection.id,
          reassignTo: itemCount > 0 ? targetCategory : null,
        );
    if (!mounted) return;
    if (!res.success) {
      _showStatusSnack(res.message ?? 'Could not delete collection', isError: true);
      return;
    }
    _showStatusSnack(
      res.message ??
          (itemCount > 0
              ? 'Moved $itemCount item(s) to "$targetCategory" and deleted "${collection.name}"'
              : 'Deleted "${collection.name}"'),
    );
  }

  void _showStatusSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final collections = ref.watch(menuCollectionsProvider);
    final menuItems = ref.watch(menuProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeCount = collections.where((c) => c.isActive).length;

    // Precompute item count per collection name (case-insensitive)
    final countsByCollection = <String, int>{};
    for (final item in menuItems) {
      final key = item.category.trim().toLowerCase();
      countsByCollection[key] = (countsByCollection[key] ?? 0) + 1;
    }

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.collections_bookmark_outlined, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Manage Menu Collections', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text(
                  '${collections.length} collections • $activeCount visible on POS & Digital Menu',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                    color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Create new collection bar
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _newCollectionController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _handleAddCollection(),
                    onChanged: (_) {
                      if (_inlineError != null) setState(() => _inlineError = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'New Collection Name',
                      hintText: 'e.g. Thalis, Combos, Sweets, Chinese',
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      errorText: _inlineError,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: _isBusy ? null : _handleAddCollection,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Drag or use arrows to reorder how collections appear in POS & Digital Menu:',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: collections.isEmpty
                  ? const Center(child: Text('No collections yet. Add one above to organize your menu.'))
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: collections.length,
                      onReorderItem: (oldIndex, newIndex) {
                        ref.read(menuCollectionsProvider.notifier).reorderCollections(oldIndex, newIndex);
                      },
                      itemBuilder: (context, index) {
                        final col = collections[index];
                        final itemCount = countsByCollection[col.name.trim().toLowerCase()] ?? 0;
                        final others = collections.where((c) => c.id != col.id).toList();

                        return Card(
                          key: ValueKey(col.id),
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: col.isActive
                                  ? (isDark ? AppColors.darkBorder : AppColors.border)
                                  : Colors.orange.withValues(alpha: 0.4),
                            ),
                          ),
                          color: col.isActive
                              ? Theme.of(context).cardColor
                              : (isDark ? const Color(0xFF27272A) : Colors.grey.shade100),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              children: [
                                ReorderableDragStartListener(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                                    child: Icon(
                                      Icons.drag_indicator,
                                      size: 20,
                                      color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              col.name,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14,
                                                color: col.isActive ? null : AppColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                          if (!col.isActive) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: Colors.orange.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Text(
                                                'HIDDEN',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.orange,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        itemCount == 0
                                            ? 'Empty collection'
                                            : '$itemCount ${itemCount == 1 ? 'item' : 'items'}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: isDark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_upward, size: 17),
                                  tooltip: 'Move Up',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: index > 0
                                      ? () => ref.read(menuCollectionsProvider.notifier).moveCollection(col.id, -1)
                                      : null,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_downward, size: 17),
                                  tooltip: 'Move Down',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: index < collections.length - 1
                                      ? () => ref.read(menuCollectionsProvider.notifier).moveCollection(col.id, 1)
                                      : null,
                                ),
                                Tooltip(
                                  message: col.isActive ? 'Visible on POS & Digital Menu' : 'Hidden from POS & Digital Menu',
                                  child: Switch(
                                    value: col.isActive,
                                    onChanged: (_) async {
                                      final res = await ref
                                          .read(menuCollectionsProvider.notifier)
                                          .toggleCollectionActive(col.id);
                                      if (!mounted) return;
                                      if (res.message != null) _showStatusSnack(res.message!);
                                    },
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  tooltip: 'Rename Collection',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _showRenameDialog(col),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                  tooltip: 'Delete Collection',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _showDeleteDialog(col, itemCount, others),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Reusable dialog for creating or renaming a menu collection with safe controller disposal.
class CollectionNamePromptDialog extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String initialValue;
  final String hintText;
  final String confirmLabel;

  const CollectionNamePromptDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.initialValue = '',
    this.hintText = 'e.g. Sweets, Combos, Thalis',
    this.confirmLabel = 'Save',
  });

  @override
  State<CollectionNamePromptDialog> createState() => _CollectionNamePromptDialogState();
}

class _CollectionNamePromptDialogState extends State<CollectionNamePromptDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final val = _controller.text.trim();
    if (val.isEmpty) {
      setState(() => _errorText = 'Collection name cannot be empty');
      return;
    }
    Navigator.of(context).pop(val);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.subtitle != null) ...[
            Text(
              widget.subtitle!,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            decoration: InputDecoration(
              labelText: 'Collection Name',
              hintText: widget.hintText,
              border: const OutlineInputBorder(),
              errorText: _errorText,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
