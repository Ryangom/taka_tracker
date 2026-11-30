import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/money_text.dart';
import '../quick_add/quick_add_sheet.dart';

/// Bottom sheet showing a transaction's details with Edit / Duplicate / Delete.
class TransactionDetailSheet extends ConsumerWidget {
  const TransactionDetailSheet({super.key, required this.txn});

  final TxnView txn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryBadge(
                  iconKey: CategoryIconCatalog.keyForName(txn.category),
                  colorValue:
                      CategoryIconCatalog.colorForName(txn.category).toARGB32(),
                  size: 48,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        txn.description.isEmpty ? txn.category : txn.description,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text('${txn.category} • ${txn.accountFrom}',
                          style: theme.textTheme.bodySmall,),
                    ],
                  ),
                ),
                TxnAmountText(
                  txn: txn,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${txn.date.toLocal().year}-${txn.date.toLocal().month.toString().padLeft(2, '0')}-${txn.date.toLocal().day.toString().padLeft(2, '0')}'
              '${txn.accountTo != null ? ' → ${txn.accountTo}' : ''}'
              '${txn.linkedTo != null ? ' • ${txn.linkedTo}' : ''}',
              style: theme.textTheme.bodySmall,
            ),
            if ((txn.notes ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(txn.notes!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      showQuickAdd(context, editing: txn);
                    },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(l10n?.actionEdit ?? 'Edit'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      showQuickAdd(
                        context,
                        prefill: QuickAddPrefill(
                          type: txn.type.name,
                          amountPaisa: txn.amount,
                          accountFrom: txn.accountFrom,
                          accountTo: txn.accountTo,
                          linkedTo: txn.linkedTo,
                          category: txn.category,
                          date: txn.date,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(l10n?.actionDuplicate ?? 'Duplicate'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                final db = ref.read(databaseProvider);
                await db.transactionsDao.softDelete(txn.id);
                if (context.mounted) Navigator.of(context).pop();
              },
              icon: Icon(Icons.delete_outline_rounded,
                  color: theme.colorScheme.error, size: 18,),
              label: Text(
                l10n?.actionDelete ?? 'Delete',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}