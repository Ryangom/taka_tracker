import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/entities.dart';
import '../presentation/providers.dart';
import '../presentation/screens/accounts/account_ledger_screen.dart';
import '../presentation/screens/accounts/accounts_screen.dart';
import '../presentation/screens/auth/auth_screen.dart';
import '../presentation/screens/budget/budget_screen.dart';
import '../presentation/screens/categories/categories_screen.dart';
import '../presentation/screens/home/home_screen.dart';
import '../presentation/screens/ious/ious_screen.dart';
import '../presentation/screens/loans/loans_screen.dart';
import '../presentation/screens/more/assumptions_screen.dart';
import '../presentation/screens/more/backup_export_screen.dart';
import '../presentation/screens/more/change_password_screen.dart';
import '../presentation/screens/more/more_screen.dart';
import '../presentation/screens/more/settings_screen.dart';
import '../presentation/screens/more/sms_sync_screen.dart';
import '../presentation/screens/more/sync_status_screen.dart';
import '../presentation/screens/onboarding/onboarding_screen.dart';
import '../presentation/screens/plan/plan_screen.dart';
import '../presentation/screens/quick_add/quick_add_sheet.dart';
import '../presentation/screens/recurring/recurring_screen.dart';
import '../presentation/screens/reports/reports_screen.dart';
import '../presentation/screens/savings/savings_screen.dart';
import '../presentation/screens/todos/todos_screen.dart';
import '../presentation/screens/transactions/transactions_screen.dart';
import '../presentation/widgets/app_bottom_sheet.dart';
import '../presentation/widgets/scaffold_with_nav.dart';

class _AuthRefreshListenable extends ChangeNotifier {
  _AuthRefreshListenable(Stream<AuthState> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthState> _sub;

  void ping() => notifyListeners();

  @override
  void dispose() {
    unawaited(_sub.cancel());
    super.dispose();
  }
}

/// All routes for the app. Auth-guarded via Supabase session state (or
/// opt-in Local-Only mode); tabs share state via [StatefulShellRoute].
final routerProvider = Provider<GoRouter>((ref) {
  final authService = ref.watch(authServiceProvider);
  final refreshListenable =
      _AuthRefreshListenable(authService.onAuthStateChange);
  ref.listen<bool>(localOnlyModeProvider, (_, __) => refreshListenable.ping());
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final isSignedIn = authService.currentUser != null;
      final isLocalOnly = ref.read(localOnlyModeProvider);
      final hasAccess = isSignedIn || isLocalOnly;
      final onAuthPage = state.matchedLocation == '/auth';
      if (!hasAccess && !onAuthPage) return '/auth';
      if (isSignedIn && onAuthPage) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/ious',
        builder: (context, state) => const IousScreen(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/sync',
        builder: (context, state) => const SyncStatusScreen(),
      ),
      GoRoute(
        path: '/backup',
        builder: (context, state) => const BackupExportScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/assumptions',
        builder: (context, state) => const AssumptionsScreen(),
      ),
      GoRoute(
        path: '/accounts',
        builder: (context, state) => const AccountsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => AccountLedgerScreen(
              accountId: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/loans',
        builder: (context, state) => const LoansScreen(),
      ),
      GoRoute(
        path: '/savings',
        builder: (context, state) => const SavingsScreen(),
      ),
      GoRoute(
        path: '/budget',
        builder: (context, state) => const BudgetScreen(),
      ),
      GoRoute(
        path: '/recurring',
        builder: (context, state) => const RecurringScreen(),
      ),
      GoRoute(
        path: '/categories',
        builder: (context, state) => const CategoriesScreen(),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/sms-sync',
        builder: (context, state) => const SmsSyncScreen(),
      ),
      GoRoute(
        path: '/todos',
        builder: (context, state) => const TodosScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ScaffoldWithNav(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) => const TransactionsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plan',
                builder: (context, state) => const PlanScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                builder: (context, state) => const MoreScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// Opens the Quick Add bottom sheet from anywhere.
Future<void> showQuickAdd(
  BuildContext context, {
  QuickAddPrefill? prefill,
  TxnView? editing,
}) {
  return showAppBottomSheet<void>(
    context: context,
    builder: (_) => QuickAddSheet(initial: prefill, editing: editing),
  );
}
