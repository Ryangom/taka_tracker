import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/iou_calculator.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/form_help.dart';
import '../../widgets/money_text.dart';
import 'iou_payment_sheet.dart';

/// Add / edit / delete an informal Pabo (owed to me) or Dibo (I owe) entry.
class IouFormSheet extends ConsumerStatefulWidget {
  const IouFormSheet({
    super.key,
    this.editing,
    this.initialDirection,
  });

  final IouView? editing;
  final IouDirection? initialDirection;

  @override
  ConsumerState<IouFormSheet> createState() => _IouFormSheetState();
}

class _IouFormSheetState extends ConsumerState<IouFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _personName;
  late final TextEditingController _amount;
  late final TextEditingController _notes;
  late IouDirection _direction;
  late DateTime _givenDate;
  DateTime? _dueDate;
  late bool _isPaid;
  DateTime? _paidDate;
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
    final e = widget.editing;
    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    _direction = e?.direction ?? widget.initialDirection ?? IouDirection.pabo;
    _personName = TextEditingController(text: e?.personName ?? '');
    _amount = TextEditingController(
      text: e == null ? '' : MoneyFormat.decimal(e.amount),
    );
    _notes = TextEditingController(text: e?.notes ?? '');
    _givenDate = e?.givenDate ?? todayUtc;
    _dueDate = e?.dueDate;
    _isPaid = e?.isPaid ?? false;
    _paidDate = e?.paidDate;
  }

  @override
  void dispose() {
    _personName.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _addQuickAmount(int deltaPaisa) {
    final current = AmountParser.tryParsePaisa(_amount.text) ?? 0;
    final next = current + deltaPaisa;
    final formatted = MoneyFormat.decimal(next);
    _amount.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  Future<void> _pickGivenDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _calendarDate(_givenDate),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _givenDate = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _pickDueDate() async {
    final initial = _calendarDate(_dueDate ?? _givenDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _dueDate = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _pickPaidDate() async {
    final now = DateTime.now();
    final initial = _paidDate != null ? _calendarDate(_paidDate!) : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _paidDate = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_formKey.currentState?.validate() != true) return;

    final person = _personName.text.trim();
    final amountPaisa = AmountParser.tryParsePaisa(_amount.text);
    if (person.isEmpty || amountPaisa == null) return;

    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final notesText = _notes.text.trim();

    setState(() => _saving = true);
    try {
      final dao = ref.read(databaseProvider).iousDao;
      final savedId = await dao.upsert(
        id: widget.editing?.id,
        direction: _direction.name,
        personName: person,
        amount: amountPaisa,
        givenDate: _givenDate,
        dueDate: _dueDate,
        isPaid: _isPaid,
        paidDate: _isPaid ? (_paidDate ?? todayUtc) : null,
        notes: notesText.isEmpty ? null : notesText,
      );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop(savedId);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (_saving) return;
    final editing = widget.editing;
    if (editing == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text(
          'Remove ${editing.personName} from your Pabo / Dibo ledger?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).iousDao.softDelete(editing.id);
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final existingIous =
        ref.watch(iouViewsProvider).asData?.value ?? const <IouView>[];
    final knownPeople = const IouCalculator().knownPeople(existingIous);
    final isPabo = _direction == IouDirection.pabo;
    final dateLabel = isPabo ? 'Given' : 'Taken';
    final effectivePaidDate = _paidDate ?? DateTime.now();

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FormSheetHeader(
                      title: widget.editing == null
                          ? 'Add Pabo / Dibo'
                          : 'Edit Pabo / Dibo',
                      subtitle: l10n?.iouFormSubtitle ??
                          'Informal Pabo/Dibo tracking — it does NOT change your '
                              'Cash or Bank balances.',
                      trailing: widget.editing == null
                          ? null
                          : IconButton(
                              onPressed: _saving ? null : _delete,
                              tooltip: 'Delete entry',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: theme.colorScheme.error,
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    FormFieldCaption(
                      label: l10n?.iouFormDirectionLabel ?? 'Direction',
                      helper: isPabo
                          ? (l10n?.iouFormPaboHelper ??
                              'Pabo = money owed TO you, added to Total Pabo.')
                          : (l10n?.iouFormDiboHelper ??
                              'Dibo = money YOU owe, added to Total Dibo.'),
                      child: SegmentedButton<IouDirection>(
                        segments: const [
                          ButtonSegment<IouDirection>(
                            value: IouDirection.pabo,
                            label: Text('Pabo (I Gave)'),
                            icon: Icon(Icons.south_west_rounded, size: 18),
                          ),
                          ButtonSegment<IouDirection>(
                            value: IouDirection.dibo,
                            label: Text('Dibo (I Took)'),
                            icon: Icon(Icons.north_east_rounded, size: 18),
                          ),
                        ],
                        selected: <IouDirection>{_direction},
                        onSelectionChanged: (selection) {
                          setState(() => _direction = selection.first);
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _personName,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: 'Person Name',
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        hintText: l10n?.iouFormPersonHint ??
                            'e.g. Rahim, Office colleague',
                        helperText: l10n?.iouFormPersonHelper ??
                            'Tap a recent person chip below to reuse the exact '
                                'spelling.',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter a person name.';
                        }
                        return null;
                      },
                    ),
                    if (knownPeople.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final name in knownPeople) ...[
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  label: Text(name),
                                  avatar: const Icon(
                                    Icons.person_rounded,
                                    size: 16,
                                  ),
                                  onPressed: () {
                                    _personName.value = TextEditingValue(
                                      text: name,
                                      selection: TextSelection.collapsed(
                                        offset: name.length,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _amount,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.payments_outlined),
                        prefixText: '৳ ',
                        labelText: 'Amount',
                        hintText: l10n?.iouFormAmountHint ?? '0',
                        helperText: l10n?.iouFormAmountHelper ??
                            'Tap the quick + chips to add to the amount.',
                      ),
                      validator: (value) {
                        final parsed = AmountParser.tryParsePaisa(value ?? '');
                        if (parsed == null) {
                          return 'Enter a valid amount greater than 0.';
                        }
                        final paid = widget.editing?.recordedPaidAmount ?? 0;
                        if (paid > 0 && parsed < paid) {
                          return 'Amount cannot be less than already paid (${MoneyFormat.taka(paid)}).';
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
                          onPressed: () => _addQuickAmount(50000),
                        ),
                        ActionChip(
                          label: const Text('+1,000'),
                          onPressed: () => _addQuickAmount(100000),
                        ),
                        ActionChip(
                          label: const Text('+5,000'),
                          onPressed: () => _addQuickAmount(500000),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FormFieldCaption(
                      label: isPabo
                          ? (l10n?.iouFormGivenDateLabel ?? 'Given date')
                          : (l10n?.iouFormTakenDateLabel ?? 'Taken date'),
                      helper: l10n?.iouFormGivenHelper ??
                          'Records when the money actually changed hands.',
                      child: OutlinedButton.icon(
                        onPressed: _pickGivenDate,
                        icon: const Icon(Icons.event_rounded, size: 18),
                        label: Text(
                          '$dateLabel: ${_formatDate(_givenDate)}',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FormFieldCaption(
                      label: l10n?.iouFormDueLabel ?? 'Due date',
                      helper: l10n?.iouFormDueHelper ??
                          'Optional; triggers Overdue highlights and reminders.',
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickDueDate,
                              icon:
                                  const Icon(Icons.schedule_rounded, size: 18),
                              label: Text(
                                _dueDate == null
                                    ? 'Due Date: Optional'
                                    : 'Due: ${_formatDate(_dueDate!)}',
                              ),
                            ),
                          ),
                          if (_dueDate != null) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              onPressed: () => setState(() => _dueDate = null),
                              tooltip: 'Clear due date',
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (widget.editing != null &&
                        widget.editing!.payments.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.45),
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
                                  child: Text(
                                    '${widget.editing!.payments.length} payment${widget.editing!.payments.length == 1 ? '' : 's'} recorded',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                MoneyText(
                                  paisa: widget.editing!.paidAmount,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Text(
                                  '${l10n?.iouRemaining ?? 'Remaining'}: ',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                MoneyText(
                                  paisa: widget.editing!.remainingAmount,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                final editing = widget.editing!;
                                final nav = Navigator.of(context);
                                nav.pop();
                                showAppBottomSheet<void>(
                                  context: nav.context,
                                  builder: (_) => IouPaymentSheet(
                                    iouId: editing.id,
                                    initialIou: editing,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.history_rounded, size: 18),
                              label: Text(
                                l10n?.iouManagePayments ?? 'Manage Payments',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Marked as Paid'),
                        subtitle: Text(
                          _isPaid
                              ? 'Settled — excluded from open totals'
                              : 'Still open in Pabo / Dibo totals',
                        ),
                        activeThumbColor: AppColors.green,
                        value: _isPaid,
                        onChanged: (value) {
                          final now = DateTime.now();
                          setState(() {
                            _isPaid = value;
                            if (value && _paidDate == null) {
                              _paidDate =
                                  DateTime.utc(now.year, now.month, now.day);
                            }
                          });
                        },
                      ),
                      if (_isPaid) ...[
                        const SizedBox(height: 4),
                        FormFieldCaption(
                          label: l10n?.iouFormPaidLabel ?? 'Paid date',
                          helper: l10n?.iouFormPaidHelper ??
                              'When this entry was settled.',
                          child: OutlinedButton.icon(
                            onPressed: _pickPaidDate,
                            icon: const Icon(
                              Icons.event_available_rounded,
                              size: 18,
                              color: AppColors.green,
                            ),
                            label: Text(
                              'Paid Date: ${_formatDate(effectivePaidDate)}',
                            ),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _notes,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notes (optional)',
                        prefixIcon: const Icon(Icons.sticky_note_2_outlined),
                        hintText: l10n?.iouFormNotesHint ??
                            'e.g. Dinner split, bus fare, short-term borrow',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.6,
                  ),
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormImpactBanner(
                  icon: Icons.handshake_outlined,
                  text: l10n?.iouFormImpact ??
                      'Saving updates Pabo/Dibo totals only and does not alter '
                          'Cash/Bank balances (use Quick Add to adjust accounts).',
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_rounded),
                  label: Text(widget.editing == null ? 'Save' : 'Update'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
