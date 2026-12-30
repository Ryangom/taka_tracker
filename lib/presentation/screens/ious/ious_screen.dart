import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/iou_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import 'iou_form_sheet.dart';
import 'iou_payment_sheet.dart';

enum _DirectionFilter { all, pabo, dibo }

enum _StatusFilter { all, unpaid, partial, paid }

/// Pabo / Dibo ledger screen: tracks who owes you (Pabo) and whom you owe
/// (Dibo), with given/taken dates, due dates, 1-tap Mark Paid + paid dates,
/// and running totals.
class IousScreen extends StatefulWidget {
  const IousScreen({super.key});

  @override
  State<IousScreen> createState() => _IousScreenState();
}

class _IousScreenState extends State<IousScreen> {
  final _searchController = TextEditingController();
  bool _searching = false;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n?.iouSearchHint ?? 'Search person or notes…',
                  border: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (value) => setState(() => _searchQuery = value),
              )
            : Text(l10n?.paboDiboTitle ?? 'Pabo / Dibo'),
        actions: [
          IconButton(
            onPressed: _toggleSearch,
            tooltip: _searching
                ? (l10n?.iouCloseSearch ?? 'Close search')
                : (l10n?.actionSearch ?? 'Search'),
            icon: Icon(
              _searching ? Icons.close_rounded : Icons.search_rounded,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const IouFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
      ),
      body: IousTabBody(searchQuery: _searchQuery),
    );
  }
}

/// Reusable Pabo / Dibo ledger body hosted inside [IousScreen] and optionally
/// embedded in tabbed layouts.
class IousTabBody extends ConsumerStatefulWidget {
  const IousTabBody({
    super.key,
    this.searchQuery = '',
  });

  final String searchQuery;

  @override
  ConsumerState<IousTabBody> createState() => _IousTabBodyState();
}

class _IousTabBodyState extends ConsumerState<IousTabBody> {
  _DirectionFilter _directionFilter = _DirectionFilter.all;
  _StatusFilter _statusFilter = _StatusFilter.all;

  List<IouView> _applyFilters(List<IouView> items) {
    final q = widget.searchQuery.trim().toLowerCase();
    return items.where((item) {
      if (_directionFilter == _DirectionFilter.pabo && !item.isPabo) {
        return false;
      }
      if (_directionFilter == _DirectionFilter.dibo && !item.isDibo) {
        return false;
      }
      if (_statusFilter == _StatusFilter.unpaid && item.isPaid) {
        return false;
      }
      if (_statusFilter == _StatusFilter.partial && !item.isPartiallyPaid) {
        return false;
      }
      if (_statusFilter == _StatusFilter.paid && !item.isPaid) {
        return false;
      }
      if (q.isNotEmpty) {
        final inName = item.personName.toLowerCase().contains(q);
        final inNotes = item.notes?.toLowerCase().contains(q) ?? false;
        if (!inName && !inNotes) return false;
      }
      return true;
    }).toList();
  }

  bool get _hasActiveFilters =>
      _directionFilter != _DirectionFilter.all ||
      _statusFilter != _StatusFilter.all ||
      widget.searchQuery.trim().isNotEmpty;

  void _resetFilters() {
    setState(() {
      _directionFilter = _DirectionFilter.all;
      _statusFilter = _StatusFilter.all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final iousAsync = ref.watch(iouViewsProvider);
    final summaryAsync = ref.watch(iouSummaryProvider);

    return ResponsiveCenter(
      maxWidth: 960,
      child: iousAsync.when(
        loading: () => ListView(
          children: const [
            SkeletonCard(height: 150),
            SkeletonCard(),
            SkeletonCard(),
          ],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
        data: (items) {
          const calc = IouCalculator();
          final summary = summaryAsync.asData?.value ??
              IouSummary(
                totalPabo: calc.totalPabo(items),
                totalDibo: calc.totalDibo(items),
                net: calc.netPaboDibo(items),
                openCount: calc.openCount(items),
                paidCount: calc.paidCount(items),
              );

          if (items.isEmpty) {
            return ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                _SummaryHeaderCard(summary: summary),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 20,
                  ),
                  child: EmptyStateView(
                    icon: Icons.handshake_outlined,
                    title: l10n?.iouEmptyTitle ?? 'No Pabo / Dibo entries yet',
                    message: l10n?.iouEmptyMessage ??
                        'Track money you gave (Pabo) or borrowed (Dibo) with dates and paid status.',
                    action: FilledButton.icon(
                      onPressed: () => showAppBottomSheet<void>(
                        context: context,
                        builder: (_) => const IouFormSheet(),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(l10n?.iouAddEntry ?? 'Add Pabo / Dibo'),
                    ),
                  ),
                ),
              ],
            );
          }

          final filtered = _applyFilters(items);
          final now = DateTime.now();

          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              _SummaryHeaderCard(summary: summary),
              _FilterStrip(
                directionFilter: _directionFilter,
                statusFilter: _statusFilter,
                onDirectionChanged: (value) =>
                    setState(() => _directionFilter = value),
                onStatusChanged: (value) =>
                    setState(() => _statusFilter = value),
              ),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 20,
                  ),
                  child: EmptyStateView(
                    icon: Icons.filter_list_off_rounded,
                    title: l10n?.iouNoMatchTitle ?? 'No matching entries',
                    message: l10n?.iouNoMatchMessage ??
                        'Try switching your Pabo / Dibo or status filter.',
                    action: _hasActiveFilters
                        ? OutlinedButton.icon(
                            onPressed: _resetFilters,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(
                              l10n?.iouResetFilters ?? 'Reset Filters',
                            ),
                          )
                        : null,
                  ),
                )
              else
                ResponsiveGrid(
                  phoneColumns: 1,
                  tabletColumns: 2,
                  desktopColumns: 2,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  children: [
                    for (final iou in filtered) _IouCard(iou: iou, today: now),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryHeaderCard extends StatelessWidget {
  const _SummaryHeaderCard({required this.summary});

  final IouSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              gradient: isDark ? AppGradients.heroDark : AppGradients.hero,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.handshake_outlined,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n?.iouSummaryTitle ?? 'Pabo / Dibo Summary',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${summary.openCount} open • ${summary.paidCount} paid',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SummaryStatBox(
                        title: l10n?.totalPabo ?? 'Total Pabo',
                        subtitle: l10n?.iouOwedToMe ?? 'Owed to Me',
                        paisa: summary.totalPabo,
                        color: AppColors.green,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryStatBox(
                        title: l10n?.totalDibo ?? 'Total Dibo',
                        subtitle: l10n?.iouIOwe ?? 'I Owe',
                        paisa: summary.totalDibo,
                        color: AppColors.red,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color:
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n?.iouNetFormula ?? 'Net (Pabo − Dibo)',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    MoneyText(
                      paisa: summary.net,
                      showSign: true,
                      colorizeBySign: true,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStatBox extends StatelessWidget {
  const _SummaryStatBox({
    required this.title,
    required this.subtitle,
    required this.paisa,
    required this.color,
  });

  final String title;
  final String subtitle;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyText(
              paisa: paisa,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.directionFilter,
    required this.statusFilter,
    required this.onDirectionChanged,
    required this.onStatusChanged,
  });

  final _DirectionFilter directionFilter;
  final _StatusFilter statusFilter;
  final ValueChanged<_DirectionFilter> onDirectionChanged;
  final ValueChanged<_StatusFilter> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l10n?.labelAll ?? 'All'),
                  selected: directionFilter == _DirectionFilter.all,
                  onSelected: (_) => onDirectionChanged(_DirectionFilter.all),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n?.paboLabel ?? 'Pabo (Owed to Me)'),
                  selected: directionFilter == _DirectionFilter.pabo,
                  onSelected: (_) => onDirectionChanged(_DirectionFilter.pabo),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n?.diboLabel ?? 'Dibo (I Owe)'),
                  selected: directionFilter == _DirectionFilter.dibo,
                  onSelected: (_) => onDirectionChanged(_DirectionFilter.dibo),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l10n?.labelAllStatus ?? 'All Status'),
                  selected: statusFilter == _StatusFilter.all,
                  onSelected: (_) => onStatusChanged(_StatusFilter.all),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n?.iouUnpaid ?? 'Unpaid'),
                  selected: statusFilter == _StatusFilter.unpaid,
                  onSelected: (_) => onStatusChanged(_StatusFilter.unpaid),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n?.iouPartial ?? 'Partial'),
                  selected: statusFilter == _StatusFilter.partial,
                  onSelected: (_) => onStatusChanged(_StatusFilter.partial),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n?.iouPaid ?? 'Paid'),
                  selected: statusFilter == _StatusFilter.paid,
                  onSelected: (_) => onStatusChanged(_StatusFilter.paid),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IouCard extends ConsumerWidget {
  const _IouCard({
    required this.iou,
    required this.today,
  });

  final IouView iou;
  final DateTime today;

  static final DateFormat _dateFormat = DateFormat('d MMM yyyy');

  static String _formatDate(DateTime dt) {
    final u = dt.toUtc();
    return _dateFormat.format(DateTime(u.year, u.month, u.day));
  }

  bool get _isOverdue {
    if (iou.isPaid || iou.dueDate == null) return false;
    final todayDay = DateTime.utc(today.year, today.month, today.day);
    final due = iou.dueDate!.toUtc();
    final dueDay = DateTime.utc(due.year, due.month, due.day);
    return dueDay.isBefore(todayDay);
  }

  Future<void> _confirmMarkPaid(BuildContext context, WidgetRef ref) async {
    final pickedDate = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MarkPaidDialog(iou: iou),
    );
    if (pickedDate == null || !context.mounted) return;
    await ref.read(databaseProvider).iousDao.markPaid(
          iou.id,
          paidDate: pickedDate,
        );
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Marked ${iou.personName} as paid on ${_formatDate(pickedDate)}.',
        ),
      ),
    );
  }

  Future<void> _openPaymentSheet(BuildContext context) {
    return showAppBottomSheet<void>(
      context: context,
      builder: (_) => IouPaymentSheet(iouId: iou.id, initialIou: iou),
    );
  }

  Future<void> _markUnpaid(BuildContext context, WidgetRef ref) async {
    if (iou.payments.isNotEmpty) {
      final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            l10n?.iouReopenWithPaymentsTitle ?? 'Mark as unpaid?',
          ),
          content: Text(
            l10n?.iouReopenWithPaymentsBody ??
                'This entry has recorded payments. Marking unpaid will clear all recorded payments. To remove only one payment, open Payment History instead.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n?.actionCancel ?? 'Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n?.iouMarkUnpaid ?? 'Mark Unpaid'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await ref.read(databaseProvider).iousDao.markUnpaid(iou.id);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Marked ${iou.personName} as unpaid.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final isPabo = iou.isPabo;
    final accent = isPabo ? AppColors.green : AppColors.red;
    final givenLabel =
        isPabo ? (l10n?.iouGivenOn ?? 'Given') : (l10n?.iouTakenOn ?? 'Taken');
    final givenText = _formatDate(iou.givenDate);
    final dueText = iou.dueDate == null ? null : _formatDate(iou.dueDate!);
    final paidText = _formatDate(iou.paidDate ?? iou.givenDate);
    final overdue = _isOverdue;

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => IouFormSheet(editing: iou),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TintedIconBadge(
                    icon: isPabo
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    color: iou.isPaid
                        ? theme.colorScheme.onSurfaceVariant
                        : accent,
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          iou.personName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _PillBadge(
                              label: isPabo
                                  ? (l10n?.iouPaboShort ?? 'Pabo')
                                  : (l10n?.iouDiboShort ?? 'Dibo'),
                              color: accent,
                            ),
                            if (iou.isPaid)
                              _PillBadge(
                                label: l10n?.iouPaid ?? 'Paid',
                                color: AppColors.green,
                                icon: Icons.check_circle_outline_rounded,
                              )
                            else ...[
                              if (iou.isPartiallyPaid)
                                _PillBadge(
                                  label: l10n?.iouPartial ?? 'Partial',
                                  color: AppColors.amber,
                                  icon: Icons.timelapse_rounded,
                                ),
                              if (overdue)
                                _PillBadge(
                                  label: l10n?.statusOverdue ?? 'Overdue',
                                  color: AppColors.red,
                                  icon: Icons.error_outline_rounded,
                                ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: MoneyText(
                          paisa: iou.isPartiallyPaid
                              ? iou.remainingAmount
                              : iou.amount,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: iou.isPaid
                                ? theme.colorScheme.onSurfaceVariant
                                : accent,
                            decoration:
                                iou.isPaid ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                      if (iou.isPartiallyPaid)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'of ',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            MoneyText(
                              paisa: iou.amount,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.event_outlined,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$givenLabel: $givenText',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (dueText != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: overdue
                              ? AppColors.red
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Due: $dueText',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: overdue
                                ? AppColors.red
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: overdue ? FontWeight.w700 : null,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (iou.notes != null && iou.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  iou.notes!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (iou.isPartiallyPaid) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: iou.paidProgress,
                    minHeight: 6,
                    color: accent,
                    backgroundColor: accent.withValues(alpha: 0.14),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${l10n?.iouPaidSoFar ?? 'Paid'} ',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            MoneyText(
                              paisa: iou.paidAmount,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.green,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${l10n?.iouRemaining ?? 'Remaining'} ',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            MoneyText(
                              paisa: iou.remainingAmount,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (iou.payments.isNotEmpty) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => _openPaymentSheet(context),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant
                            .withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${l10n?.iouPaymentHistory ?? 'Payment History'} (${iou.payments.length})',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Text(
                              'Manage',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        for (final p in iou.payments.take(3))
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                Text(
                                  _formatDate(p.paidDate),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (p.notes != null &&
                                    p.notes!.trim().isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      p.notes!.trim(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ] else
                                  const Spacer(),
                                const SizedBox(width: 6),
                                MoneyText(
                                  paisa: p.amount,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (iou.payments.length > 3)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '+${iou.payments.length - 3} more',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (iou.isPaid)
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: AppColors.green,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${l10n?.iouPaidOn ?? 'Paid on'} $paidText',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _markUnpaid(context, ref),
                      child: Text(l10n?.iouMarkUnpaid ?? 'Mark Unpaid'),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (iou.isPartiallyPaid) ...[
                        FilledButton.tonalIcon(
                          onPressed: () => _openPaymentSheet(context),
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: Text(l10n?.iouAddPayment ?? 'Add Payment'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _confirmMarkPaid(context, ref),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(l10n?.iouMarkPaid ?? 'Mark Paid'),
                        ),
                      ] else ...[
                        OutlinedButton.icon(
                          onPressed: () => _openPaymentSheet(context),
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: Text(l10n?.iouAddPayment ?? 'Add Payment'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _confirmMarkPaid(context, ref),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: Text(l10n?.iouMarkPaid ?? 'Mark Paid'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkPaidDialog extends StatefulWidget {
  const _MarkPaidDialog({required this.iou});

  final IouView iou;

  @override
  State<_MarkPaidDialog> createState() => _MarkPaidDialogState();
}

class _MarkPaidDialogState extends State<_MarkPaidDialog> {
  late DateTime _paidDate;

  static final DateFormat _dateFormat = DateFormat('d MMM yyyy');

  static DateTime _calendarDate(DateTime dt) {
    final u = dt.toUtc();
    return DateTime(u.year, u.month, u.day);
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _paidDate = DateTime.utc(now.year, now.month, now.day);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _calendarDate(_paidDate),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _paidDate = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final dirLabel = widget.iou.isPabo
        ? (l10n?.iouPaboShort ?? 'Pabo')
        : (l10n?.iouDiboShort ?? 'Dibo');
    return AlertDialog(
      title: Text(l10n?.iouMarkAsPaidTitle ?? 'Mark as Paid'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.iou.personName} ($dirLabel)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          MoneyText(
            paisa: widget.iou.remainingAmount,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: widget.iou.isPabo ? AppColors.green : AppColors.red,
            ),
          ),
          if (widget.iou.isPartiallyPaid) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Remaining of ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                MoneyText(
                  paisa: widget.iou.amount,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.event_available_rounded, size: 18),
            label: Text(
              'Paid Date: ${_dateFormat.format(_calendarDate(_paidDate))}',
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n?.iouMarkPaidHelper ??
                'Settling marks this entry Paid without changing Cash/Bank '
                    'balances.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n?.actionCancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_paidDate),
          child: Text(l10n?.iouConfirmPaid ?? 'Confirm Paid'),
        ),
      ],
    );
  }
}
