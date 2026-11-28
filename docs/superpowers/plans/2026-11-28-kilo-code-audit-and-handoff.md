# Taka Tracker — Audit Report & Kilo Code Handoff Guide

**Date:** 2026-11-28  
**Roadmap Reference:** `docs/superpowers/plans/2026-11-28-taka-tracker-complete-roadmap.md`  
**Verified Baseline:**
- `flutter analyze`: **0 issues**
- `flutter test`: **77 passed, 1 failed** (`test/widget/recurring_screen_test.dart:35` — `shows a due rule with a Log button`)

---

## 1. Current Project Status

| Task | Status | Notes |
|---|---|---|
| **2.1** AmountParser & Shared Widgets | ~95% Done | `AmountParser`, `MoneyText`, `StatusBadge`, `MonthSelectorBar`, `CategoryBadge`, `state_views` built & passing tests. |
| **2.2** Drift v2, SQL Migration, DAOs, Calculators, Providers | ~80% Done | Drift v1→v2 safe upgrade, `CategoriesDao`, `RecurringDao`, `RecurringCalculator`, `safeToSpend`, `creditUtilization`, and `supabase/migrations/20261128000003_tier1_categories_recurring_cards.sql` implemented. Missing: `SettingsDao.watchAll()`, `main.dart` theme/l10n wiring, category seeding for upgraded v1 users, and `SupabaseSyncService` v2 columns/tables. |
| **2.3** Quick Add & Edit Sheet | ~75% Done | Rewritten as `ConsumerStatefulWidget`; has `savingsWithdrawal` UI bug and unguarded dropdown `initialValue` assertions. |
| **2.4** Executive Home Dashboard | ~80% Done | Hero Net Position, Safe to Spend, Privacy Eye, KPIs, Quick Actions, Cash Flow, Action Strip, Accounts Strip, Budget Watch, Recent Activity built. Needs fixes for expense sign/color, `context.push('/accounts')`, and formatted due dates. |
| **2.5** Activity Screen | ~75% Done | Month switcher, search, day grouping, swipe delete/undo, detail sheet built. Has a horizontal `ListView` layout crash in filter chips + wrong sign/color on expenses. |
| **2.6** Accounts & Credit Cards | ~75% Done | Grouped accounts, utilization bars, Pay Bill, ledger & reconcile built. Missing `renameWithCascade` call in `AccountFormSheet`, Edit button in UI, and `AccountCalculator.nextCardDueDate`. |
| **3.1–3.3** Loans / Savings / Budget | ~70% Done | Standalone screens & forms built and linked in `MoreScreen`, **but `PlanScreen` still shows `"Phase 3"` placeholders**; `LoansDao`/`SavingsDao`/`BudgetDao` lack `existsByName` / `renameWithCascade`. |
| **3.4** Recurring & Categories | ~80% Done | Both screens & forms built; 1 failing test in `RecurringScreen` due to duplicate rendering. |
| **3.5** Visual Reports (`fl_chart`) | 0% | Not started (`Reports` is still `_todo` in `MoreScreen`). |
| **Phase 4** (`4.1`–`4.3` Sync/Outbox, Settings, Assumptions, App Lock) | 0% | Not started (`Settings` & `Assumptions` still `_todo`). |
| **Phase 5** (`5.1`–`5.4` Excel, PDF, Reminders, Bangla L10n) | 0% | Not started. |

---

## 2. Guardrails for Kilo Code (Read Before Every Session)

1. **Always inspect before editing:** Read `pubspec.yaml`, `analysis_options.yaml`, `lib/app/theme.dart`, and `lib/presentation/providers.dart`.
2. **Riverpod 3 only:** Use `Notifier` / `NotifierProvider`, `Provider`, `StreamProvider`, `FutureProvider`. **Never** use `StateProvider` or `StateNotifierProvider`.
3. **Strict analyzer rules (`analysis_options.yaml`):**
   - `strict-casts: true`, `strict-raw-types: true`
   - `prefer_const_constructors`, `prefer_const_literals_to_create_immutables`
   - `require_trailing_commas`, `prefer_single_quotes`
   - `unawaited_futures`, `always_declare_return_types`, `avoid_dynamic_calls`
4. **Money rules:** Integer paisa everywhere (`1 BDT = 100 paisa`). Never use floats for balances. Always render currency with `MoneyText` (respects `privacyModeProvider` and `numberGroupingProvider`).
5. **Tombstone deletes only:** Never hard-delete synced rows; always call `softDelete(id)`.
6. **Git safety:** Never run `git commit` automatically.
7. **Verification gate:** Every task MUST finish with `flutter analyze` (0 issues) and `flutter test` (100% passing).

---

## 3. Fix Pass Checklist (Complete All 8 Fixes Before Task 3.5)

### [ ] Fix 1 — Deduplicate Due Rules in `RecurringScreen` (Fixes Failing Test)
- **File:** `lib/presentation/screens/recurring/recurring_screen.dart:43-55`
- **Problem:** `final upcoming = items.toList();` renders rules that are already in `due` a second time under `Upcoming`, causing `test/widget/recurring_screen_test.dart:35` to fail (`Found 2 widgets with text "Rent"`).
- **Fix:**
  - Filter `upcoming` to exclude any rule whose `id` is in `due`:
    ```dart
    final dueIds = due.map((r) => r.id).toSet();
    final upcoming = items.where((r) => !dueIds.contains(r.id)).toList();
    ```
  - Only render `const SectionHeader(title: 'Upcoming')` when `upcoming.isNotEmpty`.

---

### [ ] Fix 2 — Fix Signed Amount & Color on All Transaction Lists (4 Files)
- **Files:**
  - `lib/presentation/screens/transactions/transactions_screen.dart:404-409`
  - `lib/presentation/screens/home/home_screen.dart:699-704`
  - `lib/presentation/screens/accounts/account_ledger_screen.dart:96-101`
  - `lib/presentation/screens/transactions/transaction_detail_sheet.dart:50-55`
- **Problem:** `TxnView.amount` is always positive (`> 0`). Passing `paisa: t.amount, showSign: true, colorizeBySign: true` renders **every Expense, EMI, Transfer, and Savings Deposit as green `+৳`** instead of red `-৳`.
- **Fix:**
  - Create a shared helper (e.g., in `lib/presentation/widgets/money_text.dart` or `lib/domain/entities/entities.dart`):
    - `income`, `savingsWithdrawal` → `+t.amount` (green, `showSign: true`, `colorizeBySign: true`)
    - `expense`, `debtPayment`, `savingsDeposit` → `-t.amount` (red/amber, `showSign: true`, `colorizeBySign: true`)
    - `transfer` → `t.amount` unsigned (`showSign: false`, `colorizeBySign: false`, neutral/teal color)
  - Update all 4 screens to use this helper.
  - Add a widget test proving an `expense` renders with `-৳` (not `+৳`) and an `income` renders with `+৳`.

---

### [ ] Fix 3 — Fix Horizontal `ListView` Layout Crash & Raw Labels in `TransactionsScreen`
- **File:** `lib/presentation/screens/transactions/transactions_screen.dart:143-199`
- **Problem:**
  1. `DropdownButtonFormField<String>` is placed directly inside a horizontal `ListView` with unbounded width — throws a Flutter RenderBox layout exception whenever accounts or categories exist!
  2. `DropdownButtonFormField` with `initialValue` does not reset visually when tapping **Clear**.
  3. Type filter chips display raw enum names (`debtPayment`, `savingsDeposit`, `savingsWithdrawal`).
- **Fix:**
  - Replace the two `DropdownButtonFormField`s inside `_FilterChips` with compact `FilterChip` / `ActionChip` buttons (e.g., `Account: Cash` or `Account` and `Category: Food` or `Category`) that open a modal bottom sheet picker.
  - Map `TransactionType` to clean display labels: `Expense`, `Income`, `Transfer`, `EMI`, `Savings +`, `Savings -`.
  - Add a widget test in `test/widget/transactions_screen_test.dart` with non-empty `accountViewsProvider` and `categoryViewsProvider` overrides to prove zero layout errors and working Clear reset.

---

### [ ] Fix 4 — Fix `savingsWithdrawal` & Dropdown Guards in `QuickAddSheet`
- **File:** `lib/presentation/screens/quick_add/quick_add_sheet.dart`
- **Problems:**
  1. When opened via `SavingsScreen` **Withdraw** button or editing a `savingsWithdrawal` transaction, `_type` is set to `TransactionType.savingsWithdrawal` (`line 68`), so line 408 (`if (_type == TransactionType.savingsDeposit)`) evaluates to `false` and **hides the Deposit/Withdraw toggle and Savings Goal dropdown**.
  2. `DropdownButtonFormField` passes `initialValue` without verifying the value exists in `items`, which crashes with an assertion error if streams are still loading or a referenced item was archived/renamed.
  3. Picking a Loan in EMI mode does not auto-fill `loan.monthlyEmi` when the amount field is empty.
- **Fix:**
  - In `initState`, if resolved type is `TransactionType.savingsWithdrawal`, set `_type = TransactionType.savingsDeposit` and `_withdrawal = true`.
  - Guard every dropdown's value: e.g., `accounts.any((a) => a.name == _accountFrom) ? _accountFrom : null` (and same for `_accountTo`, `_category`, `_linkedTo`).
  - When selecting a Loan in the Loan dropdown, if `_amount.text.trim().isEmpty`, populate `_amount.text = MoneyFormat.decimal(loan.monthlyEmi)`.
  - Add widget tests in `test/widget/quick_add_widget_test.dart` for `savingsWithdrawal` prefill (confirming `Withdraw` segment and `Savings goal` dropdown are visible) and empty-stream safety.

---

### [ ] Fix 5 — Wire `renameWithCascade`, Edit Account Button & `nextCardDueDate`
- **Files:**
  - `lib/presentation/screens/accounts/account_form_sheet.dart:104-112`
  - `lib/presentation/screens/accounts/account_ledger_screen.dart:44`
  - `lib/presentation/screens/accounts/accounts_screen.dart:124,231-243`
- **Problems:**
  1. `AccountFormSheet._save()` calls `accountsDao.upsert(...)` directly and **never calls `accountsDao.renameWithCascade(...)`**, so renaming an account orphans its transactions.
  2. There is no Edit button anywhere in the UI to open `AccountFormSheet(editing: acc)`.
  3. `AccountDueDate.from` hardcodes `DateTime.now().month`, showing past dates instead of the next upcoming due date.
- **Fix:**
  - In `AccountFormSheet._save()`, if `widget.editing != null && widget.editing!.name != name`, call `await ref.read(databaseProvider).accountsDao.renameWithCascade(widget.editing!.name, name);` before `upsert(...)`.
  - Add an Edit `IconButton(icon: Icon(Icons.edit_outlined))` to `AccountLedgerScreen` AppBar that opens `AccountFormSheet(editing: acc)`.
  - In `AccountsScreen`, replace `AccountDueDate.from(item.account)` with `const AccountCalculator().nextCardDueDate(item.account, DateTime.now())` and format with `DateFormat('d MMM')`.

---

### [ ] Fix 6 — Wire Real Tabs Into `PlanScreen` (Remove `"Phase 3"` Placeholders)
- **Files:**
  - `lib/presentation/screens/plan/plan_screen.dart`
  - `lib/presentation/screens/loans/loans_screen.dart`
  - `lib/presentation/screens/savings/savings_screen.dart`
  - `lib/presentation/screens/budget/budget_screen.dart`
- **Problem:** Tapping the **Plan** bottom nav tab still shows three `"Phase 3"` placeholder views.
- **Fix:**
  - Extract body widgets (`LoansTabBody`, `SavingsTabBody`, `BudgetTabBody`) from `LoansScreen`, `SavingsScreen`, and `BudgetScreen` so there are no nested `Scaffold`s inside `PlanScreen`.
  - Wire those three bodies into `PlanScreen`'s `TabBarView`.
  - Add an AppBar `+` button in `PlanScreen` (context-aware for active tab: Add Loan / Add Goal / Add Budget Line) plus a Recurring shortcut icon (`context.push('/recurring')`).
  - Keep standalone `/loans`, `/savings`, `/budget` routes working cleanly by wrapping the extracted bodies.

---

### [ ] Fix 7 — Fix `HomeScreen` Navigation/Dates, Category Seeding for Upgraded Users & Stray File
- **Files:**
  - `lib/presentation/screens/home/home_screen.dart:488,505,581`
  - `lib/data/seed/seed_data.dart:8-11`
  - `r34.txt` (repo root)
- **Fix:**
  - In `HomeScreen` `_AccountsStrip`, change `context.go('/accounts')` to `context.push('/accounts')` so back navigation returns to Home.
  - In `HomeScreen` `_ActionStrip`, format `lp.nextDue!` and `r.nextDueDate` with `DateFormat('d MMM yyyy')` (e.g., `Next 8 Dec 2026`, `Due 1 Dec 2026`) instead of raw `.toLocal()`.
  - In `seedIfEmpty(AppDatabase db)`, call `await db.categoriesDao.seedDefaultsIfEmpty();` **before** `if (existingAccounts.isNotEmpty) return;` so existing v1 users upgrading to v2 receive default categories.
  - Delete stray root file `r34.txt`.

---

### [ ] Fix 8 — Add `existsByName` & `renameWithCascade` to Loans, Savings & Budget DAOs
- **Files:**
  - `lib/data/database/daos/loans_dao.dart` + `lib/presentation/screens/loans/loan_form_sheet.dart`
  - `lib/data/database/daos/savings_dao.dart` + `lib/presentation/screens/savings/savings_form_sheet.dart`
  - `lib/data/database/daos/budget_dao.dart` + `lib/presentation/screens/budget/budget_form_sheet.dart` + `lib/presentation/screens/budget/budget_screen.dart`
- **Fix:**
  - `LoansDao`: add `existsByName(String name, {String? excludeId})` and `renameWithCascade(String oldName, String newName)` (atomically updates `Transactions.linkedTo` where `type == 'debtPayment'` + bumps `updatedAt`). Call both in `LoanFormSheet._save()`.
  - `SavingsDao`: add `existsByName(String name, {String? excludeId})` and `renameWithCascade(String oldName, String newName)` (atomically updates `Transactions.linkedTo` where `type in ('savingsDeposit', 'savingsWithdrawal')` + bumps `updatedAt`). Call both in `SavingsFormSheet._save()`.
  - `BudgetDao`: add `existsByCategory(String category, {String? excludeId})` and `seedDefaultBudgets()` (idempotent using `SeedData.budgetLines()`). Reject duplicate categories in `BudgetFormSheet._save()`, and add a `"Load Standard BDT Categories"` CTA button in `BudgetScreen`'s empty state.
  - Add DAO tests verifying duplicate rejection and cascade rename for Loans, Savings, and Budgets.

---

## 4. Remaining Roadmap Order (After Fix Pass Is 100% Green)

Run **one task per fresh Kilo Code session**, following `docs/superpowers/plans/2026-11-28-taka-tracker-complete-roadmap.md`:

1. **Task 3.5 — Visual Reports & Analytics (`fl_chart`)**
   - `ReportCalculator` + `CashFlowBarChart`, `ExpenseDonutChart`, `NetWorthLineChart` + `/reports` wired in `MoreScreen`.
2. **Task 4.1 — `SyncDao` & Outbox Instrumentation**
   - Register `SyncDao` in `AppDatabase`, enqueue `SyncOutbox` rows on local mutations across all 7 synced DAOs + `SettingsDao`, run `dart run build_runner build --delete-conflicting-outputs`.
3. **Task 4.2 — Complete `SupabaseSyncService` & `SyncScheduler`**
   - Update `_AccountRow` to sync `credit_limit`, `billing_day`, `due_day`.
   - Add sync for `categories`, `recurring_rules`, and `user_settings`.
   - Clear `SyncOutbox` after successful push; add 5s debounced `SyncScheduler` + `connectivity_plus` reconnect flush.
   - **Important:** Apply `supabase/migrations/20261128000003_tier1_categories_recurring_cards.sql` to the live Supabase project before running live cloud sync!
4. **Task 4.3 — Settings, Sync Status, Assumptions & Biometric/PIN App Lock**
   - Wire `SettingsDao.watchAll()` → reactive `appSettingsProvider` → `main.dart` (`themeMode`, `locale`, persisted `privacyMode`, `numberGroupingProvider`).
   - Build `SyncStatusScreen` (`/sync`), `SettingsScreen` (`/settings`), `AssumptionsScreen` (`/assumptions`), and `AppLockService` + `AppLockGate` (`local_auth` + salted 4-digit PIN fallback).
   - Remove all remaining `_todo` stubs in `MoreScreen`.
5. **Tasks 5.1 → 5.4 — Export, Notifications, Bangla L10n & Final Verification**
   - **5.1:** `ExcelBackupService` (8 sheets + `SyncMerger` conflict-safe import) + `BackupExportScreen` (`/backup`).
   - **5.2:** `PdfReportService` (branded A4 Monthly PDF + `printing`/`share_plus`).
   - **5.3:** `ReminderNotificationService` (EMI + Credit Card bill due reminders via `flutter_local_notifications` + `timezone`).
   - **5.4:** Full `app_en.arb` + `app_bn.arb` (Bangla), `flutter gen-l10n`, `AppLocalizations` wiring in `main.dart` and screens, update `README.md`, and run final verification gate (`flutter gen-l10n && dart run build_runner build --delete-conflicting-outputs && flutter analyze && flutter test`).
