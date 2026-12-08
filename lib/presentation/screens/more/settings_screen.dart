import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../data/notifications/reminder_notification_service.dart';
import '../../../data/update/app_update_service.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_update_dialog.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../accounts/account_form_sheet.dart';

/// Live application settings persisted to local SQLite [SettingsDao] and synced
/// across devices (except device-local App Lock).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static final DateFormat _dateFmt = DateFormat('d MMM yyyy');
  bool _clearingCache = false;

  Future<void> _setSetting(
    String key,
    String value, {
    bool queueOutbox = true,
  }) async {
    await ref
        .read(databaseProvider)
        .settingsDao
        .put(key, value, queueOutbox: queueOutbox);
  }

  Future<void> _handleAppLockToggle(bool enable) async {
    final lockService = ref.read(appLockServiceProvider);
    final settingsDao = ref.read(databaseProvider).settingsDao;

    if (!enable) {
      await lockService.disableLock();
      await settingsDao.put('appLockEnabled', '0', queueOutbox: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App Lock disabled.')),
      );
      return;
    }

    final pin = await _showPinSetupDialog();
    if (pin == null) return;

    await lockService.setPin(pin);
    await settingsDao.put('appLockEnabled', '1', queueOutbox: false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('App Lock enabled.')),
    );
  }

  Future<String?> _showPinSetupDialog() {
    final formKey = GlobalKey<FormState>();
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set 4-Digit PIN'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Choose a 4-digit PIN to unlock Taka Tracker. You can also use '
                'device biometrics when supported.',
              ),
              const SizedBox(height: 6),
              Text(
                l10n?.settingsPinStorageNote ??
                    'Stored only on this device — not synced to cloud',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: '4-Digit PIN',
                  counterText: '',
                ),
                validator: (v) {
                  if (v == null || v.length != 4) {
                    return 'Enter a 4-digit PIN.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Confirm PIN',
                  counterText: '',
                ),
                validator: (v) {
                  if (v != pinCtrl.text) {
                    return 'PINs do not match.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n?.actionCancel ?? 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(pinCtrl.text);
              }
            },
            child: const Text('Enable Lock'),
          ),
        ],
      ),
    ).whenComplete(() {
      pinCtrl.dispose();
      confirmCtrl.dispose();
    });
  }

  Future<void> _pickTrackingStartDate(DateTime current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current.toLocal(),
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null) return;
    await ref.read(databaseProvider).settingsDao.putDate(
          'trackingStartDate',
          DateTime.utc(picked.year, picked.month, picked.day),
        );
  }

  Future<void> _handleEnableNotifications() async {
    final service = ref.read(reminderNotificationServiceProvider);
    final granted = await service.requestPermissions();
    final reminders = await ref.read(scheduledRemindersProvider.future);
    if (granted) {
      await service.syncReminders(reminders);
    }
    if (!mounted) return;
    final count = reminders.length;
    final message = granted
        ? (count == 0
            ? 'Notifications enabled. No upcoming reminders scheduled.'
            : 'Notifications enabled. Synced $count upcoming '
                '${count == 1 ? 'reminder' : 'reminders'}.')
        : 'Notification permission was not granted.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _handleSendTestReminder() async {
    await ref.read(reminderNotificationServiceProvider).sendTestReminder();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test reminder sent.')),
    );
  }

  Future<void> _pickMainBankAccount() async {
    final accounts = await ref.read(accountViewsProvider.future);
    final banks = accounts.where((a) => a.type == AccountType.bank).toList();
    if (!mounted) return;

    if (banks.isEmpty) {
      final result = await showAppBottomSheet<Object?>(
        context: context,
        builder: (_) => const AccountFormSheet(initialType: AccountType.bank),
      );
      if (!mounted) return;
      if (result is! String) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Add a bank account first to set a Main Bank.'),
          ),
        );
        return;
      }
      final settingsDao = ref.read(databaseProvider).settingsDao;
      final existingMainId = await settingsDao.getMainBankAccountId();
      final updated = await ref.read(accountViewsProvider.future);
      if (!mounted) return;
      final createdAccount = updated.where((a) => a.id == result).firstOrNull;
      if (existingMainId == null &&
          createdAccount != null &&
          createdAccount.type == AccountType.bank) {
        await _setMainBank(createdAccount);
      } else if (existingMainId == result && createdAccount != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Main Bank Account set to ${createdAccount.name}'),
          ),
        );
      }
      return;
    }

    const addBankAction = '__add_bank__';
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final currentId = ref.read(mainBankAccountIdProvider);
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n?.mainBankAccount ?? 'Main Bank Account'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n?.settingsMainBankHelper ??
                    'Used as default source account for income, transfers, '
                        'EMIs, and savings',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 8),
              for (final bank in banks)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    bank.id == currentId
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: bank.id == currentId
                        ? Theme.of(ctx).colorScheme.primary
                        : Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                  title: Text(bank.name),
                  onTap: () => Navigator.of(ctx).pop(bank.id),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(addBankAction),
            child: Text(l10n?.settingsAddBank ?? 'Add Bank'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n?.actionCancel ?? 'Cancel'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (selected == addBankAction) {
      await showAppBottomSheet<Object?>(
        context: context,
        builder: (_) => const AccountFormSheet(initialType: AccountType.bank),
      );
      return;
    }
    if (selected == null || selected == currentId) return;
    final bank = banks.firstWhere((b) => b.id == selected);
    await _setMainBank(bank);
  }

  Future<void> _setMainBank(AccountView bank) async {
    await ref.read(databaseProvider).settingsDao.setMainBankAccountId(bank.id);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Main Bank Account set to ${bank.name}')),
    );
  }

  Future<void> _showEditFullNameDialog(String currentName) async {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final formKey = GlobalKey<FormState>();
    final ctrl = TextEditingController(text: currentName);

    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n?.settingsEditFullName ?? 'Edit Full Name'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            textCapitalization: TextCapitalization.words,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n?.settingsFullName ?? 'Full Name',
              hintText: 'Your display name',
              helperText: l10n?.settingsFullNameHelper ??
                  'Displayed in your Profile and Sync screens',
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return 'Please enter your name.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n?.actionCancel ?? 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(ctrl.text.trim());
              }
            },
            child: Text(l10n?.quickAddSave ?? 'Save'),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);

    if (newName == null || !mounted) return;
    try {
      await ref.read(authServiceProvider).updateDisplayName(newName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Display name updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update name: $e')),
      );
    }
  }

  Future<void> _confirmClearCacheAndResync(int pendingCount) async {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final warning = pendingCount > 0
        ? 'You currently have $pendingCount unsynced local '
            '${pendingCount == 1 ? 'change' : 'changes'} that will be lost. '
            'Local rows will be cleared and re-downloaded from Supabase.'
        : 'All locally cached rows on this device will be cleared and '
            're-downloaded from your Supabase account.';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Local Cache & Re-sync?'),
        content: Text(warning),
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
            child: Text(l10n?.settingsClearAndResync ?? 'Clear & Re-sync'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _clearingCache = true);
    try {
      await ref.read(databaseProvider).clearAllUserData();
      final res = await ref.read(syncControllerProvider.notifier).syncNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message ??
                (res.ok
                    ? 'Local cache cleared and re-synced.'
                    : 'Cache cleared, but re-sync failed.'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to clear cache: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _clearingCache = false);
      }
    }
  }

  Future<void> _handleCheckForUpdates() =>
      checkForUpdatesAndPrompt(context, ref);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsMap = ref.watch(settingsMapProvider).asData?.value ??
        const <String, String>{};
    final appSettings = ref.watch(appSettingsProvider).asData?.value;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final localeCode = ref.watch(localeCodeProvider);
    final numberGrouping = ref.watch(numberGroupingProvider);
    final banglaDigits = ref.watch(banglaDigitsProvider);
    final privacyMode = ref.watch(privacyModeProvider);
    final appLockEnabled = ref.watch(appLockEnabledProvider);
    final pendingCount =
        ref.watch(pendingOutboxCountProvider).asData?.value ?? 0;
    final scheduledReminders =
        ref.watch(scheduledRemindersProvider).asData?.value ??
            const <ScheduledReminder>[];

    User? user;
    try {
      user = ref.watch(currentUserProvider);
    } catch (_) {
      user = null;
    }

    final rawThemeMode = settingsMap['themeMode'];
    final selectedTheme = (rawThemeMode == 'light' || rawThemeMode == 'dark')
        ? rawThemeMode!
        : 'system';

    final selectedLocale = localeCode == 'bn' ? 'bn' : 'en';
    final selectedGrouping = numberGrouping == 'en_US' ? 'en_US' : 'en_IN';

    final now = DateTime.now().toUtc();
    final trackingStart = appSettings?.trackingStartDate ??
        DateTime.tryParse(settingsMap['trackingStartDate'] ?? '')?.toUtc() ??
        DateTime.utc(now.year, now.month, now.day);

    final leadDays = (appSettings?.emiReminderLeadDays ??
            int.tryParse(settingsMap['emiReminderLeadDays'] ?? '') ??
            3)
        .clamp(0, 14);

    final fullName =
        (user?.userMetadata?['full_name'] as String?)?.trim() ?? '';
    final email = user?.email ?? (l10n?.labelNotSignedIn ?? 'Not signed in');

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.settingsTitle ?? 'Settings')),
      body: ResponsiveCenter(
        maxWidth: 840,
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            SectionHeader(title: l10n?.settingsAppearance ?? 'Appearance'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n?.settingsThemeMode ?? 'Theme Mode',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      segments: [
                        ButtonSegment<String>(
                          value: 'system',
                          label: Text(
                            l10n?.settingsThemeSystem ?? 'System',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(
                            Icons.brightness_auto_outlined,
                            size: 16,
                          ),
                        ),
                        ButtonSegment<String>(
                          value: 'light',
                          label: Text(
                            l10n?.settingsThemeLight ?? 'Light',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(
                            Icons.light_mode_outlined,
                            size: 16,
                          ),
                        ),
                        ButtonSegment<String>(
                          value: 'dark',
                          label: Text(
                            l10n?.settingsThemeDark ?? 'Dark',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(
                            Icons.dark_mode_outlined,
                            size: 16,
                          ),
                        ),
                      ],
                      selected: <String>{selectedTheme},
                      onSelectionChanged: (selection) async {
                        if (selection.isEmpty) return;
                        await _setSetting('themeMode', selection.first);
                      },
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(title: l10n?.settingsLanguage ?? 'Language'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n?.settingsDisplayLanguage ?? 'Display Language',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      segments: const [
                        ButtonSegment<String>(
                          value: 'en',
                          label: Text(
                            'English',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: Icon(Icons.language_rounded, size: 18),
                        ),
                        ButtonSegment<String>(
                          value: 'bn',
                          label: Text(
                            'বাংলা',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: Icon(Icons.translate_rounded, size: 18),
                        ),
                      ],
                      selected: <String>{selectedLocale},
                      onSelectionChanged: (selection) async {
                        if (selection.isEmpty) return;
                        final nextLocale = selection.first;
                        await _setSetting('localeCode', nextLocale);
                        await _setSetting(
                          'banglaDigits',
                          nextLocale == 'bn' ? '1' : '0',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(title: l10n?.settingsFormatting ?? 'Formatting'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n?.settingsNumberGrouping ?? 'Number Grouping',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      segments: [
                        ButtonSegment<String>(
                          value: 'en_IN',
                          label: Text(
                            l10n?.settingsGroupingSouthAsian ?? 'South-Asian',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(
                            Icons.format_list_numbered_rounded,
                            size: 16,
                          ),
                        ),
                        ButtonSegment<String>(
                          value: 'en_US',
                          label: Text(
                            l10n?.settingsGroupingWestern ?? 'Western',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(Icons.pin_outlined, size: 16),
                        ),
                      ],
                      selected: <String>{selectedGrouping},
                      onSelectionChanged: (selection) async {
                        if (selection.isEmpty) return;
                        await _setSetting('numberGrouping', selection.first);
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n?.settingsBanglaDigits ??
                            'Bangla Digits (০১২৩৪৫৬৭৮৯)',
                      ),
                      subtitle: Text(
                        l10n?.settingsBanglaDigitsSubtitle ??
                            'Display currency numbers using Bengali numerals',
                      ),
                      value: banglaDigits,
                      onChanged: (value) async {
                        await _setSetting('banglaDigits', value ? '1' : '0');
                      },
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n?.settingsPreview ?? 'Preview',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          MoneyText(
                            paisa: 100000000,
                            respectPrivacy: false,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(
              title: l10n?.settingsPrivacySecurity ?? 'Privacy & Security',
            ),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      Icons.visibility_off_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(
                      l10n?.settingsDefaultPrivacyMode ??
                          'Default Privacy Mode',
                    ),
                    subtitle: Text(
                      l10n?.settingsDefaultPrivacySubtitle ??
                          'Mask currency figures as ৳ ••••••',
                    ),
                    value: privacyMode,
                    onChanged: (value) {
                      ref.read(privacyModeNotifierProvider.notifier).set(value);
                    },
                  ),
                  const Divider(height: 1, indent: 56),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.fingerprint_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(
                      l10n?.settingsAppLockTitle ??
                          'App Lock (Biometric / PIN)',
                    ),
                    subtitle: Text(
                      l10n?.settingsAppLockSubtitle ??
                          'Require a 4-digit PIN or biometrics to open the app',
                    ),
                    value: appLockEnabled,
                    onChanged: _handleAppLockToggle,
                  ),
                ],
              ),
            ),
            SectionHeader(
              title: l10n?.settingsTrackingReminders ?? 'Tracking & Reminders',
            ),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.event_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(
                      l10n?.settingsTrackingStartDate ?? 'Tracking Start Date',
                    ),
                    subtitle: Text(
                      '${_dateFmt.format(trackingStart.toLocal())}\n'
                      '${l10n?.settingsTrackingStartHelper ?? 'Anchor date for opening balances & loan EMI counts'}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.edit_calendar_outlined),
                    onTap: () => _pickTrackingStartDate(trackingStart),
                  ),
                  const Divider(height: 1, indent: 56),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final titleBlock = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n?.settingsEmiLeadDays ??
                                      'EMI Reminder Lead Days',
                                  style: theme.textTheme.bodyLarge,
                                ),
                                Text(
                                  leadDays == 0
                                      ? (l10n?.settingsSameDay ??
                                          'Same day (0 days)')
                                      : '$leadDays ${leadDays == 1 ? 'day' : 'days'} before due date',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  l10n?.settingsLeadDaysSubtitle ??
                                      'Applies to EMI, credit card, recurring '
                                          'bill, and IOU due reminders.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            );
                            final stepper = Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Decrease lead days',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                    minWidth: 36,
                                    minHeight: 36,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: leadDays > 0
                                      ? () => _setSetting(
                                            'emiReminderLeadDays',
                                            '${leadDays - 1}',
                                          )
                                      : null,
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: Text(
                                    '$leadDays',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Increase lead days',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                    minWidth: 36,
                                    minHeight: 36,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: leadDays < 14
                                      ? () => _setSetting(
                                            'emiReminderLeadDays',
                                            '${leadDays + 1}',
                                          )
                                      : null,
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                              ],
                            );

                            if (constraints.maxWidth < 320) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.notifications_active_outlined,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(child: titleBlock),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: stepper,
                                  ),
                                ],
                              );
                            }

                            return Row(
                              children: [
                                Icon(
                                  Icons.notifications_active_outlined,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 16),
                                Expanded(child: titleBlock),
                                const SizedBox(width: 8),
                                stepper,
                              ],
                            );
                          },
                        ),
                        Slider(
                          value: leadDays.toDouble(),
                          min: 0,
                          max: 14,
                          divisions: 14,
                          label: '$leadDays d',
                          onChanged: (v) async {
                            await _setSetting(
                              'emiReminderLeadDays',
                              '${v.round()}',
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n?.settingsUpcomingReminders ??
                                        'Upcoming Scheduled Reminders',
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                  Text(
                                    scheduledReminders.isEmpty
                                        ? (l10n?.settingsNoReminders ??
                                            'No upcoming EMI, card, bill, or IOU reminders')
                                        : '${scheduledReminders.length} upcoming '
                                            '${scheduledReminders.length == 1 ? 'reminder' : 'reminders'} scheduled',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text('${scheduledReminders.length}'),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: _handleEnableNotifications,
                              icon: const Icon(
                                Icons.notifications_outlined,
                                size: 18,
                              ),
                              label: Text(
                                l10n?.settingsEnableNotifications ??
                                    'Enable Notifications',
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _handleSendTestReminder,
                              icon: const Icon(
                                Icons.send_outlined,
                                size: 18,
                              ),
                              label: Text(
                                l10n?.settingsSendTestReminder ??
                                    'Send Test Reminder',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SectionHeader(title: l10n?.settingsAccountsSection ?? 'Accounts'),
            Card(
              child: Builder(
                builder: (context) {
                  final l10n = Localizations.of<AppLocalizations>(
                    context,
                    AppLocalizations,
                  );
                  final mainBank = ref.watch(mainBankAccountProvider);
                  return ListTile(
                    leading: Icon(
                      Icons.account_balance_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(l10n?.mainBankAccount ?? 'Main Bank Account'),
                    subtitle: Text(
                      mainBank?.name ?? l10n?.mainBankNotSet ?? 'Not set',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _pickMainBankAccount,
                  );
                },
              ),
            ),
            SectionHeader(title: l10n?.settingsProfileSection ?? 'Profile'),
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.person_outline_rounded,
                  color: theme.colorScheme.primary,
                ),
                title: Text(
                  fullName.isNotEmpty
                      ? fullName
                      : (l10n?.settingsSetFullName ?? 'Set Full Name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => _showEditFullNameDialog(fullName),
                  child: Text(l10n?.actionEdit ?? 'Edit'),
                ),
                onTap: () => _showEditFullNameDialog(fullName),
              ),
            ),
            SectionHeader(
              title: l10n?.settingsDataToolsSection ?? 'Data Tools',
            ),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.cleaning_services_outlined,
                  color: AppColors.red,
                ),
                title: Text(
                  l10n?.settingsClearCacheTitle ??
                      'Clear Local Cache & Re-sync',
                ),
                subtitle: Text(
                  l10n?.settingsClearCacheSubtitle ??
                      'Reset local SQLite rows and pull a fresh copy from Supabase',
                ),
                trailing: _clearingCache
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right_rounded),
                onTap: _clearingCache
                    ? null
                    : () => _confirmClearCacheAndResync(pendingCount),
              ),
            ),
            SectionHeader(
              title: l10n?.settingsAppUpdatesSection ?? 'App & Updates',
            ),
            Card(
              child: Builder(
                builder: (context) {
                  final updateState = ref.watch(appUpdateControllerProvider);
                  final installedAsync = ref.watch(installedAppVersionProvider);
                  final installedVersion = installedAsync.asData?.value;
                  final latestAvailable = updateState.lastResult?.status ==
                          UpdateCheckStatus.updateAvailable
                      ? updateState.lastResult?.release
                      : null;

                  final versionTitle = installedVersion != null
                      ? (l10n?.settingsCurrentVersion(
                            installedVersion.displayLabel,
                          ) ??
                          'Current version: ${installedVersion.displayLabel}')
                      : (l10n?.settingsUpdatesAndroidOnly ??
                          'In-app updates are available on Android');
                  final statusSubtitle = latestAvailable != null
                      ? (l10n?.settingsUpdateAvailableSubtitle(
                            latestAvailable.version.displayLabel,
                          ) ??
                          'Update available: ${latestAvailable.version.displayLabel}')
                      : 'Fetch the latest release from GitHub';

                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.system_update_rounded,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    versionTitle,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    statusSubtitle,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: latestAvailable != null
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.onSurfaceVariant,
                                      fontWeight: latestAvailable != null
                                          ? FontWeight.w600
                                          : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: updateState.isChecking
                              ? null
                              : _handleCheckForUpdates,
                          icon: updateState.isChecking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(
                            l10n?.settingsCheckForUpdates ??
                                'Check for Updates',
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
