import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/seed/seed_data.dart';
import 'package:taka_tracker/data/supabase/auth_service.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/auth/auth_screen.dart';
import 'package:taka_tracker/presentation/screens/onboarding/onboarding_screen.dart';

class _FakeAuthService implements AuthService {
  String? lastResetEmail;
  AuthException? resetError;

  @override
  User? get currentUser => null;

  @override
  Session? get currentSession => null;

  @override
  Stream<AuthState> get onAuthStateChange => const Stream<AuthState>.empty();

  @override
  Future<SignUpOutcome> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    return SignUpOutcome(hasSession: false, email: email.trim());
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> resetPasswordForEmail(String email) async {
    if (resetError != null) throw resetError!;
    lastResetEmail = email.trim();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    bool signOutOtherDevices = false,
  }) async {}

  @override
  Future<void> updateDisplayName(String fullName) async {}

  @override
  Future<void> signOut() async {}
}

void main() {
  group('AuthScreen forgot password & local-only mode', () {
    testWidgets(
      'renders Forgot password? button, opens pre-filled dialog, and sends reset email',
      (tester) async {
        final fakeAuth = _FakeAuthService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(fakeAuth),
            ],
            child: const MaterialApp(home: AuthScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Forgot password?'), findsOneWidget);
        expect(find.text('Continue Offline (Local Only)'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email'),
          'arif@example.com',
        );
        await tester.tap(find.text('Forgot password?'));
        await tester.pumpAndSettle();

        expect(find.text('Reset Password'), findsOneWidget);
        expect(find.text('Send Reset Link'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('arif@example.com'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Send Reset Link'));
        await tester.pumpAndSettle();

        expect(fakeAuth.lastResetEmail, 'arif@example.com');
        expect(
          find.textContaining('Password reset link sent to arif@example.com'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Continue Offline (Local Only) persists localOnlyMode == 1 and routes to /onboarding',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final fakeAuth = _FakeAuthService();

        final router = GoRouter(
          initialLocation: '/auth',
          routes: [
            GoRoute(
              path: '/auth',
              builder: (context, state) => const AuthScreen(),
            ),
            GoRoute(
              path: '/onboarding',
              builder: (context, state) => const Scaffold(
                body: Center(child: Text('Onboarding Route')),
              ),
            ),
            GoRoute(
              path: '/home',
              builder: (context, state) => const Scaffold(
                body: Center(child: Text('Home Route')),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              authServiceProvider.overrideWithValue(fakeAuth),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        final offlineBtn = find.text('Continue Offline (Local Only)');
        await tester.ensureVisible(offlineBtn);
        await tester.tap(offlineBtn);
        await tester.pumpAndSettle();

        expect(await db.settingsDao.get('localOnlyMode'), '1');
        expect(await db.categoriesDao.activeCategories(), isNotEmpty);
        expect(find.text('Onboarding Route'), findsOneWidget);
      },
    );
  });

  group('OnboardingScreen 3-step wizard', () {
    testWidgets(
      'completes all 3 steps, saves custom Cash & Bank balances, sets mainBankAccountId, and marks onboardingCompleted == 1',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        final router = GoRouter(
          initialLocation: '/onboarding',
          routes: [
            GoRoute(
              path: '/onboarding',
              builder: (context, state) => const OnboardingScreen(),
            ),
            GoRoute(
              path: '/home',
              builder: (context, state) => const Scaffold(
                body: Center(child: Text('Dashboard Home')),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        // Step 1: Welcome & Display Preferences
        expect(find.text('Welcome to Taka Tracker'), findsOneWidget);
        await tester.tap(find.text('বাংলা'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Western 1,000,000'));
        await tester.pumpAndSettle();
        final banglaDigitsTile = find.text('Bangla Digits (০১২৩৪৫৬৭৮৯)');
        await tester.ensureVisible(banglaDigitsTile);
        await tester.tap(banglaDigitsTile);
        await tester.pumpAndSettle();

        expect(await db.settingsDao.get('localeCode'), 'bn');
        expect(await db.settingsDao.get('numberGrouping'), 'en_US');
        expect(await db.settingsDao.get('banglaDigits'), '1');

        await tester.tap(find.widgetWithText(FilledButton, 'Next'));
        await tester.pumpAndSettle();

        // Step 2: Set Up Your Accounts (BDT)
        expect(find.text('Set Up Your Accounts (BDT)'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('onboarding_cash_balance')),
          '15000',
        );
        await tester.enterText(
          find.byKey(const Key('onboarding_bank_name')),
          'BRAC Bank',
        );
        final bankBalanceField =
            find.byKey(const Key('onboarding_bank_balance'));
        await tester.ensureVisible(bankBalanceField);
        await tester.enterText(bankBalanceField, '250000.50');

        final walletNameField = find.byKey(const Key('onboarding_wallet_name'));
        await tester.ensureVisible(walletNameField);
        await tester.enterText(walletNameField, 'Nagad Wallet');

        final walletBalanceField =
            find.byKey(const Key('onboarding_wallet_balance'));
        await tester.ensureVisible(walletBalanceField);
        await tester.enterText(walletBalanceField, '3500');
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Next'));
        await tester.pumpAndSettle();

        // Step 3: Monthly Budget Starter
        expect(find.text('Monthly Budget Starter'), findsOneWidget);
        expect(
          find.text('Load Standard BDT Budget Categories'),
          findsOneWidget,
        );

        await tester.tap(
          find.widgetWithText(FilledButton, 'Finish & Go to Dashboard'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dashboard Home'), findsOneWidget);
        expect(await db.settingsDao.get('onboardingCompleted'), '1');
        expect(
          await db.settingsDao.getMainBankAccountId(),
          StarterAccountIds.bank,
        );

        final accounts = await db.accountsDao.activeAccounts();
        final byId = {for (final a in accounts) a.id: a};

        expect(byId[StarterAccountIds.cash]?.name, 'Cash');
        expect(byId[StarterAccountIds.cash]?.openingBalance, 1500000);
        expect(byId[StarterAccountIds.bank]?.name, 'BRAC Bank');
        expect(byId[StarterAccountIds.bank]?.openingBalance, 25000050);
        expect(byId[StarterAccountIds.bkash]?.name, 'Nagad Wallet');
        expect(byId[StarterAccountIds.bkash]?.openingBalance, 350000);

        expect(await db.budgetDao.activeLines(), isNotEmpty);
        expect(await db.categoriesDao.activeCategories(), isNotEmpty);
      },
    );

    testWidgets(
      'Skip Setup seeds starter accounts/categories and marks onboardingCompleted == 1',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        final router = GoRouter(
          initialLocation: '/onboarding',
          routes: [
            GoRoute(
              path: '/onboarding',
              builder: (context, state) => const OnboardingScreen(),
            ),
            GoRoute(
              path: '/home',
              builder: (context, state) => const Scaffold(
                body: Center(child: Text('Dashboard Home')),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Skip Setup'));
        await tester.pumpAndSettle();

        expect(find.text('Dashboard Home'), findsOneWidget);
        expect(await db.settingsDao.get('onboardingCompleted'), '1');
        expect(
          await db.settingsDao.getMainBankAccountId(),
          StarterAccountIds.bank,
        );
        expect(await db.accountsDao.activeAccounts(), hasLength(3));
        expect(await db.categoriesDao.activeCategories(), isNotEmpty);
      },
    );
  });
}
