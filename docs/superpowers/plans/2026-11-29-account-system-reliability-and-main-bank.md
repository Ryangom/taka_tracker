# Taka Tracker — Account System Reliability Upgrade & Main Bank Account Plan

> **For agentic workers:** Use `superpowers:subagent-driven-development` or `superpowers:executing-plans` to execute this plan phase-by-phase. Steps use checkbox (`- [ ]`) syntax for tracking.

**Date:** 2026-11-29  
**Baseline:** `flutter analyze` — **0 issues** | `flutter test` — **160/160 passing**  
**Goal:** Make Taka Tracker's account system rock-solid across offline SQLite, Supabase sync, Excel backup/import, domain calculators, and UI flows, and introduce a first-class **Main Bank Account** that drives safe defaults across Home, Quick Add, Loans, Savings, Recurring Rules, and Credit Card bill payments.

---

## 1. Root Cause & Audit Summary

Across the Data/Sync, Domain/Calculator, and Presentation layers, three structural gaps drive most current account reliability bugs:

1. **String-name references instead of UUID `id`:** `Accounts` uses a UUID primary key, but `Transactions.accountFrom/accountTo`, `RecurringRules.accountFrom`, `TransactionFilter.accountName`, and all calculators join on exact, case-sensitive display `name` with zero foreign keys.
2. **No Main / Default account concept:** Multiple flows fall back to alphabetical `accounts.first` or hardcoded `'Cash'`. Because `AccountsDao.watchActive()` orders by `name ASC`, a credit card (e.g., `"AMEX"`, `"BRAC Visa"`) can silently become the default funding source for EMIs, savings deposits, Quick Add, and card bill payments.
3. **Soft-delete conflated with archiving:** Archiving sets `deleted = true`, removing the account from `watchActive()` — which silently rewrites historical Net Worth while leaving dangling references in `Transactions` and `RecurringRules`.

### Verified Issues Inventory

| # | Severity | Layer | File(s) | Finding | Target Phase |
|---|---|---|---|---|---|
| 1 | **Critical** | UI | `lib/presentation/screens/recurring/recurring_form_sheet.dart:156-190` | `DropdownButtonFormField` passes `_accountFrom` without membership validation → throws Flutter assertion crash if account is archived or loading. | Phase 1 |
| 2 | **Critical** | UI / Domain | `lib/presentation/screens/loans/loans_screen.dart:78-91`, `accounts_screen.dart:289-296`, `savings_screen.dart:91-93`, `quick_add_sheet.dart:154-165` | Arbitrary alphabetical `accounts.first` / hardcoded `'Cash'` fallback debits credit cards for EMIs/savings, breaks Credit Card `Pay Bill` when card sorts first (`source == destination`), and silently saves blank dropdowns. | Phase 1 |
| 3 | **High** | Data / Sync | `lib/data/database/daos/accounts_dao.dart:45-50` | **Name-reuse resurrection bug:** `existsByName` only checks active accounts; recreating an archived account's name silently inherits all historical transactions & recurring rules. | Phase 2 / 3 |
| 4 | **High** | Data / Sync | `lib/data/seed/seed_data.dart:20-34`, `lib/data/onesync/sync_merger.dart:23-43` | **Multi-device seed duplication:** Random UUID v4 starter accounts duplicate across offline devices on sync → `AccountCalculator` double-counts balances and `AccountsDao.byName` throws `StateError`. | Phase 3 |
| 5 | **High** | Data | `lib/domain/entities/entities.dart:90-108`, `account_form_sheet.dart:109-117`, `accounts_dao.dart:34` | **Silent `notes` wipe:** Editing any account passes `notes: Value(null)` and erases existing notes. | Phase 2 |
| 6 | **High** | Domain | `lib/domain/calculators/account_calculator.dart:61-72`, `dashboard_calculator.dart:47-58` | **Credit card overpayment leak:** Positive card balances (overpayment/refund) are clamped to `0` by `cardOwed` and skipped by `cashAndBank`, causing Net Worth to artificially drop. | Phase 2 |
| 7 | **High** | UI / Domain | `lib/presentation/screens/accounts/account_ledger_screen.dart:148-195` | **Broken reconciliation:** `AmountParser` rejects `0` and negatives (cannot reconcile to `৳0` or credit cards); logs synthetic `income`/`expense` under `'Other'` distorting monthly reports; leaks `TextEditingController`; misses `syncNow()`. | Phase 2 |
| 8 | **High** | UI | `lib/presentation/screens/accounts/account_form_sheet.dart:235-247`, `account_ledger_screen.dart:25-39` | One-tap Archive has no confirmation, no balance/recurring check, no `syncNow()`, and leaves `AccountLedgerScreen` on a dead-end `EmptyStateView` with no `AppBar`/back button. | Phase 2 |
| 9 | **Medium** | Data | `lib/data/database/daos/accounts_dao.dart:55-89` | `renameWithCascade` lacks `deleted.equals(false)` and `id` scoping, mismatches `existsByName` case/trimming, and runs outside the form's subsequent `upsert` transaction. | Phase 2 |
| 10 | **Medium** | Data / Backup | `lib/data/export/excel_backup_service.dart:332-534,629`, `supabase_sync_service.dart:417-420` | Excel import doesn't trim `accountTo` (`_optString`) and skips enum/range validation; `_fetchTable` lacks pagination (PostgREST 1,000-row cap). | Phase 2 / 3 |
| 11 | **Medium** | Domain | `lib/domain/calculators/account_calculator.dart:91-97`, `lib/presentation/providers.dart:493-502`, `txn_validator.dart:21` | `availableCredit` returns `0` instead of `null` when `creditLimit <= 0`; `accountBalancesProvider` scans `txns` 8× per card; `TxnValidator.warnings` is unused; `AccountFormSheet` flips negative non-card opening balances positive on edit. | Phase 1 / 2 |
| 12 | **Medium** | Data / SQL | `supabase/migrations/20261128000003_tier1_categories_recurring_cards.sql:5-8` | Missing DB `CHECK` constraints on `credit_limit > 0`, `billing_day 1..31`, `due_day 1..31`, and non-empty `accounts.name`. | Phase 3 |
| 13 | **Low** | UI | `home_screen.dart:781-855`, `accounts_screen.dart:57-60` | Home `_AccountsStrip` cards aren't tappable; `AccountsScreen` group order shifts with alphabetical account names; 3 screens duplicate inconsistent account pickers. | Phase 1 |

---

## 2. Architecture Decision: Main Bank Account

### Chosen Storage Strategy
- **Phase 1 (Zero DB Migration):** Store the designated Main Bank Account's **UUID `id`** (never display `name`) under synced key `'mainBankAccountId'` in `Settings` / `public.user_settings` (`SettingsDao.syncedSettingKeys`).
  - **Why:** Zero Drift/Supabase migration risk, automatically syncs via `user_settings` and `.xlsx` backup, rename-proof, and inherently single-valued (prevents multi-device dual-primary unique-constraint conflicts).
  - Map `isPrimary: a.id == mainBankId && a.type == AccountType.bank` onto `AccountView` inside `accountViewsProvider` so all pure domain calculators and UI widgets read a clean `account.isPrimary` boolean.
- **Phase 3 Enhancement:** Add local `updatedAt` to Drift `Settings` for true per-key LWW sync across devices (or promote to `accounts.is_primary` alongside the v3 migration for `is_archived` / `include_in_net_worth`).

### Canonical Resolution & Fallback Rules (Pure Domain)
All screens and providers MUST use `AccountCalculator` resolvers instead of `accounts.first` or `'Cash'`:

1. `mainBankAccount(accounts)` → Active `AccountType.bank` with `isPrimary == true` (deterministic tie-breaker by `name`, then `id`; `null` if none designated).
2. `resolveMainBankOrFallback(accounts)` → `mainBankAccount` → first active `AccountType.bank` → `null`.
3. `defaultAccountFor(TransactionType type, accounts)`:
   - **`income`, `debtPayment`, `savingsDeposit`, `savingsWithdrawal`, `transfer` (source):** `mainBankAccount` → first active `bank` → first active non-credit-card (`cash` / `mobileWallet`) → `null` (**never auto-select a `creditCard`**).
   - **`expense`:** First active `cash`/`mobileWallet`, else `mainBankAccount`, else first active account.
   - **Credit Card `Pay Bill` (`transfer` to card):** `accountFrom = defaultAccountFor(TransactionType.transfer, accounts)`, `accountTo = card.name` (guaranteed `from != to`).
4. **Lifecycle Rules:**
   - **Seed:** Mark seeded `'Bank Account'` as `mainBankAccountId` in `seedIfEmpty`.
   - **Type change (`bank` → non-bank):** Clear `mainBankAccountId` if it matched this account (auto-promote sole remaining active bank if exactly one exists).
   - **Archive:** Clear `mainBankAccountId` if matched (with fallback resolution).

---

## 3. Implementation Plan

### Phase 1 — Main Bank Account, Safe Defaults & Shared Picker (Zero Migration)

**Target outcome:** Users can set a **Main Bank Account**, see it pinned first with a `"Main"` badge across Home and Accounts, and every transaction/EMI/savings/card-bill/recurring flow defaults safely without crashes or accidental credit-card debits.

- [ ] **Task 1.1 — Settings key & Seed wiring**
  - Add `'mainBankAccountId'` to `SettingsDao.syncedSettingKeys` in `lib/data/database/daos/settings_dao.dart`.
  - Add `mainBankAccountId` getter/setter helper on `SettingsDao` (or `AppSettings` in `lib/domain/entities/entities.dart`).
  - Update `seedIfEmpty` in `lib/data/seed/seed_data.dart` to persist the seeded `'Bank Account'` UUID as `'mainBankAccountId'` if unset.
- [ ] **Task 1.2 — Domain `AccountView.isPrimary` & Pure Resolvers**
  - Add `final bool isPrimary;` (default `false`) and `final String? notes;` to `AccountView` in `lib/domain/entities/entities.dart`.
  - Add `mainBankAccount`, `resolveMainBankOrFallback`, `defaultAccountFor`, and single-pass `computeAll` (`O(A + T)`) to `lib/domain/calculators/account_calculator.dart`.
  - Add `mainBankBalance` and optional `mainBankCoverage` (Main Bank balance minus 30-day upcoming EMIs & recurring bills) to `lib/domain/calculators/dashboard_calculator.dart`.
  - Fix `AccountCalculator.availableCredit` to return `null` when `creditLimit <= 0`.
- [ ] **Task 1.3 — Riverpod Providers (`lib/presentation/providers.dart`)**
  - Expose `mainBankAccountIdProvider` and `mainBankAccountProvider`.
  - Map `isPrimary` and `notes` in `accountViewsProvider`.
  - Refactor `accountBalancesProvider` to use `AccountCalculator.computeAll` and sort deterministically (canonical type order: `bank` [Main Bank first] → `cash` → `mobileWallet` → `creditCard`, then `name`).
- [ ] **Task 1.4 — Reusable `AccountPickerField` Widget**
  - Create `lib/presentation/widgets/account_picker_field.dart` with account-type icons/colors, `"Main"` pill badge, invalid/archived value guard (never throws Dropdown assertion), optional `excludeAccountName`, and clear fallback banner when editing a historical transaction linked to an archived account.
- [ ] **Task 1.5 — Wire Main Bank Account Across UI**
  - **`AccountFormSheet` (`account_form_sheet.dart`):** Add `"Set as Main Bank Account"` switch when `_type == AccountType.bank`; clear `mainBankAccountId` if type changes away from `bank`.
  - **`SettingsScreen` (`settings_screen.dart`):** Add **Main Bank Account** selector under a dedicated Accounts/Defaults tile listing active `bank` accounts (with CTA to create a bank account if none exist).
  - **`AccountsScreen` (`accounts_screen.dart`):** Enforce canonical section order (`Bank`, `Cash`, `Mobile Wallet`, `Credit Cards`), pin Main Bank first with `"Main"` badge, add empty state, and prefill `Pay Bill` with `accountFrom: mainBankAccount?.name`.
  - **`HomeScreen` (`home_screen.dart`):** Pin Main Bank first in `_AccountsStrip` with `"Main"` badge, wrap every account card in `InkWell` navigating to `/accounts/${id}`, and prefill Income/Transfer/EMI quick actions with `mainBankAccount?.name`.
  - **`QuickAddSheet`, `LoansScreen`, `SavingsScreen`, `RecurringFormSheet`:** Replace all `accounts.first` and `'Cash'` fallbacks with `defaultAccountFor(...)` + `AccountPickerField`; fix `RecurringFormSheet` dropdown crash and category-by-type filtering; replace silent `LoansScreen._markPaid` debit with prefilled confirmation/Quick Add flow; fix `QuickAddSheet` validation-order dead code and contextual `"To account"`/`"Account"` label for Income/Savings Withdrawal.
- [ ] **Task 1.6 — Phase 1 Tests & L10n**
  - Add EN & BN strings (`mainBankAccount`, `mainBankBadge`, `setAsMainBank`, etc.) to `lib/l10n/app_en.arb` & `lib/l10n/app_bn.arb` and run `flutter gen-l10n`.
  - Add unit tests for `AccountCalculator` resolvers + `computeAll` and widget tests for `AccountPickerField`, `RecurringFormSheet` archived-account safety, `Pay Bill` prefill, and `Main Bank` selection.

---

### Phase 2 — Account Integrity, Reconciliation & Bug Fixes

**Target outcome:** Editing, renaming, reconciling, archiving, and importing accounts never loses data, corrupts balances, or leaves dead-end screens.

- [ ] **Task 2.1 — Preserve `notes` & Opening Balance Sign on Edit**
  - Pass existing `notes` (and add an optional Notes field) in `AccountFormSheet._save` so `AccountsDao.upsert` never overwrites `notes` with `null`.
  - Preserve negative opening balances on non-card accounts (overdraft) instead of forcing `.abs()`.
- [ ] **Task 2.2 — Safe Archive Flow & Ledger Navigation**
  - Add confirmation dialog in `AccountFormSheet` Archive action showing current balance and count of referencing active `RecurringRules`.
  - Warn/block when archiving the last active account or an account with non-zero balance (offering a quick `"Transfer Balance"` action).
  - Clear `mainBankAccountId` if archived, trigger `syncNow()`, and pop cleanly back to `/accounts` when triggered from `AccountLedgerScreen`.
  - Add an `AppBar` with back navigation on `AccountLedgerScreen`'s `account == null` fallback and handle loading state (`AsyncLoading`) without flashing `"Account not found"`.
  - Make `AccountLedgerScreen` transaction rows tappable (opening `TransactionDetailSheet`) with date and signed transfer direction.
- [ ] **Task 2.3 — Fix Balance Reconciliation (`AccountLedgerScreen._reconcile`)**
  - Support `৳0` and signed values (so credit card balances and zero balances reconcile accurately) using a dedicated signed amount parser (`AmountParser.tryParseSignedOrZeroPaisa`).
  - Dispose `TextEditingController` properly, show confirmation snackbar, and call `syncNow()`.
  - Avoid distorting monthly income/expense reports on reconciliation (adjust `openingBalance` when reconciling initial setup, or tag/exclude reconciliation adjustments from `MonthlyCalculator` / `BudgetCalculator`).
- [ ] **Task 2.4 — Fix Credit Card Overpayment & `TxnValidator` Warnings**
  - Update `DashboardCalculator.netPosition` & `safeToSpend` so positive credit card balances (overpayments/refunds) are preserved rather than dropped.
  - Upgrade `TxnValidator` to accept `Iterable<AccountView>` and emit actionable `warnings` (credit card as EMI/savings source, overdraft, credit limit exceeded, backdated EMI before `trackingStartDate`, stray `accountTo`/`linkedTo`).
- [ ] **Task 2.5 — Harden `renameWithCascade` & Excel Import**
  - Scope `AccountsDao.renameWithCascade` by `accountId` + `deleted.equals(false)`, normalize trimmed case-insensitive matching, enqueue all cascaded rows into `SyncOutbox`, and combine rename + field updates in a single Drift transaction.
  - Clear or update `TransactionFilter.accountName` when an account is renamed/archived.
  - Trim `accountTo` in `ExcelBackupService._optString` and validate enums (`AccountType`, `TransactionType`), positive amounts, and `billingDay`/`dueDay` (`1..31`) before writing to SQLite.
- [ ] **Task 2.6 — Phase 2 Tests**
  - Add DAO tests for `renameWithCascade` (tombstone isolation, atomic edit+rename), `notes` preservation, signed/zero reconciliation, credit card overpayment net worth, `TxnValidator` warnings, and malformed Excel import rejection.

---

### Phase 3 — Structural Hardening (Drift v3 + Supabase Migration)

**Target outcome:** True multi-device resilience, non-destructive archiving, and elimination of string-name coupling.

- [ ] **Task 3.1 — Drift v3 & Supabase Migration (`is_archived`, `include_in_net_worth`, `CHECK` constraints)**
  - Fix `database.dart` `onUpgrade` guard from `from == 1 && to >= 2` to `if (from < 2)` / `if (from < 3)`.
  - Add `isArchived` (default `false`) and `includeInNetWorth` (default `true`) to `Accounts` (Drift + Supabase migration + `ExcelBackupService` backward-compatible columns).
  - Separate UI archiving (`isArchived = true`, excluded from pickers/new txns while preserving historical net worth) from hard tombstone deletion (`deleted = true`).
  - Add Postgres `CHECK` constraints: `length(trim(name)) > 0`, `credit_limit is null or credit_limit > 0`, `billing_day is null or billing_day between 1 and 31`, `due_day is null or due_day between 1 and 31`.
  - Add `updatedAt` to local Drift `Settings` table for true per-key LWW sync.
- [ ] **Task 3.2 — Deterministic Starter Seed IDs & Paginated Sync**
  - Replace random UUID v4 starter account IDs in `seed_data.dart` with deterministic UUID v5 IDs (or dedup starter accounts by name during initial sync) and check `allRows()` instead of `activeAccounts()` in `seedIfEmpty`.
  - Add range pagination loop to `SupabaseSyncService._fetchTable` so sync never silently truncates at 1,000 rows.
- [ ] **Task 3.3 — UUID `accountId` Reference Migration (Eliminate Name Coupling)**
  - Add nullable `accountFromId` / `accountToId` columns on `Transactions` and `accountFromId` on `RecurringRules` (backfilled from `Accounts` on migration, dual-written during transition), then switch `AccountCalculator`, `TransactionsDao`, and `TransactionFilter` to join on `accountId` — permanently eliminating rename cascades, split-brain sync renames, and archived-name resurrection bugs.

---

## 4. Verification Checklist (Run After Every Phase)

- [ ] `flutter gen-l10n` (whenever `.arb` files change)
- [ ] `flutter analyze` → **0 issues**
- [ ] `flutter test` → **all existing 160+ tests + new tests pass**
- [ ] Manual smoke matrix:
  - Create 2 Bank accounts + 1 Credit Card sorting alphabetically first (e.g., `"AMEX"`).
  - Set the second bank as **Main Bank Account** (via Account Form and via Settings).
  - Verify Main Bank pins first with `"Main"` badge on Home & Accounts; tap Home account card → opens Ledger.
  - Test Quick Add (Expense, Income, Transfer, EMI, Savings), Credit Card `Pay Bill`, Loans `Mark Paid`, Savings `Deposit/Withdraw`, and Recurring rule creation — verify `"AMEX"` is never auto-selected as source.
  - Rename, edit notes, reconcile to `৳0` and credit card balance, archive Main Bank Account, and verify fallback + sync + `.xlsx` export/import round-trip.
