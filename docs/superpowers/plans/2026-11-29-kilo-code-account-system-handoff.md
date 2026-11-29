# Taka Tracker — Account System Reliability & Main Bank Account (Kilo Code Handoff)

**Date:** 2026-11-29  
**Architecture Plan:** `docs/superpowers/plans/2026-11-29-account-system-reliability-and-main-bank.md`  
**Verified Baseline:**
- `flutter analyze`: **0 issues**
- `flutter test`: **160 passed, 0 failed**

---

## 1. Guardrails for Kilo Code (Read Before Editing)

1. **Inspect before editing:** Read `analysis_options.yaml`, `lib/domain/entities/entities.dart`, `lib/domain/calculators/account_calculator.dart`, and `lib/presentation/providers.dart` first.
2. **Riverpod 3 only:** Use `Notifier` / `NotifierProvider`, `Provider`, `StreamProvider`, `FutureProvider`. **Never** use `StateProvider` or `StateNotifierProvider`.
3. **Strict analyzer rules (`analysis_options.yaml`):**
   - `strict-casts: true`, `strict-raw-types: true`
   - `prefer_const_constructors`, `prefer_const_literals_to_create_immutables`
   - `require_trailing_commas`, `prefer_single_quotes`
   - `unawaited_futures`, `always_declare_return_types`, `avoid_dynamic_calls`
4. **Money rules:** Integer paisa everywhere (`1 BDT = 100 paisa`). Never use `double` for balances or totals. Render currency via `MoneyText`.
5. **No Drift schema bump in Tasks 1–9:** Phase 1 & Phase 2 MUST NOT bump `schemaVersion` or alter Drift/Supabase tables. Store `mainBankAccountId` as a synced key in `SettingsDao` (`user_settings`).
6. **Tombstone deletes only:** Never hard-delete synced rows; always call `softDelete(id)` and trigger `ref.read(supabaseSyncServiceProvider).syncNow()` (unawaited) after mutations.
7. **Git safety:** **Never run `git commit`** and **never edit `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`**.
8. **Verification gate:** After completing all tasks, run:
   - `flutter gen-l10n`
   - `flutter analyze` → **0 issues**
   - `flutter test` → **100% passing (including new tests)**

---

## 2. Phase 1 — Main Bank Account & Safe Defaults (Tasks 1–5)

### [ ] Task 1 — Add `mainBankAccountId` Synced Setting & Seed Default
- **Files:**
  - `lib/data/database/daos/settings_dao.dart`
  - `lib/data/seed/seed_data.dart`
- **Implementation:**
  1. In `SettingsDao.syncedSettingKeys`, add `'mainBankAccountId'`.
  2. Add helper methods on `SettingsDao`:
     - `Future<String?> getMainBankAccountId()` → returns `get('mainBankAccountId')` (trimmed, or `null` if empty).
     - `Future<void> setMainBankAccountId(String? accountId)` → calls `set('mainBankAccountId', accountId ?? '')`.
  3. In `seedIfEmpty(AppDatabase db)`:
     - Capture the returned `id` when inserting `'Bank Account'` (`type: 'bank'`).
     - If `await db.settingsDao.getMainBankAccountId()` is `null`/empty, set it to that `'Bank Account'` `id`.
     - **Important:** Change the empty-check in `seedIfEmpty` from `activeAccounts().isNotEmpty` to `allRows().isNotEmpty` so archiving all accounts never re-seeds starter rows.

---

### [ ] Task 2 — Domain Model (`isPrimary`, `notes`) & Pure Account Resolvers
- **Files:**
  - `lib/domain/entities/entities.dart`
  - `lib/domain/calculators/account_calculator.dart`
  - `lib/domain/calculators/dashboard_calculator.dart`
- **Implementation:**
  1. In `AccountView` (`entities.dart`), add:
     - `final bool isPrimary;` (default `false`)
     - `final String? notes;` (optional nullable)
  2. In `AccountCalculator` (`account_calculator.dart`):
     - Fix `availableCredit(AccountView account, List<TxnView> txns)`: return `null` when `limit == null || limit <= 0` (matching `creditUtilization`).
     - Add pure resolvers:
       ```dart
       /// Explicit Main Bank Account (active bank with isPrimary == true).
       AccountView? mainBankAccount(Iterable<AccountView> accounts);

       /// Main Bank Account if set, else first active bank account (sorted by name, id).
       AccountView? resolveMainBankOrFallback(Iterable<AccountView> accounts);

       /// Safe default source account for a given TransactionType.
       /// - income, debtPayment, savingsDeposit, savingsWithdrawal, transfer:
       ///   mainBankAccount -> first active bank -> first active non-credit-card -> null.
       ///   NEVER defaults to a credit card.
       /// - expense:
       ///   first active cash/mobileWallet -> mainBankAccount -> first active bank -> first active account.
       AccountView? defaultAccountFor(
         TransactionType type,
         Iterable<AccountView> accounts,
       );
       ```
     - Add canonical sort helper `List<AccountView> sortCanonical(Iterable<AccountView> accounts)`:
       - Group priority: `bank` (`isPrimary` first) → `cash` → `mobileWallet` → `creditCard`, tie-break by lowercase `name`, then `id`.
     - Add single-pass `Map<String, AccountComputed> computeAll(Iterable<AccountView> accounts, Iterable<TxnView> txns)` computing `moneyIn`, `moneyOut`, `balance`, `cardOwed`, `utilization`, and `availableCredit` in `O(A + T)`.
  3. In `DashboardCalculator` (`dashboard_calculator.dart`):
     - **Fix credit card overpayment net-worth leak:** Credit cards with a positive `currentBalance > 0` (overpayment/refund) MUST NOT vanish from `netPosition` or `safeToSpend`. Compute net liquid-minus-card as `cashAndBank + totalCardPositiveCredit - totalCardOwed` (equivalently summing `currentBalance` across all accounts) while keeping `totalCardOwed` (`max(0, -ccBalance)`) accurate for display.
     - Add `int? mainBankBalance(List<AccountView> accounts, List<TxnView> txns)` returning the balance of `mainBankAccount(accounts)` (or `null` if none set).
- **Tests:** Add unit tests in `test/domain/calculators_test.dart` covering:
  - `mainBankAccount`, `resolveMainBankOrFallback`, `defaultAccountFor` (proving credit card `"AMEX"` sorting before `"Cash"` is **never** picked for `debtPayment`, `savingsDeposit`, `income`, or `transfer`).
  - `availableCredit` returning `null` when `creditLimit == 0` or `< 0`.
  - Credit card overpayment (`balance > 0`) preserving Net Worth.
  - `computeAll` matching individual calculator outputs.

---

### [ ] Task 3 — Wire Riverpod Providers (`lib/presentation/providers.dart`)
- **File:** `lib/presentation/providers.dart`
- **Implementation:**
  1. Add `mainBankAccountIdProvider` reading `settingsMapProvider['mainBankAccountId']` (trimmed, `null` if empty).
  2. Update `accountViewsProvider` to map `notes: a.notes` and `isPrimary: a.id == mainBankId && AccountType.fromKey(a.type) == AccountType.bank`, sorted via `AccountCalculator.sortCanonical`.
  3. Add `mainBankAccountProvider` (`Provider<AccountView?>`) returning `const AccountCalculator().mainBankAccount(accounts)`.
  4. Refactor `accountBalancesProvider` to compute all balances via `AccountCalculator.computeAll(...)` in one pass instead of calling `currentBalance`/`cardOwed`/`creditUtilization`/`availableCredit` separately per account.

---

### [ ] Task 4 — Create Shared `AccountPickerField` Widget
- **File:** `lib/presentation/widgets/account_picker_field.dart` *(new)*
- **Requirements:**
  - Reusable `StatelessWidget` wrapping `DropdownButtonFormField<String>` (using `initialValue` or `value` safely — never asserting when `selectedName` isn't in `accounts`).
  - Displays each account's semantic icon & color (`AppIcons.forAccountType`, `AppIcons.colorForAccountType`), account name, and a compact `"Main"` pill badge when `account.isPrimary`.
  - Supports:
    - `required List<AccountView> accounts`
    - `required String? selectedName`
    - `required ValueChanged<String?> onChanged`
    - `required String label`
    - `String? excludeAccountName` (for Transfer `To account`, preventing `from == to`)
    - `bool showArchivedWarning` (when `selectedName != null` and not found in `accounts`, render a subtle inline helper/warning instead of silently wiping or crashing)
    - `String? Function(String?)? validator`
- **Tests:** Add widget tests verifying:
  - Renders without throwing when `accounts` is empty or `selectedName` is archived/missing.
  - Shows `"Main"` badge for primary bank account.
  - Excludes `excludeAccountName` from items.

---

### [ ] Task 5 — Wire Main Bank Account & Safe Defaults Across All Screens
- **Files:**
  - `lib/presentation/screens/accounts/account_form_sheet.dart`
  - `lib/presentation/screens/accounts/accounts_screen.dart`
  - `lib/presentation/screens/more/settings_screen.dart`
  - `lib/presentation/screens/home/home_screen.dart`
  - `lib/presentation/screens/quick_add/quick_add_sheet.dart`
  - `lib/presentation/screens/loans/loans_screen.dart`
  - `lib/presentation/screens/savings/savings_screen.dart`
  - `lib/presentation/screens/recurring/recurring_form_sheet.dart`
- **Implementation:**
  1. **`AccountFormSheet`:**
     - Add a `SwitchListTile` `"Set as Main Bank Account"` visible when `_type == AccountType.bank`.
     - On save: if enabled and `_type == AccountType.bank`, call `settingsDao.setMainBankAccountId(savedId)`. If editing the current Main Bank Account and the user turns off the switch OR changes `_type` away from `bank`, clear `mainBankAccountId` (or promote the sole remaining active bank if only one exists).
  2. **`SettingsScreen`:**
     - Add a **Main Bank Account** tile/selector showing the current Main Bank Account (or `"Not set"`), letting the user pick from active `AccountType.bank` accounts (or tap `"Add Bank Account"` opening `AccountFormSheet` pre-set to `AccountType.bank` if none exist), and triggering `syncNow()` on change.
  3. **`AccountsScreen`:**
     - Render sections in fixed canonical order: `Bank`, `Cash`, `Mobile Wallet`, `Credit Cards` (skip empty groups).
     - Show an `EmptyStateView` with `"Add Account"` CTA when `items.isEmpty`.
     - Display a `"Main"` badge on the primary bank card (pinned first in Bank section).
     - On Credit Card `Pay Bill`: prefill `QuickAddPrefill(type: 'transfer', accountFrom: defaultFrom?.name, accountTo: item.account.name, amountPaisa: ...)` using `AccountCalculator.defaultAccountFor(TransactionType.transfer, accounts)`.
     - Remove duplicate `_typeLabel` helper and use `AppIcons.labelForAccountType`.
  4. **`HomeScreen`:**
     - In `_AccountsStrip`: pin Main Bank first (already sorted by `accountBalancesProvider`), show a compact `"Main"` badge on it, and wrap each card in `InkWell(onTap: () => context.push('/accounts/${it.account.id}'))`. Collapse the strip cleanly when `items.isEmpty` instead of a 124px blank box.
     - In `_QuickActionsRow` & `_ActionStrip`: prefill `accountFrom` using `AccountCalculator.defaultAccountFor(...)` for Income, Transfer, Expense, and EMI `Pay`.
  5. **`QuickAddSheet`:**
     - Replace the raw account dropdowns with `AccountPickerField` (passing `excludeAccountName: _accountFrom` to the `To account` picker).
     - Pre-select `_accountFrom` visually on open via `AccountCalculator.defaultAccountFor(...)` when creating a new transaction (no blank dropdown!).
     - Fix contextual label: `"To account"` for `income` and `savingsWithdrawal`, `"From account"` for `expense`, `transfer`, `debtPayment`, `savingsDeposit`.
     - Fix dead validation-order fallback code (`quick_add_sheet.dart:157-201`): resolve defaults *before* calling `_validate()`.
  6. **`LoansScreen`:**
     - Replace silent `accounts.first` debit in `_markPaid` (`loans_screen.dart:78-98`): open `showQuickAdd` prefilled with `type: 'debtPayment'`, `linkedTo: lp.loan.name`, `amountPaisa: lp.loan.monthlyEmi`, and `accountFrom: defaultAccountFor(TransactionType.debtPayment, accounts)?.name` so the user confirms or switches the funding account before debiting.
  7. **`SavingsScreen`:**
     - Prefill `Deposit` and `Withdraw` with `defaultAccountFor(TransactionType.savingsDeposit / savingsWithdrawal, accounts)?.name` instead of `accounts.first`.
  8. **`RecurringFormSheet`:**
     - **Fix crash:** Replace unguarded `_accountFrom` dropdown (`recurring_form_sheet.dart:174-190`) with `AccountPickerField` and guard `_category` membership in filtered categories (filtered by `_type`: income vs expense).
     - Default `_accountFrom` to `defaultAccountFor(...)` instead of hardcoded `'Cash'`.

---

## 3. Phase 2 — Account Integrity, Reconciliation & Bug Fixes (Tasks 6–9)

### [ ] Task 6 — Preserve `notes` & Opening Balance Sign in `AccountFormSheet`
- **File:** `lib/presentation/screens/accounts/account_form_sheet.dart`
- **Implementation:**
  1. Add an optional `Notes` `TextFormField` initialized from `widget.editing?.notes ?? ''`, and pass `notes: trimmedNotesOrNull` to `accountsDao.upsert(...)` so existing notes are never wiped.
  2. For non-credit-card accounts, preserve signed opening balance on edit (allow negative overdraft opening balance instead of loading `bal.abs()` and forcing positive). For credit cards, keep amount owed entry clearly labeled and stored as `-amount.abs()`.

---

### [ ] Task 7 — Safe Archive Flow & `AccountLedgerScreen` Fixes
- **Files:**
  - `lib/presentation/screens/accounts/account_form_sheet.dart`
  - `lib/presentation/screens/accounts/account_ledger_screen.dart`
  - `lib/presentation/providers.dart`
- **Implementation:**
  1. In `AccountFormSheet` Archive action:
     - Show a confirmation `AlertDialog` warning if the account has a non-zero balance or active `RecurringRules` referencing it.
     - Prevent archiving if it is the only remaining active account (show snackbar explaining at least one account is required).
     - If confirmed: clear `mainBankAccountId` if it matches `widget.editing!.id`, call `accountsDao.softDelete(widget.editing!.id)`, trigger `unawaited(ref.read(supabaseSyncServiceProvider).syncNow())`, clear `transactionFilterProvider` if it filtered by this account name, and return `true` from the sheet (`Navigator.of(context).pop(true)`).
  2. In `AccountLedgerScreen`:
     - Handle `accountViewsProvider.isLoading` with a loading `Scaffold` (with `AppBar`) instead of flashing `"Account not found"`.
     - If `account == null` after loading, render a `Scaffold` **with an `AppBar` (back button)** + `EmptyStateView`.
     - When the AppBar Edit sheet returns `true` (archived), immediately `context.pop()` back to `/accounts`.
     - Make transaction rows tappable (opening `TransactionDetailSheet`) and show formatted date + transfer direction (`→ accountTo` / `← accountFrom`).

---

### [ ] Task 8 — Fix Balance Reconciliation (`AccountLedgerScreen._reconcile`)
- **Files:**
  - `lib/domain/calculators/amount_parser.dart`
  - `lib/presentation/screens/accounts/account_ledger_screen.dart`
- **Implementation:**
  1. Add `AmountParser.tryParseSignedOrZeroPaisa(String raw)` allowing `0` and optional leading `-` (while keeping existing `tryParsePaisa` strict `> 0` for normal transactions).
  2. In `AccountLedgerScreen._reconcile`:
     - Dispose `TextEditingController` cleanly (e.g., via `.whenComplete(ctrl.dispose)` or a small stateful dialog widget).
     - Support reconciling to **`৳0`** and reconciling **Credit Cards** (prompt clearly for `"Current amount owed (৳)"` when `acc.type.isCreditCard`, converting entered `>= 0` owed amount to `-owedPaisa`).
     - Update `openingBalance` directly on `AccountsDao.upsert(...)` (`newOpening = acc.openingBalance + diff`) instead of inserting a fake `'income'`/`'expense'` transaction under `'Other'` — so reconciling **never distorts monthly income, expenses, budgets, or savings rate**!
     - Trigger `unawaited(ref.read(supabaseSyncServiceProvider).syncNow())` and show a confirmation `SnackBar`.

---

### [ ] Task 9 — Harden `renameWithCascade`, `TxnValidator` & Excel Import
- **Files:**
  - `lib/data/database/daos/accounts_dao.dart`
  - `lib/presentation/screens/accounts/account_form_sheet.dart`
  - `lib/domain/calculators/txn_validator.dart`
  - `lib/data/export/excel_backup_service.dart`
- **Implementation:**
  1. In `AccountsDao`:
     - Add `Future<void> updateAccountWithOptionalRename({...})` (or scope `renameWithCascade` by `accountId` + `deleted.equals(false)`) that executes rename + field updates in **one atomic `transaction(...)`** and enqueues all modified `accounts`, `transactions`, and `recurringRules` rows into `SyncOutbox`.
     - Prevent creating a new account whose trimmed lowercase name collides with a soft-deleted account that still has non-deleted transactions (or document/check in `existsByName` with an optional `includeDeletedWithTxns` guard) to prevent silent historical transaction resurrection.
  2. In `TxnValidator`:
     - Keep backward compatibility or add `validateWithAccounts({required Iterable<AccountView> accounts, ...})` that populates `warnings` for:
       - `debtPayment` or `savingsDeposit` sourced from a `creditCard`.
       - Non-empty `accountTo` on non-transfer types or `linkedTo` on non-loan/savings types (hard error).
  3. In `ExcelBackupService`:
     - Trim `accountTo` in `_optString` (lines 1200–1208) so trailing whitespace never breaks transfer balances.
     - Validate imported `accounts.type`, `transactions.type`, `transactions.amount > 0`, `creditLimit > 0` (when non-null), and `billingDay`/`dueDay` (`1..31`) before inserting into SQLite; collect clear row errors instead of inserting invalid values that break Supabase sync.

---

## 4. Quick Bonus Fixes (Current Uncommitted Files)

Before finishing, also clean up the 3 verified issues in the currently uncommitted `ScaffoldWithNav` / l10n changes:
- [ ] **`lib/l10n/app_bn.arb:82`:** Fix Bengali typo `"exitPrompt": "বেরিতে আবার ব্যাক চাপুন"` → `"বের হতে আবার ব্যাক চাপুন"` (and add new Main Bank Account EN/BN keys, then run `flutter gen-l10n`).
- [ ] **`lib/presentation/widgets/scaffold_with_nav.dart`:**
  - Deduplicate the two `PopScope` wrappers into one.
  - On back press: if `widget.navigationShell.currentIndex != 0`, call `widget.navigationShell.goBranch(0)` and clear `_lastBackAt = null` instead of prompting to exit.
  - Use `behavior: SnackBarBehavior.floating` on the exit prompt `SnackBar` so it doesn't detach the center-docked FAB from the `BottomAppBar` notch.
  - Reset `_lastBackAt = null` before returning `true` on confirmed exit.
  - Add a widget test for back-to-Home and double-back-to-exit behavior.

---

## 5. Copy-Paste Prompt for Kilo Code

```text
Please read `docs/superpowers/plans/2026-11-29-kilo-code-account-system-handoff.md` and implement all tasks in Sections 2, 3, and 4 (Tasks 1–9 + Quick Bonus Fixes) step by step.

Follow every guardrail in Section 1 strictly:
- Riverpod 3 only (no StateProvider / StateNotifierProvider)
- Do NOT bump Drift schemaVersion or edit GeneratedPluginRegistrant.java
- Do NOT run git commit
- Add unit and widget tests for every task
- Run `flutter gen-l10n`, `flutter analyze` (must be 0 issues), and `flutter test` (must be 100% passing) before finishing.

When finished, summarize all modified/added files and test results so another agent can review your diff.
```
