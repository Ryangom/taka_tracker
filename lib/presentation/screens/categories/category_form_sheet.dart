import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/category_badge.dart';

/// Add / edit a category. Renaming cascades to all referencing rows.
class CategoryFormSheet extends ConsumerStatefulWidget {
  const CategoryFormSheet({super.key, this.editing});

  final CategoryView? editing;

  @override
  ConsumerState<CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends ConsumerState<CategoryFormSheet> {
  late final TextEditingController _name;
  late CategoryKind _kind;
  late String _iconKey;
  late int _colorValue;
  bool _saving = false;

  static final List<String> _iconKeys =
      CategoryIconCatalog.icons.keys.toList();

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.name ?? '');
    _kind = e?.kind ?? CategoryKind.expense;
    _iconKey = e?.iconKey ?? 'other';
    _colorValue = e?.colorValue ?? CategoryIconCatalog.colors.first.toARGB32();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Enter a name.');
      return;
    }
    final dao = ref.read(databaseProvider).categoriesDao;
    final duplicate = await dao.existsByName(
      name,
      kind: _kind.name,
      excludeId: widget.editing?.id,
    );
    if (duplicate) {
      _toast('A category with that name already exists.');
      return;
    }

    setState(() => _saving = true);
    try {
      if (widget.editing != null && widget.editing!.name != name) {
        // Rename cascades to transactions, budgets and recurring rules.
        await dao.renameWithCascade(widget.editing!.name, name);
        await dao.upsert(
          id: widget.editing!.id,
          name: name,
          kind: _kind.name,
          iconKey: _iconKey,
          colorValue: _colorValue,
          sortOrder: widget.editing!.sortOrder,
          isSystem: widget.editing!.isSystem,
        );
      } else {
        await dao.upsert(
          id: widget.editing?.id,
          name: name,
          kind: _kind.name,
          iconKey: _iconKey,
          colorValue: _colorValue,
          sortOrder: widget.editing?.sortOrder ?? 999,
          isSystem: widget.editing?.isSystem ?? false,
        );
      }
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.editing == null ? 'Add Category' : 'Edit Category',
                style: theme.textTheme.titleLarge,),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                prefixIcon: Icon(Icons.label_outline_rounded),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<CategoryKind>(
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Kind',
                prefixIcon: Icon(Icons.tune_rounded),
              ),
              items: CategoryKind.values
                  .map(
                    (k) => DropdownMenuItem(
                      value: k,
                      child: Row(
                        children: [
                          Icon(AppIcons.forCategoryKind(k), size: 18),
                          const SizedBox(width: 8),
                          Text(AppIcons.labelForCategoryKind(k)),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _kind = v ?? _kind),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _iconKey,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Icon',
                prefixIcon: Icon(Icons.interests_outlined),
              ),
              items: _iconKeys
                  .map(
                    (k) => DropdownMenuItem(
                      value: k,
                      child: Row(
                        children: [
                          Icon(CategoryIconCatalog.iconFor(k), size: 20),
                          const SizedBox(width: 8),
                          Text(k),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _iconKey = v ?? _iconKey),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final c in CategoryIconCatalog.colors)
                  ChoiceChip(
                    label: const SizedBox.shrink(),
                    avatar: CircleAvatar(
                      backgroundColor: Color(c.toARGB32()),
                      radius: 12,
                    ),
                    selected: _colorValue == c.toARGB32(),
                    onSelected: (_) =>
                        setState(() => _colorValue = c.toARGB32()),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Save'),
            ),
            if (widget.editing != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  final all = await ref
                      .read(databaseProvider)
                      .categoriesDao
                      .activeCategories();
                  if (all.length <= 1) {
                    _toast('Cannot delete the last category.');
                    return;
                  }
                  await ref
                      .read(databaseProvider)
                      .categoriesDao
                      .softDelete(widget.editing!.id);
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: Icon(Icons.delete_outline_rounded,
                    color: theme.colorScheme.error, size: 18,),
                label: Text('Delete',
                    style: TextStyle(color: theme.colorScheme.error),),
              ),
            ],
          ],
        ),
      ),
    );
  }
}