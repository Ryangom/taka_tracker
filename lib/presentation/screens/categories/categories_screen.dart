import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import 'category_form_sheet.dart';

/// Manage categories (system + custom), grouped by kind.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final categories = ref.watch(categoryViewsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n?.moreCategories ?? 'Categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const CategoryFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
      ),
      body: ResponsiveCenter(
        maxWidth: 860,
        child: categories.when(
          data: (items) {
            if (items.isEmpty) {
              return EmptyStateView(
                icon: Icons.category_outlined,
                title: l10n?.categoriesEmptyTitle ?? 'No categories',
                message: l10n?.categoriesEmptyMessage ??
                    'Add a category to organize transactions.',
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
                  SectionHeader(title: _label(entry.key, l10n)),
                  for (final c in entry.value)
                    ListTile(
                      leading: CategoryBadge(
                        iconKey: c.iconKey,
                        colorValue: c.colorValue,
                      ),
                      title: Text(c.name),
                      subtitle: Text(
                        c.isSystem
                            ? (l10n?.categoriesSystem ?? 'System')
                            : (l10n?.categoriesCustom ?? 'Custom'),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => showAppBottomSheet<void>(
                        context: context,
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
      ),
    );
  }

  String _label(CategoryKind k, AppLocalizations? l10n) {
    switch (k) {
      case CategoryKind.expense:
        return l10n?.typeExpense ?? 'Expense';
      case CategoryKind.income:
        return l10n?.typeIncome ?? 'Income';
      case CategoryKind.both:
        return l10n?.categoriesBoth ?? 'Both';
    }
  }
}