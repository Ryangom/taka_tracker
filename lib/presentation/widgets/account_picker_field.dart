import 'package:flutter/material.dart';

import '../../domain/entities/entities.dart';
import '../../l10n/app_localizations.dart';
import 'app_icons.dart';

/// Reusable account dropdown used by Quick Add, Transfers, Recurring rules,
/// and anywhere else an account must be picked by name.
///
/// Never asserts when [selectedName] is missing from [accounts] (e.g. the
/// account was archived after selection): the unknown name stays visible as
/// the current value with an optional inline warning via
/// [showArchivedWarning], instead of silently wiping the selection.
class AccountPickerField extends StatelessWidget {
  const AccountPickerField({
    super.key,
    required this.accounts,
    required this.selectedName,
    required this.onChanged,
    required this.label,
    this.excludeAccountName,
    this.showArchivedWarning = false,
    this.validator,
    this.helperText,
    this.helperMaxLines = 2,
    this.hintText,
    this.suffixIcon,
  });

  final List<AccountView> accounts;
  final String? selectedName;
  final ValueChanged<String?> onChanged;
  final String label;

  /// Account name to omit from the list (e.g. Transfer "To account" must not
  /// equal the "From account").
  final String? excludeAccountName;

  /// Renders a subtle inline helper when [selectedName] is not present in
  /// [accounts] (archived or deleted).
  final bool showArchivedWarning;

  final String? Function(String?)? validator;

  /// Muted guidance shown under the field.
  final String? helperText;

  /// Maximum lines for [helperText] before ellipsis.
  final int? helperMaxLines;

  /// Placeholder shown when nothing is selected.
  final String? hintText;

  /// Optional trailing affordance inside the field (e.g. an info button).
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mainBadgeLabel =
        Localizations.of<AppLocalizations>(context, AppLocalizations)
            ?.mainBadge ??
        'Main';
    final visibleAccounts =
        accounts.where((a) => a.name != excludeAccountName).toList();
    final isExcludedSelection =
        selectedName != null && selectedName == excludeAccountName;
    final unknownSelection = selectedName != null &&
        !isExcludedSelection &&
        !visibleAccounts.any((a) => a.name == selectedName);
    final effectiveValue = isExcludedSelection ? null : selectedName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(effectiveValue),
          initialValue: effectiveValue,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            helperText: helperText,
            helperMaxLines: helperMaxLines,
            hintText: hintText,
            suffixIcon: suffixIcon,
          ),
          items: [
            for (final account in visibleAccounts)
              DropdownMenuItem<String>(
                value: account.name,
                child: Row(
                  children: [
                    Icon(
                      AppIcons.forAccountType(account.type),
                      size: 18,
                      color: AppIcons.colorForAccountType(account.type),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        account.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (account.isPrimary) ...[
                      const SizedBox(width: 6),
                      _MainBadge(theme: theme, label: mainBadgeLabel),
                    ],
                  ],
                ),
              ),
            if (unknownSelection)
              DropdownMenuItem<String>(
                value: selectedName,
                child: Row(
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        selectedName!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontStyle: FontStyle.italic,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: onChanged,
          validator: validator,
        ),
        if (showArchivedWarning && unknownSelection)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 12),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: theme.colorScheme.tertiary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'This account is no longer available. Pick another.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.tertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MainBadge extends StatelessWidget {
  const _MainBadge({required this.theme, required this.label});

  final ThemeData theme;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
