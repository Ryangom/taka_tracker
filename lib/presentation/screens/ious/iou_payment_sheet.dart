import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/form_help.dart';
import '../../widgets/money_text.dart';

/// Modal sheet to record partial payments and manage payment history for a
/// Pabo / Dibo (IOU) entry.
class IouPaymentSheet extends ConsumerStatefulWidget {
  const IouPaymentSheet({
    super.key,
    required this.iouId,
    this.initialIou,
  });

  final String iouId;
  final IouView? initialIou;

  @override
  ConsumerState<IouPaymentSheet> createState() => _IouPaymentSheetState();
}

class _IouPaymentSheetState extends ConsumerState<IouPaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  late DateTime _paidDate;
  bool _saving = false;

  static final DateFormat _dateFormat = DateFormat('d MMM yyyy');

  static DateTime _calendarDate(DateTime dt) {
    final u = dt.toUtc();
    return DateTime(u.year, u.month, u.day);
  }

  static String _formatDate(DateTime dt) =>
      _dateFormat.format(_calendarDate(dt));

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _paidDate = DateTime.utc(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _setAmountPaisa(int paisa) {
    final formatted = MoneyFormat.decimal(paisa);
    _amount.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  void _addAmountPaisa(int deltaPaisa, int maxPaisa) {
    final current = AmountParser.tryParsePaisa(_amount.text) ?? 0;
    final next = current + deltaPaisa;
    _setAmountPaisa(next > maxPaisa ? maxPaisa : next);
  }

  Future<void> _pickPaidDate() async {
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

  Future<void> _recordPayment(IouView iou) async {
    if (_saving) return;
    if (_formKey.currentState?.validate() != true) return;

    final amountPaisa = AmountParser.tryParsePaisa(_amount.text);
    if (amountPaisa == null || amountPaisa <= 0) return;

    final remaining = iou.remainingAmount;
    if (amountPaisa > remaining) return;

    final notesText = _notes.text.trim();
    final willSettle = amountPaisa >= remaining;

    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).iousDao.addPayment(
            iouId: iou.id,
            amount: amountPaisa,
            paidDate: _paidDate,
            notes: notesText.isEmpty ? null : notesText,
          );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (!mounted) return;
      _amount.clear();
      _notes.clear();
      final msg = willSettle
          ? '${iou.personName} is now fully paid.'
          : 'Recorded ${MoneyFormat.taka(amountPaisa)} payment for ${iou.personName}.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      if (willSettle) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deletePayment(IouPaymentView payment) async {
    if (_saving) return;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n?.iouDeletePaymentTitle ?? 'Delete payment?'),
        content: Text(
          l10n?.iouDeletePaymentConfirm ??
              'Removing this payment will add its amount back to the remaining balance.',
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
            child: Text(l10n?.actionDelete ?? 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).iousDao.deletePayment(payment.id);
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment deleted.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  IouView? _resolveIou(AsyncValue<List<IouView>> asyncItems) {
    final list = asyncItems.asData?.value;
    if (list != null) {
      for (final item in list) {
        if (item.id == widget.iouId) return item;
      }
      return null;
    }
    return widget.initialIou;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final iou = _resolveIou(ref.watch(iouViewsProvider));

    if (iou == null) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Entry is no longer available.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      );
    }

    final isPabo = iou.isPabo;
    final accent = isPabo ? AppColors.green : AppColors.red;
    final dirLabel = isPabo
        ? (l10n?.iouPaboShort ?? 'Pabo')
        : (l10n?.iouDiboShort ?? 'Dibo');
    final remaining = iou.remainingAmount;
    final canRecord = !iou.isPaid && remaining > 0;
    final halfRemaining = remaining ~/ 2;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FormSheetHeader(
                    title: iou.personName,
                    subtitle: l10n?.iouPaymentHistory ?? 'Payment History',
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        dirLabel,
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _SheetStat(
                                label: 'Total',
                                paisa: iou.amount,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Expanded(
                              child: _SheetStat(
                                label: l10n?.iouPaidSoFar ?? 'Paid',
                                paisa: iou.paidAmount,
                                color: AppColors.green,
                              ),
                            ),
                            Expanded(
                              child: _SheetStat(
                                label: l10n?.iouRemaining ?? 'Remaining',
                                paisa: remaining,
                                color: remaining > 0 ? accent : AppColors.green,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: iou.paidProgress,
                            minHeight: 7,
                            color: remaining == 0 ? AppColors.green : accent,
                            backgroundColor: accent.withValues(alpha: 0.15),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canRecord) ...[
                    const SizedBox(height: 16),
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _amount,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.payments_outlined),
                              prefixText: '৳ ',
                              labelText: l10n?.iouPaymentAmountLabel ??
                                  'Payment Amount',
                              hintText: '0',
                            ),
                            validator: (value) {
                              final parsed =
                                  AmountParser.tryParsePaisa(value ?? '');
                              if (parsed == null || parsed <= 0) {
                                return 'Enter a valid amount greater than 0.';
                              }
                              if (parsed > remaining) {
                                return 'Amount cannot exceed remaining ${MoneyFormat.taka(remaining)}.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ActionChip(
                                label: const Text('+500'),
                                onPressed: () =>
                                    _addAmountPaisa(50000, remaining),
                              ),
                              ActionChip(
                                label: const Text('+1,000'),
                                onPressed: () =>
                                    _addAmountPaisa(100000, remaining),
                              ),
                              if (halfRemaining >= 100)
                                ActionChip(
                                  label: Text(l10n?.iouHalfRemaining ?? 'Half'),
                                  onPressed: () =>
                                      _setAmountPaisa(halfRemaining),
                                ),
                              ActionChip(
                                label: Text(
                                  l10n?.iouFullRemaining ?? 'Full remaining',
                                ),
                                onPressed: () => _setAmountPaisa(remaining),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          FormFieldCaption(
                            label: l10n?.iouPaymentDate ?? 'Payment Date',
                            helper: 'When this partial payment was made.',
                            child: OutlinedButton.icon(
                              onPressed: _pickPaidDate,
                              icon: const Icon(
                                Icons.event_available_rounded,
                                size: 18,
                              ),
                              label: Text(_formatDate(_paidDate)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _notes,
                            maxLines: 1,
                            decoration: InputDecoration(
                              labelText: 'Notes (optional)',
                              prefixIcon:
                                  const Icon(Icons.sticky_note_2_outlined),
                              hintText: l10n?.iouPaymentNotesHint ??
                                  'e.g. bKash, Cash, 1st installment',
                            ),
                          ),
                          const SizedBox(height: 10),
                          FormImpactBanner(
                            icon: Icons.handshake_outlined,
                            text: l10n?.iouPaymentImpact ??
                                'Recording a payment updates Pabo/Dibo remaining balance only and does not alter Cash/Bank balances.',
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed:
                                _saving ? null : () => _recordPayment(iou),
                            icon: const Icon(Icons.check_rounded),
                            label: Text(
                              l10n?.iouRecordPayment ?? 'Record Payment',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    '${l10n?.iouPaymentHistory ?? 'Payment History'} (${iou.payments.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (iou.payments.isEmpty)
                    Text(
                      l10n?.iouNoPaymentsYet ?? 'No payments recorded yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final p in iou.payments)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.payments_outlined,
                                  size: 18,
                                  color: accent,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _formatDate(p.paidDate),
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (p.notes != null &&
                                          p.notes!.trim().isNotEmpty)
                                        Text(
                                          p.notes!.trim(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                MoneyText(
                                  paisa: p.amount,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.green,
                                  ),
                                ),
                                IconButton(
                                  onPressed:
                                      _saving ? null : () => _deletePayment(p),
                                  tooltip: l10n?.actionDelete ?? 'Delete',
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetStat extends StatelessWidget {
  const _SheetStat({
    required this.label,
    required this.paisa,
    required this.color,
  });

  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: MoneyText(
            paisa: paisa,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }
}
