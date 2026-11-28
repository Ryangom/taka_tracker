import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/state_views.dart';
import 'category_form_sheet.dart';

/// Manage categories (system + custom), grouped by kind.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoryViewsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => const CategoryFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: categories.when(
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.category_outlined,
              title: 'No categories',
              message: 'Add a category to organize transactions.',
            );
          }
          final grouped = <CategoryKind, List<CategoryView>>{};
          for (final c in items) {
            grouped.putIfAbsent(c.kind, () => []).add(c);
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final entry in grouped.entries) ...[
                SectionHeader(title: _label(entry.key)),
                for (final c in entry.value)
                  ListTile(
                    leading: CategoryBadge(
                      iconKey: c.iconKey,
                      colorValue: c.colorValue,
                    ),
                    title: Text(c.name),
                    subtitle: Text(
                      c.isSystem ? 'System' : 'Custom',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => CategoryFormSheet(editing: c),
                    ),
                  ),
              ],
            ],
          );
        },
        loading: () => ListView(
          children: const [SkeletonCard(), SkeletonCard()],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
      ),
    );
  }

  String _label(CategoryKind k) {
    switch (k) {
      case CategoryKind.expense:
        return 'Expense';
      case CategoryKind.income:
        return 'Income';
      case CategoryKind.both:
        return 'Both';
    }
  }
}