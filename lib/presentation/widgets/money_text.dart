import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../domain/calculators/money_format.dart';
import '../../domain/entities/entities.dart';
import '../providers.dart';

/// Renders an integer-paisa amount as a BDT `৳` figure.
///
/// - Uses tabular figures so digits align vertically.
/// - Reacts to [numberGroupingProvider] (`en_IN` vs `en_US`).
/// - Masks the value as `৳ ••••••` when [privacyModeProvider] is enabled and
///   [respectPrivacy] is `true` (the default).
/// - Optionally shows paise, a leading sign, and semantic coloring by sign.
class MoneyText extends ConsumerWidget {
  const MoneyText({
    super.key,
    required this.paisa,
    this.showDecimals = false,
    this.showSign = false,
    this.colorizeBySign = false,
    this.respectPrivacy = true,
    this.style,
  });

  final int paisa;
  final bool showDecimals;
  final bool showSign;
  final bool colorizeBySign;
  final bool respectPrivacy;
  final TextStyle? style;

  static const String _masked = '৳ ••••••';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final privacy = ref.watch(privacyModeProvider);
    final grouping = ref.watch(numberGroupingProvider);
    final banglaDigits = ref.watch(banglaDigitsProvider);

    final theme = Theme.of(context);
    final baseStyle =
        (style ?? theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    if (privacy && respectPrivacy) {
      return Text(_masked, style: baseStyle);
    }

    final Color? color = colorizeBySign
        ? (paisa < 0 ? theme.colorScheme.error : AppColors.green)
        : null;

    final text = showDecimals
        ? MoneyFormat.taka(
            paisa,
            grouping: grouping,
            banglaDigits: banglaDigits,
          )
        : MoneyFormat.takaWhole(
            paisa,
            grouping: grouping,
            banglaDigits: banglaDigits,
          );

    final display = showSign && paisa > 0 ? '+$text' : text;

    return Text(
      display,
      style: color == null ? baseStyle : baseStyle.copyWith(color: color),
    );
  }
}

/// Signed paisa value for displaying a transaction based on direction:
/// positive for inflows (`income`, `savingsWithdrawal`), negative for outflows
/// (`expense`, `debtPayment`, `savingsDeposit`), unsigned for `transfer`.
int signedPaisaFor(TxnView txn) {
  switch (txn.type) {
    case TransactionType.income:
    case TransactionType.savingsWithdrawal:
    case TransactionType.balanceAdjustmentIn:
      return txn.amount;
    case TransactionType.expense:
    case TransactionType.debtPayment:
    case TransactionType.savingsDeposit:
    case TransactionType.balanceAdjustmentOut:
      return -txn.amount;
    case TransactionType.transfer:
      return txn.amount;
  }
}

/// Renders a transaction's amount with direction-aware sign and color:
/// green `+৳` for inflows, red `-৳` for outflows, teal `৳` for transfers.
class TxnAmountText extends StatelessWidget {
  const TxnAmountText({
    super.key,
    required this.txn,
    this.showDecimals = false,
    this.style,
  });

  final TxnView txn;
  final bool showDecimals;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final isTransfer = txn.type == TransactionType.transfer;
    final baseStyle = style ?? const TextStyle(fontWeight: FontWeight.w700);
    return MoneyText(
      paisa: signedPaisaFor(txn),
      showDecimals: showDecimals,
      showSign: !isTransfer,
      colorizeBySign: !isTransfer,
      style: isTransfer ? baseStyle.copyWith(color: AppColors.teal) : baseStyle,
    );
  }
}
