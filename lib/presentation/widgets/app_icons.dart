import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../domain/entities/entities.dart';

/// Semantic icon, label, and accent color metadata for [AccountType],
/// [TransactionType], and [CategoryKind].
class AppIcons {
  const AppIcons._();

  static IconData forAccountType(AccountType type) {
    switch (type) {
      case AccountType.cash:
        return Icons.payments_outlined;
      case AccountType.bank:
        return Icons.account_balance_rounded;
      case AccountType.mobileWallet:
        return Icons.phone_android_rounded;
      case AccountType.creditCard:
        return Icons.credit_card_rounded;
    }
  }

  static Color colorForAccountType(AccountType type) {
    switch (type) {
      case AccountType.cash:
        return AppColors.green;
      case AccountType.bank:
        return AppColors.navy;
      case AccountType.mobileWallet:
        return AppColors.teal;
      case AccountType.creditCard:
        return AppColors.red;
    }
  }

  static String labelForAccountType(AccountType type) {
    switch (type) {
      case AccountType.cash:
        return 'Cash';
      case AccountType.bank:
        return 'Bank Account';
      case AccountType.mobileWallet:
        return 'Mobile Wallet';
      case AccountType.creditCard:
        return 'Credit Card';
    }
  }

  static IconData forTransactionType(TransactionType type) {
    switch (type) {
      case TransactionType.expense:
        return Icons.north_east_rounded;
      case TransactionType.income:
        return Icons.south_west_rounded;
      case TransactionType.transfer:
        return Icons.swap_horiz_rounded;
      case TransactionType.debtPayment:
        return Icons.event_repeat_rounded;
      case TransactionType.savingsDeposit:
        return Icons.savings_outlined;
      case TransactionType.savingsWithdrawal:
        return Icons.account_balance_wallet_outlined;
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        return Icons.tune_rounded;
    }
  }

  static Color colorForTransactionType(TransactionType type) {
    switch (type) {
      case TransactionType.expense:
        return AppColors.expense;
      case TransactionType.income:
        return AppColors.income;
      case TransactionType.transfer:
        return AppColors.teal;
      case TransactionType.debtPayment:
        return AppColors.debt;
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
        return AppColors.savings;
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        return AppColors.adjustment;
    }
  }

  static IconData forCategoryKind(CategoryKind kind) {
    switch (kind) {
      case CategoryKind.expense:
        return Icons.north_east_rounded;
      case CategoryKind.income:
        return Icons.south_west_rounded;
      case CategoryKind.both:
        return Icons.compare_arrows_rounded;
    }
  }

  static String labelForCategoryKind(CategoryKind kind) {
    switch (kind) {
      case CategoryKind.expense:
        return 'Expense';
      case CategoryKind.income:
        return 'Income';
      case CategoryKind.both:
        return 'Both';
    }
  }
}

/// Compact tinted circular icon container used consistently across cards and
/// headers (accounts, loans, savings, reports).
class TintedIconBadge extends StatelessWidget {
  const TintedIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: size * 0.52),
    );
  }
}
