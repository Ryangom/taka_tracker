import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/seed/seed_data.dart';
import '../../../data/seed/seed_data_builder.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/responsive_layout.dart';

/// 3-step first-run onboarding wizard:
/// 1. Welcome & display preferences (language, number grouping, Bangla digits)
/// 2. Starting BDT accounts (Cash, Main Bank Account, Mobile Wallet)
/// 3. Monthly budget starter + finish
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int _totalSteps = 3;

  final PageController _pageController = PageController();
  final TextEditingController _cashBalanceCtrl = TextEditingController();
  final TextEditingController _bankNameCtrl =
      TextEditingController(text: 'Bank Account');
  final TextEditingController _bankBalanceCtrl = TextEditingController();
  final TextEditingController _walletNameCtrl =
      TextEditingController(text: 'bKash Wallet');
  final TextEditingController _walletBalanceCtrl = TextEditingController();

  int _step = 0;
  bool _saving = false;

  // Step 1 preferences
  String _localeCode = 'en';
  String _numberGrouping = 'en_IN';
  bool _banglaDigits = false;

  // Step 2 accounts
  bool _startAtZero = false;
  String? _step2Error;

  // Step 3 budgets
  bool _loadStandardBudgets = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadExistingPreferences());
  }

  Future<void> _loadExistingPreferences() async {
    try {
      final db = ref.read(databaseProvider);
      final map = await db.settingsDao.getAll();
      final existingAccounts = await db.accountsDao.activeAccounts();
      if (!mounted) return;

      final cashAcc = existingAccounts
          .where((a) => a.id == StarterAccountIds.cash || a.type == 'cash')
          .firstOrNull;
      final bankAcc = existingAccounts
          .where((a) => a.id == StarterAccountIds.bank || a.type == 'bank')
          .firstOrNull;
      final walletAcc = existingAccounts
          .where(
            (a) => a.id == StarterAccountIds.bkash || a.type == 'mobileWallet',
          )
          .firstOrNull;

      setState(() {
        final loc = map['localeCode'];
        if (loc == 'en' || loc == 'bn') _localeCode = loc!;
        final grp = map['numberGrouping'];
        if (grp == 'en_IN' || grp == 'en_US') _numberGrouping = grp!;
        final bnDigits = map['banglaDigits'];
        if (bnDigits != null) {
          _banglaDigits = bnDigits == '1' || bnDigits == 'true';
        }
        if (cashAcc != null &&
            cashAcc.openingBalance != 0 &&
            _cashBalanceCtrl.text.isEmpty) {
          _cashBalanceCtrl.text = MoneyFormat.decimal(cashAcc.openingBalance);
        }
        if (bankAcc != null) {
          if (_bankNameCtrl.text == 'Bank Account' &&
              bankAcc.name.trim().isNotEmpty) {
            _bankNameCtrl.text = bankAcc.name;
          }
          if (bankAcc.openingBalance != 0 && _bankBalanceCtrl.text.isEmpty) {
            _bankBalanceCtrl.text = MoneyFormat.decimal(bankAcc.openingBalance);
          }
        }
        if (walletAcc != null) {
          if (_walletNameCtrl.text == 'bKash Wallet' &&
              walletAcc.name.trim().isNotEmpty) {
            _walletNameCtrl.text = walletAcc.name;
          }
          if (walletAcc.openingBalance != 0 &&
              _walletBalanceCtrl.text.isEmpty) {
            _walletBalanceCtrl.text =
                MoneyFormat.decimal(walletAcc.openingBalance);
          }
        }
      });
    } catch (_) {
      // Safe fallback to defaults if DB is unavailable.
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _cashBalanceCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankBalanceCtrl.dispose();
    _walletNameCtrl.dispose();
    _walletBalanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _setLocale(String code) async {
    setState(() {
      _localeCode = code;
      if (code == 'en') _banglaDigits = false;
    });
    final settingsDao = ref.read(databaseProvider).settingsDao;
    await settingsDao.put('localeCode', code);
    if (code == 'en') {
      await settingsDao.put('banglaDigits', '0');
    }
  }

  Future<void> _setNumberGrouping(String grouping) async {
    setState(() => _numberGrouping = grouping);
    await ref
        .read(databaseProvider)
        .settingsDao
        .put('numberGrouping', grouping);
  }

  Future<void> _setBanglaDigits(bool enabled) async {
    setState(() => _banglaDigits = enabled);
    await ref
        .read(databaseProvider)
        .settingsDao
        .put('banglaDigits', enabled ? '1' : '0');
  }

  int? _parseOptionalBalance(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    return AmountParser.tryParseSignedOrZeroPaisa(trimmed);
  }

  Future<bool> _saveAccountsAndDefaults() async {
    var cashPaisa = 0;
    var bankPaisa = 0;
    var walletPaisa = 0;

    if (!_startAtZero) {
      final parsedCash = _parseOptionalBalance(_cashBalanceCtrl.text);
      if (parsedCash == null) {
        setState(() => _step2Error = 'Enter a valid Cash opening balance.');
        return false;
      }
      final parsedBank = _parseOptionalBalance(_bankBalanceCtrl.text);
      if (parsedBank == null) {
        setState(
          () => _step2Error = 'Enter a valid Main Bank opening balance.',
        );
        return false;
      }
      final parsedWallet = _parseOptionalBalance(_walletBalanceCtrl.text);
      if (parsedWallet == null) {
        setState(
          () => _step2Error = 'Enter a valid Mobile Wallet opening balance.',
        );
        return false;
      }
      cashPaisa = parsedCash;
      bankPaisa = parsedBank;
      walletPaisa = parsedWallet;
    }

    final bankName = _bankNameCtrl.text.trim().isEmpty
        ? 'Bank Account'
        : _bankNameCtrl.text.trim();
    final walletName = _walletNameCtrl.text.trim().isEmpty
        ? 'bKash Wallet'
        : _walletNameCtrl.text.trim();

    final normalizedNames = <String>{
      'cash',
      bankName.toLowerCase(),
      walletName.toLowerCase(),
    };
    if (normalizedNames.length < 3) {
      setState(
        () => _step2Error =
            'Account names must be distinct (Cash, Bank, and Mobile Wallet).',
      );
      return false;
    }

    if (_step2Error != null) {
      setState(() => _step2Error = null);
    }

    final db = ref.read(databaseProvider);
    await db.categoriesDao.seedDefaultsIfEmpty();

    final existingAccounts = await db.accountsDao.allRows();
    final existingById = {for (final a in existingAccounts) a.id: a};

    final cashId = existingById.containsKey(StarterAccountIds.cash) ||
            existingAccounts.isEmpty
        ? StarterAccountIds.cash
        : (existingAccounts
                .where((a) => !a.deleted && a.type == 'cash')
                .firstOrNull
                ?.id ??
            StarterAccountIds.cash);

    final bankId = existingById.containsKey(StarterAccountIds.bank) ||
            existingAccounts.isEmpty
        ? StarterAccountIds.bank
        : (existingAccounts
                .where((a) => !a.deleted && a.type == 'bank')
                .firstOrNull
                ?.id ??
            StarterAccountIds.bank);

    final walletId = existingById.containsKey(StarterAccountIds.bkash) ||
            existingAccounts.isEmpty
        ? StarterAccountIds.bkash
        : (existingAccounts
                .where((a) => !a.deleted && a.type == 'mobileWallet')
                .firstOrNull
                ?.id ??
            StarterAccountIds.bkash);

    await db.accountsDao.upsert(
      id: cashId,
      name: 'Cash',
      type: 'cash',
      openingBalance: cashPaisa,
    );
    await db.accountsDao.upsert(
      id: bankId,
      name: bankName,
      type: 'bank',
      openingBalance: bankPaisa,
    );
    await db.accountsDao.upsert(
      id: walletId,
      name: walletName,
      type: 'mobileWallet',
      openingBalance: walletPaisa,
    );

    await db.settingsDao.setMainBankAccountId(bankId);

    final existingSettings = await db.settingsDao.getAll();
    final now = DateTime.now().toUtc();
    if (!existingSettings.containsKey('trackingStartDate')) {
      await db.settingsDao.putDate(
        'trackingStartDate',
        DateTime.utc(now.year, now.month, now.day),
      );
    }
    if (!existingSettings.containsKey('firstMonthShown')) {
      final firstMonth = DateTime.utc(now.year, now.month, 1);
      await db.settingsDao.put(
        'firstMonthShown',
        firstMonth.toIso8601String().split('T').first,
      );
    }
    if (!existingSettings.containsKey('currency')) {
      await db.settingsDao.put('currency', 'BDT');
    }
    await db.settingsDao.put('localeCode', _localeCode);
    await db.settingsDao.put('numberGrouping', _numberGrouping);
    await db.settingsDao.put('banglaDigits', _banglaDigits ? '1' : '0');
    if (!existingSettings.containsKey('emiReminderLeadDays')) {
      await db.settingsDao.put('emiReminderLeadDays', '3');
    }
    if (!existingSettings.containsKey('themeMode')) {
      await db.settingsDao.put('themeMode', 'system');
    }
    if (!existingSettings.containsKey('schemaVersion')) {
      await db.settingsDao.put('schemaVersion', '3');
    }
    if (!existingSettings.containsKey('deviceId')) {
      await db.settingsDao.put(
        'deviceId',
        'device-${DateTime.now().millisecondsSinceEpoch}',
      );
    }

    return true;
  }

  Future<void> _goNext() async {
    if (_saving) return;
    if (_step == 1) {
      setState(() => _saving = true);
      try {
        final ok = await _saveAccountsAndDefaults();
        if (!ok || !mounted) return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }

    if (_step < _totalSteps - 1) {
      final next = _step + 1;
      setState(() => _step = next);
      await _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _goBack() async {
    if (_saving || _step == 0) return;
    final prev = _step - 1;
    setState(() => _step = prev);
    await _pageController.animateToPage(
      prev,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finishOnboarding() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final ok = await _saveAccountsAndDefaults();
      if (!ok || !mounted) return;
      final db = ref.read(databaseProvider);
      if (_loadStandardBudgets) {
        await db.budgetDao.seedDefaultBudgets();
      }
      await db.settingsDao.put(
        'onboardingCompleted',
        '1',
        queueOutbox: false,
      );
      if (!mounted) return;
      GoRouter.maybeOf(context)?.go('/home');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _skipSetup() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final db = ref.read(databaseProvider);
      await seedIfEmpty(db);
      await db.settingsDao.put(
        'onboardingCompleted',
        '1',
        queueOutbox: false,
      );
      if (!mounted) return;
      GoRouter.maybeOf(context)?.go('/home');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final stepTitles = <String>[
      l10n?.onboardingPreferences ?? 'Preferences',
      l10n?.moreAccounts ?? 'Accounts',
      l10n?.onboardingBudgets ?? 'Budgets',
    ];

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Setup • Step ${_step + 1} of $_totalSteps'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _skipSetup,
            child: Text(l10n?.onboardingSkip ?? 'Skip Setup'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: ResponsiveCenter(
          maxWidth: 620,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: _StepIndicatorBar(
                  currentStep: _step,
                  titles: stepTitles,
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildStep1(theme, l10n),
                    _buildStep2(theme, l10n),
                    _buildStep3(theme, l10n),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.5),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      OutlinedButton(
                        onPressed: _saving ? null : _goBack,
                        child: Text(l10n?.actionBack ?? 'Back'),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving
                            ? null
                            : (_step == _totalSteps - 1
                                ? _finishOnboarding
                                : _goNext),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _step == _totalSteps - 1
                                    ? (l10n?.onboardingFinish ??
                                        'Finish & Go to Dashboard')
                                    : (l10n?.actionNext ?? 'Next'),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(ThemeData theme, AppLocalizations? l10n) {
    final previewAmount = MoneyFormat.taka(
      100000000, // ৳10,00,000
      grouping: _numberGrouping,
      banglaDigits: _banglaDigits,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: AppLogo(size: 76, showShadow: true),
          ),
          const SizedBox(height: 14),
          Text(
            l10n?.onboardingWelcome ?? 'Welcome to Taka Tracker',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Personal BDT finance built for Bangladesh. Choose how you prefer '
            'to read language and numbers.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n?.settingsDisplayLanguage ?? 'Display Language',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment<String>(
                        value: 'en',
                        label: Text('English'),
                        icon: Icon(Icons.language_rounded, size: 18),
                      ),
                      ButtonSegment<String>(
                        value: 'bn',
                        label: Text('বাংলা'),
                        icon: Icon(Icons.translate_rounded, size: 18),
                      ),
                    ],
                    selected: <String>{_localeCode},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      unawaited(_setLocale(selection.first));
                    },
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l10n?.settingsNumberGrouping ?? 'Number Grouping',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment<String>(
                        value: 'en_IN',
                        label: Text(
                          'South-Asian 10,00,000',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment<String>(
                        value: 'en_US',
                        label: Text(
                          'Western 1,000,000',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: <String>{_numberGrouping},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      unawaited(_setNumberGrouping(selection.first));
                    },
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n?.settingsBanglaDigits ??
                          'Bangla Digits (০১২৩৪৫৬৭৮৯)',
                    ),
                    subtitle: const Text(
                      'Render currency figures with Bengali numerals',
                    ),
                    value: _banglaDigits,
                    onChanged: (v) => unawaited(_setBanglaDigits(v)),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n?.onboardingLivePreview ?? 'Live Preview',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          previewAmount,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.teal,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2(ThemeData theme, AppLocalizations? l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n?.onboardingSetupAccounts ?? 'Set Up Your Accounts (BDT)',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Enter today\'s starting balances so your Cash, Main Bank, and '
            'Mobile Wallet match reality right away.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Keep all starting balances at ৳0 for now'),
            value: _startAtZero,
            onChanged: (v) {
              setState(() {
                _startAtZero = v ?? false;
                _step2Error = null;
              });
            },
          ),
          if (_step2Error != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _step2Error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          // Cash card
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.payments_outlined,
                        color: AppColors.green,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Cash',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('onboarding_cash_balance'),
                    controller: _cashBalanceCtrl,
                    enabled: !_startAtZero,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Cash Opening Balance (৳)',
                      hintText: '0',
                      prefixText: '৳ ',
                      helperText: l10n?.onboardingCashBalanceHelper ??
                          'Money currently in your wallet — enter 0 if unsure',
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Main Bank Account card
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.account_balance_outlined,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n?.mainBankAccount ?? 'Main Bank Account',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.teal.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Primary',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('onboarding_bank_name'),
                    controller: _bankNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Bank Name',
                      hintText: 'e.g. BRAC Bank, City Bank, DBBL',
                      helperText: l10n?.onboardingBankNameHelper ??
                          'Primary = default account for salary, EMIs & '
                              'savings; editable anytime',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('onboarding_bank_balance'),
                    controller: _bankBalanceCtrl,
                    enabled: !_startAtZero,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Bank Opening Balance (৳)',
                      hintText: '0',
                      prefixText: '৳ ',
                      helperText: l10n?.onboardingBankBalanceHelper ??
                          'Current balance in this bank — 0 or negative '
                              'overdraft is fine',
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Mobile Wallet card
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.smartphone_rounded,
                        color: AppColors.teal,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Mobile Wallet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('onboarding_wallet_name'),
                    controller: _walletNameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Wallet Name',
                      hintText: 'e.g. bKash Wallet, Nagad, Rocket',
                      helperText: l10n?.onboardingWalletNameHelper ??
                          'Name of your mobile wallet (editable anytime)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('onboarding_wallet_balance'),
                    controller: _walletBalanceCtrl,
                    enabled: !_startAtZero,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Wallet Opening Balance (৳)',
                      hintText: '0',
                      prefixText: '৳ ',
                      helperText: l10n?.onboardingWalletHelper ??
                          'Current balance in bKash, Nagad, or Rocket',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep3(ThemeData theme, AppLocalizations? l10n) {
    final starterBudgets = SeedData.budgetLines();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n?.onboardingBudgetStarter ?? 'Monthly Budget Starter',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Pre-load common Bangladesh monthly expense budgets to get '
            'instant progress bars and overspend alerts. You can edit or '
            'remove any budget later.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(
                      Icons.pie_chart_outline_rounded,
                      color: AppColors.teal,
                    ),
                    title: const Text('Load Standard BDT Budget Categories'),
                    subtitle: Text(
                      '${starterBudgets.length} everyday categories '
                      '(Food, Transport, Rent, Utilities, etc.)',
                    ),
                    value: _loadStandardBudgets,
                    onChanged: (v) => setState(() => _loadStandardBudgets = v),
                  ),
                  if (_loadStandardBudgets) ...[
                    const Divider(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final b in starterBudgets)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              '${b.category} • '
                              '${MoneyFormat.takaWhole(b.monthlyBudget, grouping: _numberGrouping, banglaDigits: _banglaDigits)}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepIndicatorBar extends StatelessWidget {
  const _StepIndicatorBar({
    required this.currentStep,
    required this.titles,
  });

  final int currentStep;
  final List<String> titles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        for (var i = 0; i < titles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= currentStep
                        ? AppColors.teal
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  titles[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight:
                        i == currentStep ? FontWeight.w700 : FontWeight.w500,
                    color: i <= currentStep
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
