import 'package:flutter/material.dart';

import '../../domain/calculators/budget_calculator.dart';
import '../../domain/calculators/loan_calculator.dart';
import '../../l10n/app_localizations.dart';

/// Pill badge for [LoanStatus], [BudgetStatus] and credit-card utilization.
class StatusBadge extends StatelessWidget {
  const StatusBadge._({
    required this.label,
    required this.color,
    this.icon,
    this.loanStatus,
    this.budgetStatus,
  });

  factory StatusBadge.loan(LoanStatus status) {
    return StatusBadge._(
      label: status.label,
      color: _loanColor(status),
      icon: _loanIcon(status),
      loanStatus: status,
    );
  }

  factory StatusBadge.budget(BudgetStatus status) {
    return StatusBadge._(
      label: status.label,
      color: _budgetValueColor(status),
      icon: _budgetIcon(status),
      budgetStatus: status,
    );
  }

  /// [pct] is a fraction (0.0–1.0+). <50% green, 50–80% amber, >80% red.
  factory StatusBadge.utilization(double pct) {
    final color = pct > 0.8
        ? const Color(0xFFC0392B)
        : (pct >= 0.5 ? const Color(0xFFD98E04) : const Color(0xFF1E8E5A));
    return StatusBadge._(
      label: '${(pct * 100).round()}%',
      color: color,
    );
  }

  final String label;
  final Color color;
  final IconData? icon;
  final LoanStatus? loanStatus;
  final BudgetStatus? budgetStatus;

  String _resolvedLabel(AppLocalizations? l10n) {
    final loan = loanStatus;
    if (loan != null) {
      return switch (loan) {
        LoanStatus.cleared => l10n?.statusCleared ?? loan.label,
        LoanStatus.overdue => l10n?.statusOverdue ?? loan.label,
        LoanStatus.dueSoon => l10n?.statusDueSoon ?? loan.label,
        LoanStatus.onTrack => l10n?.statusOnTrack ?? loan.label,
      };
    }
    final budget = budgetStatus;
    if (budget != null) {
      return switch (budget) {
        BudgetStatus.none => l10n?.budgetStatusNone ?? budget.label,
        BudgetStatus.ok => l10n?.budgetStatusOk ?? budget.label,
        BudgetStatus.watch => l10n?.budgetStatusWatch ?? budget.label,
        BudgetStatus.over => l10n?.budgetStatusOver ?? budget.label,
      };
    }
    return label;
  }

  static Color _loanColor(LoanStatus status) {
    switch (status) {
      case LoanStatus.cleared:
        return const Color(0xFF1E8E5A);
      case LoanStatus.overdue:
        return const Color(0xFFC0392B);
      case LoanStatus.dueSoon:
        return const Color(0xFFD98E04);
      case LoanStatus.onTrack:
        return const Color(0xFF0F8B8D);
    }
  }

  static IconData? _loanIcon(LoanStatus status) {
    switch (status) {
      case LoanStatus.cleared:
        return Icons.check_circle_outline_rounded;
      case LoanStatus.overdue:
        return Icons.error_outline_rounded;
      case LoanStatus.dueSoon:
        return Icons.schedule_rounded;
      case LoanStatus.onTrack:
        return null;
    }
  }

  static Color _budgetValueColor(BudgetStatus status) {
    switch (status) {
      case BudgetStatus.none:
        return const Color(0xFF6B7280);
      case BudgetStatus.ok:
        return const Color(0xFF1E8E5A);
      case BudgetStatus.watch:
        return const Color(0xFFD98E04);
      case BudgetStatus.over:
        return const Color(0xFFC0392B);
    }
  }

  static IconData? _budgetIcon(BudgetStatus status) {
    switch (status) {
      case BudgetStatus.none:
        return null;
      case BudgetStatus.ok:
        return Icons.check_circle_outline_rounded;
      case BudgetStatus.watch:
        return Icons.warning_amber_rounded;
      case BudgetStatus.over:
        return Icons.error_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            _resolvedLabel(l10n),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}