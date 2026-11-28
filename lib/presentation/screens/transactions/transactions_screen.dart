import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/entities.dart';
import '../../providers.dart';

/// Transactions list screen. Phase 1: shows active transactions grouped
/// by day. Full search/filter/swipe-to-edit lands in Phase 2.
class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(txnViewsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Transactions')),
      body: txns.when(
        data: (list) {
          if (list.isEmpty) {
            return const _EmptyState(
              icon: Icons.receipt_long_outlined,
              message: 'No transactions yet. Tap + to add one.',
            );
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final t = list[i];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  child: Icon(_iconFor(t.type), color: _colorFor(t.type)),
                ),
                title: Text(
                  t.description.isEmpty ? t.category : t.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${t.category} • ${t.accountFrom}'
                  '${t.accountTo != null ? ' → ${t.accountTo}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  _signFor(t.type) + (t.amount ~/ 100).toString(),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: _colorFor(t.type),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  IconData _iconFor(TransactionType t) {
    switch (t) {
      case TransactionType.income:
        return Icons.south_west_rounded;
      case TransactionType.expense:
        return Icons.north_east_rounded;
      case TransactionType.debtPayment:
        return Icons.credit_card_rounded;
      case TransactionType.transfer:
        return Icons.swap_horiz_rounded;
      case TransactionType.savingsDeposit:
        return Icons.savings_outlined;
      case TransactionType.savingsWithdrawal:
        return Icons.atm_rounded;
    }
  }

  Color _colorFor(TransactionType t) {
    switch (t) {
      case TransactionType.income:
        return const Color(0xFF1E8E5A);
      case TransactionType.expense:
        return const Color(0xFFC0392B);
      case TransactionType.debtPayment:
        return const Color(0xFFD98E04);
      case TransactionType.transfer:
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
        return const Color(0xFF0F8B8D);
    }
  }

  String _signFor(TransactionType t) {
    switch (t) {
      case TransactionType.income:
      case TransactionType.savingsWithdrawal:
        return '+৳';
      case TransactionType.expense:
      case TransactionType.debtPayment:
      case TransactionType.savingsDeposit:
        return '-৳';
      case TransactionType.transfer:
        return '৳';
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
