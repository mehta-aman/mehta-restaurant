import 'package:flutter/material.dart';
import '../../core/app_typography.dart';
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
  String? _notice;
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
      _notice = null;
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

    String? targetCategory;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              scrollable: true,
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
                      isExpanded: true,
                      initialValue: targetCategory,
                      decoration: const InputDecoration(
                        labelText: 'Move items to collection',
                        border: OutlineInputBorder(),
                      ),
                      items: otherCollections
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.name,
                              child: Text(c.name, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => targetCategory = val);
                      },
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: itemCount > 0 && targetCategory == null
                      ? null
                      : () => Navigator.of(ctx).pop(true),
                  child: Text(itemCount > 0 ? 'Move Items & Delete' : 'Delete'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final res = await ref
        .read(menuCollectionsProvider.notifier)
        .deleteCollection(collection.id, reassignTo: itemCount > 0 ? targetCategory : null);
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
    setState(() {
      _notice = isError ? null : message;
      _inlineError = isError ? message : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final collections = ref.watch(menuCollectionsProvider);
    final menuItems = ref.watch(catalogItemsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeCount = collections.where((c) => c.isActive).length;

    // Precompute item count per collection name (case-insensitive)
    final countsByCollection = <String, int>{};
    for (final item in menuItems) {
      final key = item.category.trim().toLowerCase();
      countsByCollection[key] = (countsByCollection[key] ?? 0) + 1;
    }

    final compact = MediaQuery.sizeOf(context).width < 600;
    final notifier = ref.read(menuCollectionsProvider.notifier);
    final currentStaff = ref.watch(currentStaffProvider);
    final canEdit = ref
        .watch(rolePermissionsProvider)
        .isCapabilityAllowed(currentStaff.role, StaffCapability.editMenu);
    if (!canEdit) {
      return const AlertDialog(content: Text('Manager/Owner menu permission required.'));
    }
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      backgroundColor: isDark ? AppColors.darkCard : Colors.white,
      child: SizedBox(
        width: 620,
        height: 600,
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Collections',
                      style: AppTypography.section,
                    ),
                  ),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
                ],
              ),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                Text(
                  '$activeCount of ${collections.length} visible on POS and digital menu',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newCollectionController,
                      enabled: !_isBusy,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _handleAddCollection(),
                      onChanged: (_) {
                        if (_inlineError != null || _notice != null) {
                          setState(() {
                            _inlineError = null;
                            _notice = null;
                          });
                        }
                      },
                      decoration: const InputDecoration(labelText: 'New Collection Name', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _isBusy ? null : _handleAddCollection, child: const Text('Add')),
                ],
              ),
              if (_inlineError != null || _notice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _inlineError ?? _notice!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: _inlineError == null ? null : Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Expanded(
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: collections.length,
                  onReorderItem: (from, to) async {
                    final res = await notifier.reorderCollections(from, to);
                    if (mounted && !res.success && res.message != null) {
                      _showStatusSnack(res.message!, isError: true);
                    }
                  },
                  itemBuilder: (context, index) {
                    final col = collections[index];
                    final count = countsByCollection[col.name.trim().toLowerCase()] ?? 0;
                    return Container(
                      key: ValueKey(col.id),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: isDark ? AppColors.darkBorder : AppColors.border),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: const MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: Padding(
                                padding: EdgeInsets.only(right: 6),
                                child: Icon(Icons.drag_indicator, size: 18),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => _showRenameDialog(col),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      col.name,
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      '$count ${count == 1 ? "item" : "items"} · ${col.isActive ? "Visible" : "Hidden"}',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (!compact)
                            TextButton.icon(
                              onPressed: () => showCollectionItems(context, col),
                              icon: const Icon(Icons.drive_file_move_outlined, size: 18),
                              label: const Text('Move items here'),
                            ),
                          Tooltip(
                            message: col.isActive
                                ? 'Hide from POS and digital menu'
                                : 'Show on POS and digital menu',
                            child: Switch(
                              value: col.isActive,
                              activeTrackColor: AppColors.income,
                              onChanged: (_) async {
                                final res = await notifier.toggleCollectionActive(col.id);
                                if (mounted) {
                                  _showStatusSnack(
                                    res.message ??
                                        '${col.name} is now ${col.isActive ? "hidden" : "visible"}.',
                                    isError: !res.success,
                                  );
                                }
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: 'Rename Collection',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _showRenameDialog(col),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Manage ${col.name}',
                            onSelected: (action) async {
                              switch (action) {
                                case 'move':
                                  await showCollectionItems(context, col);
                                case 'up':
                                  final res = await notifier.moveCollection(col.id, -1);
                                  if (mounted && !res.success && res.message != null) {
                                    _showStatusSnack(res.message!, isError: true);
                                  }
                                case 'down':
                                  final res = await notifier.moveCollection(col.id, 1);
                                  if (mounted && !res.success && res.message != null) {
                                    _showStatusSnack(res.message!, isError: true);
                                  }
                                case 'delete':
                                  _showDeleteDialog(
                                    col,
                                    count,
                                    collections.where((c) => c.id != col.id).toList(),
                                  );
                              }
                            },
                            itemBuilder: (_) => [
                              if (compact) const PopupMenuItem(value: 'move', child: Text('Move items here')),
                              PopupMenuItem(value: 'up', enabled: index > 0, child: const Text('Move Up')),
                              PopupMenuItem(
                                value: 'down',
                                enabled: index < collections.length - 1,
                                child: const Text('Move Down'),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete Collection', style: TextStyle(color: AppColors.expense)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showCollectionItems(BuildContext context, MenuCollection collection) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _MoveItemsDialog(collection.id),
  );
}

class _MoveItemsDialog extends ConsumerStatefulWidget {
  const _MoveItemsDialog(this.id);
  final String id;
  @override
  ConsumerState<_MoveItemsDialog> createState() => _MoveItemsDialogState();
}

class _MoveItemsDialogState extends ConsumerState<_MoveItemsDialog> {
  final _ids = <String>{};
  String _query = '';
  bool _saving = false;
  bool _failed = false;

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final ok = await ref.read(menuProvider.notifier).moveItemsToCollection(Set.of(_ids), widget.id);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(menuCollectionsProvider).where((c) => c.id == widget.id).firstOrNull;
    final currentStaff = ref.watch(currentStaffProvider);
    final canEdit = ref
        .watch(rolePermissionsProvider)
        .isCapabilityAllowed(currentStaff.role, StaffCapability.editMenu);
    if (target == null || !canEdit) {
      return AlertDialog(
        content: const Text('Collection unavailable.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      );
    }
    final items = ref
        .watch(catalogItemsProvider)
        .where(
          (item) =>
              item.category.trim().toLowerCase() != target.name.trim().toLowerCase() &&
              '${item.name} ${item.sku} ${item.category}'.toLowerCase().contains(_query),
        )
        .toList();
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 520,
          height: 560,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Move to ${target.name}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.section,
                ),
                if (!target.isActive) const Text('Hidden on POS and digital menu'),
                const SizedBox(height: 10),
                TextField(
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    hintText: 'Search items, SKU or collection',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
                ),
                Expanded(
                  child: items.isEmpty
                      ? const Center(child: Text('No matching items in other collections.'))
                      : ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                item.name,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${item.sku} · ${item.category.isEmpty ? 'Unassigned' : item.category}',
                              ),
                              value: _ids.contains(item.id),
                              onChanged: _saving
                                  ? null
                                  : (checked) => setState(() {
                                      if (checked == true) {
                                        _ids.add(item.id);
                                      } else {
                                        _ids.remove(item.id);
                                      }
                                    }),
                            );
                          },
                        ),
                ),
                if (_failed) const Text('Could not confirm all moves. Check the menu and retry.'),
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _ids.isEmpty || _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Move (${_ids.length})'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.subtitle != null) ...[
            Text(widget.subtitle!, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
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
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
