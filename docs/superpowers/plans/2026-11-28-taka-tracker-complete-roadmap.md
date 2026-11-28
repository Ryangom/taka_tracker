# Taka Tracker — Full Application Audit, UI/UX Architecture & Phases 2–5 Implementation Plan (with Tier 1 Upgrades)

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transform Taka Tracker from its Phase 1 scaffold into a complete, production-ready, offline-first personal finance app for Bangladesh (BDT `৳`) covering Daily Transactions, Accounts & Credit Card Limits, Safe-to-Spend & Privacy Mode (Phase 2), Loans/Savings/Budget, Recurring Bills & Custom Categories, Visual Reports (Phase 3), Resilient Sync, Outbox, Settings & Biometric/PIN App Lock (Phase 4), and Excel/PDF Export, EMI + Card Due Reminders, Bangla Localization & Polish (Phase 5).

**Architecture:** Clean 3-layer Flutter architecture — Drift SQLite (schema v2 with safe incremental migrations) as the local runtime source of truth, pure integer-paisa domain calculators (`1 BDT = 100 paisa`), Riverpod 3 reactive providers, GoRouter navigation, and bidirectional Supabase Postgres sync (LWW via `SyncMerger` + tombstones + outbox across 7 tables + `user_settings`) with portable `.xlsx` backup/import and branded PDF reporting.

**Tech Stack:** Flutter 3.44 / Dart 3.12, `flutter_riverpod` 3, `go_router` 14, `drift` + `sqlite3_flutter_libs`, `supabase_flutter` 2, `connectivity_plus`, `local_auth`, `flutter_secure_storage`, `fl_chart`, `excel`, `pdf` + `printing` + `share_plus`, `flutter_local_notifications` + `timezone`, `intl` + ARB l10n.

**Spec / Baseline Sources:** `README.md`, existing schema (`lib/data/database/tables.dart`, `supabase/migrations/`), existing domain calculators (`lib/domain/calculators/`), `lib/app/theme.dart`, and confirmed Tier 1 upgrades (`Safe to Spend`, `Privacy Mode + Biometric/PIN Lock`, `Recurring Bills & Salary`, `Custom Categories Manager`, `Credit Card Limits & Due Dates`).

---

## 1. Full Application Audit (Current State)

Verified baseline: `flutter analyze` passes with **0 issues**; `flutter test` passes **31/31 tests**.

### What Is Complete (Phase 1 + Supabase Foundation)
- **Domain layer (`lib/domain/`):** All 8 pure calculators & validators (`AccountCalculator`, `LoanCalculator`, `SavingsCalculator`, `BudgetCalculator`, `MonthlyCalculator`, `DashboardCalculator`, `TxnValidator`, `MoneyFormat`) are implemented and unit-tested.
- **Local DB (`lib/data/database/`):** Drift schema v1 (8 tables including `SyncOutbox` and `SyncLogs`), 6 DAOs, and `clearAllUserData()` on sign-out.
- **Cloud Auth & Base Sync (`lib/data/supabase/`, `supabase/migrations/`):** Supabase Postgres schema with 7 tables + strict RLS + profile trigger; `AuthScreen` (Sign In / Create Account); `ChangePasswordScreen` (strength meter, sign-out other devices); `SupabaseSyncService` bidirectional sync across 5 core data tables.
- **Shell & Theme (`lib/app/`, `lib/presentation/`):** Material 3 light/dark theme (`AppColors`), GoRouter auth guard, `ScaffoldWithNav` with 4 tabs (`Home`, `Activity`, `Plan`, `More`) + center-docked Quick Add FAB.

### Gaps, Bugs & Technical Debt Found
| # | Area | Finding | Planned Fix |
|---|---|---|---|
| 1 | **Sync Architecture Drift** | `README.md` specifies OneDrive (`flutter_appauth`), while the app already migrated to **Supabase Auth + Postgres**. `SyncOutbox` table is never written/flushed, `connectivity_plus` is unused, and `user_settings` is not synced to Supabase. | Standardize on **Supabase** as cloud sync + offline `.xlsx` export/import as portable Excel backup. Wire `SyncOutbox`, 5s debounced sync, connectivity listener, `user_settings` + new Tier 1 tables sync, and Sync Log UI (Phase 4). |
| 2 | **Quick Add (`quick_add_sheet.dart`)** | No account/category/loan/goal/date/notes pickers, no Savings Withdrawal option, no `TxnValidator` feedback, no Edit mode; silently grabs `accounts.first` via `ProviderScope.containerOf` workaround. | Rewrite as `ConsumerStatefulWidget` supporting Create + Edit, dynamic type-specific fields backed by custom `Categories`, live `TxnValidator` errors/warnings, and quick amount chips (Phase 2). |
| 3 | **Home Dashboard (`home_screen.dart`)** | Only shows Net Position + 4 cards + 1-line sync text. Triggers `ensureInitialSync` inside `build()` callback. | Upgrade to full executive dashboard: Hero Net Position + **Safe to Spend** pill + **Privacy Mode eye toggle**, 2x2 KPI grid, Monthly Cash Flow bar, Upcoming EMIs & Due Recurring Bills strip with 1-tap Log/Pay, Account Balances strip, Budget Watch alert, and Recent Activity (Phase 2). |
| 4 | **Activity (`transactions_screen.dart`)** | Flat list with raw `t.amount ~/ 100` formatting (no `MoneyFormat`, no grouping, no search/filter, no edit/delete). | Add sticky date headers with daily net totals, search, multi-facet filter chips, month switcher, swipe-to-delete with Undo, tap-to-edit detail sheet, and privacy-aware `MoneyText` (Phase 2). |
| 5 | **Plan Hub (`plan_screen.dart`)** | All 3 tabs (`Loans`, `Savings`, `Budget`) are `"Phase 3"` placeholder widgets. | Build full interactive Loans/EMI, Savings Goals, and Monthly Budget tabs + Recurring Rules & Custom Categories management (Phase 3). |
| 6 | **More Stubs (`more_screen.dart`)** | `Accounts`, `Reports`, `Settings`, `Assumptions` show `"TODO"` snackbars. | Implement all screens + `Sync Status & Log`, `Recurring Rules`, `Custom Categories`, `Backup & Export`, and `App Lock` (Phases 2–5). |
| 7 | **Rename Integrity** | `Transactions` and `BudgetLines` reference Accounts, Loans, Savings Goals, and Categories by `name` (mirroring workbook semantics). Renaming without cascading breaks balances/counts. | Implement atomic transactional cascade rename helpers in DAOs so renaming an account/loan/goal/category updates all referencing rows + bumps `updatedAt` + queues outbox (Phase 2 & 3). |
| 8 | **Settings & L10n Wiring (`main.dart`)** | Hardcodes `ThemeMode.system`, `supportedLocales: [Locale('en')]`, ignores `AppLocalizations.localizationsDelegates`, and ignores user's `numberGrouping` (`en_IN` vs `en_US`). | Wire reactive `appSettingsProvider` into `TakaTrackerApp` (theme + locale + privacyMode + appLock) and `MoneyText` everywhere (Phase 2, 4 & 5). |
| 9 | **DB Upgrade Safety (`database.dart`)** | `onUpgrade` drops and recreates all tables, risking user data loss on schema v2 bump. | Replace destructive `onUpgrade` immediately in Task 2.2 with safe incremental v1 → v2 migration (`addColumn` + `createTable`). |
| 10 | **Notifications & Export** | `flutter_local_notifications`, `timezone`, `excel`, `pdf`, `printing`, `share_plus` are installed and Android manifest permissions exist, but zero Dart code uses them. | Build `ExcelBackupService`, `PdfReportService`, and `ReminderNotificationService` (EMIs + Credit Card bill due dates) (Phase 5). |

---

## 2. Global Constraints

- **Money Integrity:** Every monetary amount in DB, sync payloads, and domain logic MUST be stored as integer paisa (`1 BDT = 100 paisa`, `BIGINT` in Postgres). Never use floating-point math for balances or totals.
- **Accounting Invariants:** Transfers NEVER change monthly income or expense totals; Credit Card owed is `max(0, -balance)`; one `debtPayment` transaction = one EMI installment (`date >= trackingStartDate`); `netPosition = cashAndBank + totalSavings - cardOwed - totalEmiOutstanding`; `safeToSpend = cashAndBank - cardOwed - upcomingEmi30d - upcomingRecurringBills30d`.
- **Offline-First & Multi-User Isolation:** Local Drift SQLite is always the runtime source of truth; all UI works 100% offline. Every Supabase table uses composite PK `(user_id, id)`, RLS policy `(select auth.uid()) = user_id`, index on `(user_id, updated_at desc)`, and explicit `grant select, insert, update, delete ... to authenticated`; signing out clears local user data and resets local lock state.
- **Tombstone Deletes:** All deletions of synced entities (`Transactions`, `Accounts`, `Loans`, `SavingsGoals`, `BudgetLines`, `Categories`, `RecurringRules`) MUST use `softDelete(id)` (`deleted = true`, `updatedAt = now.toUtc()`), never hard-delete.
- **Analyzer & Lints:** `analysis_options.yaml` enforces `strict-casts`, `strict-raw-types`, `prefer_const_constructors`, `require_trailing_commas`, `prefer_single_quotes`, `unawaited_futures`, `always_declare_return_types`, `avoid_dynamic_calls`. `flutter analyze` MUST stay 0 issues after every task.
- **Git Safety:** Never run `git commit` automatically unless explicitly requested by the user.

---

## 3. Review Focus (Critical Failure Modes & Edge Cases)

1. **Entity Rename Desync:** Renaming an Account (`"Cash"` → `"Wallet"`), Loan, Savings Goal, or Category must atomically update matching `Transactions` (and `BudgetLines` / `RecurringRules` for Categories/Accounts) and bump `updatedAt`, otherwise balances, budgets, and paid-installment counts drop to zero. *(Pinned in Task 2.2, 2.6, 3.1, 3.2, 3.4)*
2. **Duplicate Entity Names:** Creating two active Accounts, Loans, Savings Goals, Categories (same type), or Budget Categories with the same name (case-insensitive) corrupts name-based linkages. Enforce uniqueness validation at form and DAO level. *(Pinned in Task 2.6, 3.1, 3.2, 3.3, 3.4)*
3. **Decimal & Comma Amount Input:** Users entering `"1,250.50"`, `"৳500"`, `".75"`, or crore-scale BDT amounts must parse accurately into integer paisa without float rounding drift or crashing on non-numeric paste. *(Pinned in Task 2.1, 2.3)*
4. **Offline Edits Overwritten & Schema Upgrade Data Loss:** Upgrading existing Drift v1 SQLite databases to v2 MUST preserve every existing row (never drop tables); saving/deleting while offline must enqueue `SyncOutbox` rows and converge deterministically via `SyncMerger` LWW without resurrecting tombstones. *(Pinned in Task 2.2, 4.1, 4.2)*
5. **Malformed Excel Import, Month-End Recurring Dates & App Lock Lockout:** Importing malformed `.xlsx` rows must report errors without corrupting SQLite; recurring rules scheduled on day `31` must clamp cleanly to Feb 28/29 (`addMonths`); enabling Biometric Lock on a device without enrolled biometrics must gracefully fall back to a 4-digit PIN stored in `flutter_secure_storage` (never locking the user out). *(Pinned in Task 2.5, 3.4, 4.3, 5.1)*

---

## 4. UI/UX Design System & Visual Architecture

### Brand & Visual Language
- **Palette (`lib/app/theme.dart`):**
  - Primary Navy `#12263F` (trust, executive headers, Hero Net Position gradient)
  - Secondary Teal `#0F8B8D` (actions, savings, transfers, active indicators)
  - Semantic Green `#1E8E5A` (income, on-track, positive cash flow, healthy safe-to-spend)
  - Semantic Red `#C0392B` (expenses, overdue, over-budget, high card utilization >80%, negative safe-to-spend)
  - Semantic Amber `#D98E04` (EMIs/debt, due soon ≤7 days, budget watch ≥80%, moderate card utilization 50–80%)
  - Surfaces: Light `#F4F6F8` scaffold + `#FFFFFF` cards + `#E6F4F1` mint highlights; Dark `#0A1320` scaffold + `#15263B` cards + `#1E344D` elevated surfaces.
- **Typography & Numerals:**
  - Every currency figure (`৳...`) MUST use `fontFeatures: [FontFeature.tabularFigures()]` and render through `MoneyText` so **Privacy Mode** masks every figure globally as `৳ ••••••` in one tap.
  - Hero Net Position: `30sp` w800; KPI figures: `20sp` w800 with `FittedBox(scaleDown)`; Section titles: `16sp` w700; List primary: `15sp` w600; Captions/badges: `12sp` w600.
- **Spacing, Radii & Elevation:**
  - 8px base grid (`8, 12, 16, 20, 24`). Cards: `borderRadius: 16`, subtle 1px border (`outlineVariant` at 0.5 alpha), flat Material 3 elevation.
  - Minimum touch target `48x48dp` on all action buttons, chips, and list rows.
- **Universal State Pattern:** Every data screen renders dedicated widgets for:
  - **Loading:** Shimmer/skeleton placeholder matching card geometry.
  - **Empty:** Centered tinted icon container, concise title, 1-line explanation, and primary CTA button.
  - **Error:** Tinted error card with readable message and `Retry` button.
- **Reusable Shared Components (`lib/presentation/widgets/`):**
  - `MoneyText` — renders integer paisa using live `numberGrouping` + live `privacyMode` masking, tabular figures, optional sign (`+`/`-`), and semantic coloring.
  - `StatusBadge` — pill badge for `LoanStatus`, `BudgetStatus`, and Card Utilization status.
  - `MonthSelectorBar` — `< November 2026 >` pill bar with tap-to-jump-to-today.
  - `EmptyStateView` / `ErrorStateView` / `SkeletonCard` / `SectionHeader`.
  - `CategoryIconPicker` / `CategoryBadge` — maps category icon keys + hex colors to consistent tinted circular avatars across Activity, Budget, Quick Add, and Reports.
  - `AppLockGate` — lifecycle-aware overlay protecting the app with biometrics (`local_auth`) or 4-digit PIN when enabled.

### Screen Information Architecture
```
AppLockGate (when enabled) ──► Auth Gate (/auth) ──► Main Shell (StatefulShellRoute + Center Quick Add FAB)
  ├── Tab 0: Home (/home)
  │     • AppBar: Title + Privacy Eye Toggle (hide/show balances) + Sync status icon
  │     • Hero Net Position gradient card + "Safe to Spend" highlighted pill + Assets vs Liabilities sub-row
  │     • 2x2 KPI Grid (Cash & Bank, Credit Card Owed, EMI Outstanding, Savings)
  │     • Quick Actions Row (Expense, Income, Transfer, Pay EMI)
  │     • This Month Cash Flow Strip (Income / Expense / Net + Savings Rate pill)
  │     • Action Required Strip: Upcoming EMIs + Due Recurring Bills/Salary + Credit Card Bill Due (1-tap "Log / Pay")
  │     • Accounts Strip (horizontal scrollable balance & card utilization pills → /accounts)
  │     • Budget Watch Alert (shown when any category >= 80%)
  │     • Recent Activity (last 5 txns → Activity tab)
  ├── Tab 1: Activity (/transactions)
  │     • Month switcher + Search bar + Multi-facet Filter chips (Type, Account, Category)
  │     • Filtered totals mini-bar (In / Out / Net)
  │     • Sticky date-grouped list with daily net header & custom category icon badges
  │     • Tap → Transaction Detail & Edit sheet; Swipe left → Delete (+ Undo); Swipe right → Duplicate
  ├── Tab 2: Plan (/plan)
  │     • Segmented TabBar: Loans | Savings | Budget (+ AppBar shortcut to Recurring Rules)
  │     • Loans: Total EMI card + Loan cards (progress, left, nextDue, badge, 1-tap Pay EMI, Add/Edit)
  │     • Savings: Total Saved card + Goal cards (progress ring, needed/mo, Deposit/Withdraw, Add/Edit)
  │     • Budget: Month selector + Overall health bar + Category progress rows + Add/Edit/Defaults
  └── Tab 3: More (/more)
        • Profile Card (avatar, name, email, Sign Out)
        • Finance: Accounts & Cards (/accounts), Recurring Bills & Salary (/recurring), Categories (/categories), Reports & Charts (/reports)
        • Sync & Data: Sync Status & Log (/sync), Backup & Export (.xlsx / PDF) (/backup)
        • Security & Preferences: App Lock & Privacy, Change Password (/change-password), Settings (/settings), Assumptions (/assumptions)
```

---

## 5. File Structure Map (All Phases)

### Phase 2 — Core Daily Finance, Tier 1 Data Foundation & UI System
- **Create:**
  - `supabase/migrations/20261128000003_tier1_categories_recurring_cards.sql` — adds `credit_limit`, `billing_day`, `due_day` to `public.accounts`; creates `public.categories` and `public.recurring_rules` with RLS + grants + indexes.
  - `lib/domain/calculators/amount_parser.dart` — strict BDT string → integer paisa parser.
  - `lib/domain/calculators/recurring_calculator.dart` — next due date calculation (clamped month-end via `LoanCalculator.addMonths`), due/overdue rule detection, 30-day upcoming bills sum for `safeToSpend`.
  - `lib/data/database/daos/categories_dao.dart` — CRUD, uniqueness check, default BDT category seeding, cascade rename across `Transactions`, `BudgetLines`, and `RecurringRules`.
  - `lib/data/database/daos/recurring_dao.dart` — CRUD, watch active, mark-posted/skip date advancement.
  - `lib/presentation/widgets/money_text.dart`
  - `lib/presentation/widgets/status_badge.dart`
  - `lib/presentation/widgets/month_selector_bar.dart`
  - `lib/presentation/widgets/state_views.dart`
  - `lib/presentation/widgets/category_badge.dart` — icon registry + color helper for custom categories.
  - `lib/presentation/screens/transactions/transaction_detail_sheet.dart`
  - `lib/presentation/screens/accounts/accounts_screen.dart`
  - `lib/presentation/screens/accounts/account_form_sheet.dart`
  - `lib/presentation/screens/accounts/account_ledger_screen.dart`
- **Modify:**
  - `lib/data/database/tables.dart` — add nullable `creditLimit`, `billingDay`, `dueDay` on `Accounts`; add `Categories` and `RecurringRules` tables.
  - `lib/data/database/database.dart` — bump `schemaVersion => 2`, implement safe incremental `onUpgrade` (v1 → v2), register `CategoriesDao` & `RecurringDao`, include new tables in `clearAllUserData()`.
  - `lib/data/seed/seed_data.dart` & `seed_data_builder.dart` — seed default 20 BDT categories with icons & colors when empty.
  - `lib/domain/entities/entities.dart` — extend `AccountView` (`creditLimit`, `billingDay`, `dueDay`); add `CategoryView`, `RecurringRuleView`, `RecurringFrequency`.
  - `lib/domain/calculators/account_calculator.dart` — add `creditUtilization(AccountView, Iterable<TxnView>)`, `availableCredit(...)`, `nextCardDueDate(AccountView, DateTime today)`.
  - `lib/domain/calculators/dashboard_calculator.dart` — add `safeToSpend(...)` and `upcomingDues30d(...)`.
  - `lib/main.dart`, `lib/app/theme.dart`, `lib/app/router.dart`, `lib/presentation/providers.dart`.
  - `lib/presentation/screens/quick_add/quick_add_sheet.dart`, `home_screen.dart`, `transactions_screen.dart`, `more_screen.dart`.

### Phase 3 — Plan Hub, Recurring & Categories Managers, Visual Reports
- **Create:**
  - `lib/presentation/screens/plan/loans_tab.dart`, `loan_form_sheet.dart`, `loan_detail_sheet.dart`
  - `lib/presentation/screens/plan/savings_tab.dart`, `savings_form_sheet.dart`, `savings_detail_sheet.dart`
  - `lib/presentation/screens/plan/budget_tab.dart`, `budget_form_sheet.dart`
  - `lib/presentation/screens/plan/recurring_screen.dart`, `recurring_form_sheet.dart`
  - `lib/presentation/screens/more/categories_screen.dart`, `category_form_sheet.dart`
  - `lib/domain/calculators/report_calculator.dart`
  - `lib/presentation/screens/reports/reports_screen.dart`, `widgets/cash_flow_bar_chart.dart`, `widgets/expense_donut_chart.dart`, `widgets/net_worth_line_chart.dart`
- **Modify:**
  - `lib/data/database/daos/loans_dao.dart`, `savings_dao.dart`, `budget_dao.dart`.
  - `lib/presentation/screens/plan/plan_screen.dart`, `lib/app/router.dart`, `lib/presentation/screens/more/more_screen.dart`.

### Phase 4 — Resilient Sync, Outbox, Settings, Assumptions & Biometric/PIN App Lock
- **Create:**
  - `lib/data/database/daos/sync_dao.dart`
  - `lib/data/supabase/sync_scheduler.dart`
  - `lib/data/security/app_lock_service.dart` (`local_auth` + hashed 4-digit PIN in `flutter_secure_storage`)
  - `lib/presentation/widgets/app_lock_gate.dart`
  - `lib/presentation/screens/more/sync_status_screen.dart`
  - `lib/presentation/screens/more/settings_screen.dart`
  - `lib/presentation/screens/more/assumptions_screen.dart`
- **Modify:**
  - `pubspec.yaml` (add `local_auth: ^2.3.0`).
  - `lib/data/database/database.dart`, all DAOs (enqueue `SyncOutbox`), `lib/data/supabase/supabase_sync_service.dart` (sync `categories`, `recurring_rules`, `accounts` card columns, `user_settings` + clear outbox).
  - `lib/main.dart` (wrap shell with `AppLockGate`), `lib/presentation/providers.dart`, `lib/app/router.dart`, `lib/presentation/screens/more/more_screen.dart`.

### Phase 5 — Excel/PDF Export, EMI & Card Reminders, Bangla L10n & Polish
- **Create:**
  - `lib/data/export/excel_backup_service.dart` (8 sheets: Transactions, Accounts incl. card fields, Loans, SavingsGoals, BudgetLines, Categories, RecurringRules, Settings)
  - `lib/data/export/pdf_report_service.dart`
  - `lib/data/notifications/reminder_notification_service.dart` (EMI reminders + Credit Card bill due reminders)
  - `lib/presentation/screens/more/backup_export_screen.dart`
  - `lib/l10n/app_bn.arb`
- **Modify:**
  - `lib/l10n/app_en.arb`, `l10n.yaml`, `lib/main.dart`, `README.md`, `test/`.

---

## 6. Phase-by-Phase Bite-Sized Implementation Tasks

---

### PHASE 2: Core Daily Finance, Tier 1 Data Foundation & UI System

#### Task 2.1: Amount Parser & Shared UI Design System Primitives (with Privacy Mode Support)
**Files:**
- Create: `lib/domain/calculators/amount_parser.dart`
- Create: `lib/presentation/widgets/money_text.dart`
- Create: `lib/presentation/widgets/status_badge.dart`
- Create: `lib/presentation/widgets/month_selector_bar.dart`
- Create: `lib/presentation/widgets/state_views.dart`
- Create: `lib/presentation/widgets/category_badge.dart`
- Modify: `lib/app/theme.dart`
- Test: `test/domain/amount_parser_test.dart`, `test/widget/shared_widgets_test.dart`

**Interfaces:**
- Produces:
  - `AmountParser.tryParsePaisa(String raw) -> int?` (parses `৳`, commas, spaces, up to 2 decimal places into exact integer paisa; rejects `<= 0` or invalid text).
  - `MoneyText({required int paisa, bool showDecimals = false, bool showSign = false, bool colorizeBySign = false, bool respectPrivacy = true, TextStyle? style})` — watches `privacyModeProvider` + `numberGrouping`; renders `'৳ ••••••'` when privacy mode is active.
  - `StatusBadge.loan(LoanStatus)`, `StatusBadge.budget(BudgetStatus)`, `StatusBadge.utilization(double pct)`.
  - `MonthSelectorBar({required DateTime month, required ValueChanged<DateTime> onChanged, bool allowAllTime = false})`.
  - `CategoryBadge({required String iconKey, required int colorValue, double size = 40})` + `CategoryIconCatalog` (24+ curated Material icons & color palette).
  - `EmptyStateView`, `ErrorStateView`, `SkeletonCard`, `SectionHeader`.

- [ ] **Step 1: Write failing tests for `AmountParser` (Review Focus #3)**
  Assert: `'250' -> 25000`, `'1,250.50' -> 125050`, `'৳ 18,212' -> 1821200`, `'.75' -> 75`, `'10,00,000.05' -> 100000005`, `'' -> null`, `'-50' -> null`, `'abc' -> null`, `'12.345' -> 1235`.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/domain/amount_parser_test.dart` -> FAIL.
- [ ] **Step 3: Implement `AmountParser`, shared widgets, `CategoryBadge`, and theme polish (`AppGradients`, tabular figures, chip/tab/dialog themes)**
- [ ] **Step 4: Write widget tests in `test/widget/shared_widgets_test.dart`**
  Verify `MoneyText` formats `en_IN` vs `en_US`, masks to `'৳ ••••••'` when `privacyMode == true`, and `MonthSelectorBar` wraps Dec → Jan properly.
- [ ] **Step 5: Verify**
  Run: `flutter analyze && flutter test test/domain/amount_parser_test.dart test/widget/shared_widgets_test.dart` -> Expected: 0 issues, PASS.

---

#### Task 2.2: Drift Schema v2 (Safe Migration), Tier 1 Supabase Migration, DAOs, Calculators & Reactive Providers
**Files:**
- Create: `supabase/migrations/20261128000003_tier1_categories_recurring_cards.sql`
- Create: `lib/domain/calculators/recurring_calculator.dart`
- Create: `lib/data/database/daos/categories_dao.dart`
- Create: `lib/data/database/daos/recurring_dao.dart`
- Modify: `lib/data/database/tables.dart`, `lib/data/database/database.dart`, `lib/data/database/daos/settings_dao.dart`
- Modify: `lib/data/seed/seed_data.dart`, `lib/data/seed/seed_data_builder.dart`
- Modify: `lib/domain/entities/entities.dart`, `lib/domain/calculators/account_calculator.dart`, `lib/domain/calculators/dashboard_calculator.dart`
- Modify: `lib/presentation/providers.dart`, `lib/main.dart`
- Test: `test/domain/tier1_calculators_test.dart`, `test/data/schema_migration_and_daos_test.dart`

**Interfaces:**
- Produces:
  - Drift v2 `Accounts`: nullable `creditLimit` (`IntColumn`, paisa), `billingDay` (`IntColumn`, 1–31), `dueDay` (`IntColumn`, 1–31).
  - Drift v2 `Categories`: `id`, `updatedAt`, `deleted`, `name`, `kind` (`'expense' | 'income' | 'both'`), `iconKey`, `colorValue`, `sortOrder`, `isSystem`.
  - Drift v2 `RecurringRules`: `id`, `updatedAt`, `deleted`, `title`, `type` (`'expense' | 'income'`), `category`, `accountFrom`, `amount` (paisa), `frequency` (`'weekly' | 'monthly' | 'yearly'`), `dayOfMonth` (nullable 1–31), `nextDueDate`, `autoLog` (`BoolColumn`, default false), `notes`.
  - Supabase migration `20261128000003_tier1_categories_recurring_cards.sql`: alters `public.accounts` (`credit_limit bigint`, `billing_day integer`, `due_day integer`); creates `public.categories` and `public.recurring_rules` with `(user_id, id)` PK, `(user_id, updated_at desc)` indexes, RLS policies using `(select auth.uid()) = user_id`, and `grant select, insert, update, delete ... to authenticated`.
  - `AccountCalculator.creditUtilization(AccountView, Iterable<TxnView>) -> double?`, `availableCredit(...) -> int?`, `nextCardDueDate(AccountView, DateTime today) -> DateTime?`.
  - `RecurringCalculator.nextOccurrence(RecurringRuleView, DateTime from) -> DateTime` (clamps day 31 to month length), `dueRules(Iterable<RecurringRuleView>, DateTime today) -> List<RecurringRuleView>`, `upcomingBillsAmount(Iterable<RecurringRuleView>, DateTime today, {int windowDays = 30}) -> int`.
  - `DashboardCalculator.safeToSpend({required Iterable<AccountView> accounts, required Iterable<LoanView> loans, required Iterable<RecurringRuleView> recurringRules, required Iterable<TxnView> txns, required DateTime trackingStart, required DateTime today}) -> int` (`cashAndBank - totalCardOwed - emiDueWithin30d - recurringExpensesDueWithin30d`).
  - `appSettingsProvider`, `privacyModeProvider`, `selectedMonthProvider`, `categoryViewsProvider`, `recurringViewsProvider`, `dueRecurringProvider`, `accountBalancesProvider`, `monthlySummaryProvider`, `upcomingLoansProvider`, `budgetWatchProvider`.

- [ ] **Step 1: Write failing unit tests in `test/domain/tier1_calculators_test.dart`**
  Test: (1) `safeToSpend` with SeedData (`Cash ৳29,000 - Card ৳18,212 - Meghna ৳8,000 - bKash ৳4,920 = -৳2,132`) plus a ৳10,000 rent recurring bill within 30 days (`= -৳12,132`); (2) `creditUtilization` (`18,212 / 100,000 = 0.18212`, `availableCredit = 81,788`); (3) `RecurringCalculator.nextOccurrence` clamps day `31` from Jan 31 → Feb 28 (non-leap) and Feb 29 (leap).
- [ ] **Step 2: Write failing DAO/migration tests in `test/data/schema_migration_and_daos_test.dart` (Review Focus #1 & #4)**
  Test `CategoriesDao.renameWithCascade` updates `Transactions`, `BudgetLines`, and `RecurringRules` atomically; test `CategoriesDao.seedDefaultsIfEmpty` is idempotent.
- [ ] **Step 3: Run tests to verify failure**
  Run: `flutter test test/domain/tier1_calculators_test.dart test/data/schema_migration_and_daos_test.dart` -> FAIL.
- [ ] **Step 4: Implement Drift v2 tables + safe `onUpgrade` + DAOs + Supabase SQL migration + calculators + reactive providers + `main.dart` wiring**
  Run `dart run build_runner build --delete-conflicting-outputs`.
- [ ] **Step 5: Verify**
  Run: `flutter analyze && flutter test test/domain/tier1_calculators_test.dart test/data/schema_migration_and_daos_test.dart` -> Expected: 0 issues, PASS.

---

#### Task 2.3: Complete Quick Add & Edit Transaction Sheet
**Files:**
- Modify: `lib/presentation/screens/quick_add/quick_add_sheet.dart`
- Modify: `lib/app/router.dart` (`showQuickAdd` accepts optional `TxnView? editing`)
- Test: `test/widget/quick_add_widget_test.dart`

**Interfaces:**
- Consumes: `AmountParser`, `TxnValidator`, `accountViewsProvider`, `categoryViewsProvider`, `loanViewsProvider`, `savingsViewsProvider`, `TransactionsDao`.
- Produces:
  - `QuickAddSheet({QuickAddPrefill? initial, TxnView? editing})`
  - Supports all 6 `TransactionType`s: Expense, Income, Transfer, EMI (`debtPayment`), Savings (with Deposit / Withdrawal toggle).
  - Dynamic fields: Amount (with `+100`, `+500`, `+1,000`, `+5,000` quick chips), From Account picker, To Account picker (Transfer only), Category picker populated from live `categoryViewsProvider` filtered by kind (`expense`/`income`) with custom icons & colors, Linked Loan picker (EMI only, auto-fills `monthlyEmi` if amount empty), Linked Savings Goal picker (Savings only), Date picker, Description, collapsible Notes.
  - Inline `TxnValidator` error & warning banners.
  - Edit mode: pre-populates existing `TxnView`, updates by `id`, provides `"Delete"` icon action.

- [ ] **Step 1: Expand `test/widget/quick_add_widget_test.dart` with failing tests**
  Test: Expense with custom category, Transfer same-account error, EMI loan requirement, Savings Deposit vs Withdrawal toggle, Edit mode updating by `id`, and invalid amount error banner.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/widget/quick_add_widget_test.dart` -> FAIL.
- [ ] **Step 3: Refactor `QuickAddSheet` into `ConsumerStatefulWidget` and update `showQuickAdd`**
- [ ] **Step 4: Verify**
  Run: `flutter analyze && flutter test test/widget/quick_add_widget_test.dart` -> Expected: PASS.

---

#### Task 2.4: Executive Home Dashboard (with Safe to Spend, Privacy Toggle & Action Strip)
**Files:**
- Modify: `lib/presentation/screens/home/home_screen.dart`
- Test: `test/widget/home_screen_test.dart`, `test/golden/dashboard_golden_test.dart`

**Interfaces:**
- Consumes: `dashboardSnapshotProvider`, `monthlySummaryProvider`, `upcomingLoansProvider`, `dueRecurringProvider`, `accountBalancesProvider`, `budgetWatchProvider`, `txnViewsProvider`, `privacyModeProvider`, `syncControllerProvider`, `showQuickAdd`.
- Produces: Polished Dashboard (`ConsumerStatefulWidget` moving initial sync out of `build()`):
  1. **AppBar:** Title + **Privacy Mode Eye IconButton** (`visibility_outlined` / `visibility_off_outlined` persisting to `SettingsDao`) + Sync button.
  2. **Hero Net Position Card:** Navy-to-Teal gradient, Net Position (`MoneyText`), highlighted **"Safe to Spend"** pill (`MoneyText` + info tooltip explaining `Cash − Card Owed − 30d EMIs & Bills`), and Assets vs Liabilities sub-row.
  3. **2x2 KPI Grid:** Cash & Bank, Credit Card Owed, EMI Outstanding, Total Savings (tappable to Accounts / Plan).
  4. **Quick Actions Row:** 4 circular pills (`Expense`, `Income`, `Transfer`, `Pay EMI`).
  5. **This Month Cash Flow Card:** Income, Expenses, Debt Paid, Net Cash Flow, Savings Rate badge.
  6. **Action Required Strip:** Upcoming EMIs (1-tap `"Pay"`), Due Recurring Bills/Salary (1-tap `"Log"` or `"Skip"`), and Credit Card bills due within 7 days (1-tap `"Pay Card"`).
  7. **Accounts Horizontal Strip:** Scrollable cards per account (with mini credit utilization bar on credit cards) + `"See all"` → `/accounts`.
  8. **Budget Watch Alert (conditional):** Shown when any category ≥ 80%.
  9. **Recent Activity:** Last 5 transactions with custom `CategoryBadge` + `"See all"` → Activity tab.

- [ ] **Step 1: Write failing widget tests in `test/widget/home_screen_test.dart`**
  Seed in-memory DB with `SeedData`: verify Net Position `-৳99,972`, Safe to Spend `-৳2,132`, toggling the Privacy Eye masks all values to `৳ ••••••`, Upcoming EMI `"Pay"` opens prefilled Quick Add, and Due Recurring `"Log"` posts a transaction and advances `nextDueDate`.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/widget/home_screen_test.dart` -> FAIL.
- [ ] **Step 3: Implement upgraded `HomeScreen` + add Dashboard hero golden test in `test/golden/dashboard_golden_test.dart`**
- [ ] **Step 4: Verify**
  Run: `flutter analyze && flutter test test/widget/home_screen_test.dart test/golden/dashboard_golden_test.dart` -> Expected: PASS.

---

#### Task 2.5: Activity (Transactions) Screen — Search, Filter, Day Grouping & Swipe Actions
**Files:**
- Create: `lib/presentation/screens/transactions/transaction_detail_sheet.dart`
- Modify: `lib/presentation/screens/transactions/transactions_screen.dart`
- Modify: `lib/presentation/providers.dart` (`TransactionFilter` + `filteredTxnsProvider`)
- Test: `test/widget/transactions_screen_test.dart`

**Interfaces:**
- Produces:
  - `TransactionFilter({DateTime? month, String query, Set<TransactionType> types, String? accountName, String? category})`
  - `filteredTxnsProvider -> Provider<AsyncValue<List<TxnView>>>` (normalizes local/UTC date boundaries for month filtering).
  - `TransactionsScreen`: `MonthSelectorBar` (with `All time`), collapsible search bar, horizontal filter chips (Type, Account, Category, Clear), filtered summary strip (`In`, `Out`, `Net`), sticky day headers (`Today`, `Yesterday`, `22 Nov 2026` + daily net total), `CategoryBadge`, privacy-aware `MoneyText`, swipe-left soft-delete with `"Undo"` snackbar, swipe-right duplicate, tap → `TransactionDetailSheet` (Edit / Duplicate / Delete).

- [ ] **Step 1: Write failing tests in `test/widget/transactions_screen_test.dart` (Review Focus #5 month-boundary check)**
  Test grouping, search, multi-facet filtering, swipe-to-delete + Undo restore, and Nov 30 23:30 date boundary classification.
- [ ] **Step 2: Run test to verify failure**
  Run: `flutter test test/widget/transactions_screen_test.dart` -> FAIL.
- [ ] **Step 3: Implement `TransactionFilter`, `filteredTxnsProvider`, `TransactionDetailSheet`, and upgraded `TransactionsScreen`**
- [ ] **Step 4: Verify**
  Run: `flutter analyze && flutter test test/widget/transactions_screen_test.dart` -> Expected: PASS.

---

#### Task 2.6: Accounts Management, Credit Card Limits/Due Dates, Reconciliation & Cascade Rename
**Files:**
- Modify: `lib/data/database/daos/accounts_dao.dart`
- Create: `lib/presentation/screens/accounts/accounts_screen.dart`
- Create: `lib/presentation/screens/accounts/account_form_sheet.dart`
- Create: `lib/presentation/screens/accounts/account_ledger_screen.dart`
- Modify: `lib/app/router.dart`, `lib/presentation/screens/more/more_screen.dart`
- Test: `test/data/accounts_dao_test.dart`, `test/widget/accounts_screen_test.dart`

**Interfaces:**
- Produces:
  - `AccountsDao.existsByName(String name, {String? excludeId}) -> Future<bool>`
  - `AccountsDao.renameWithCascade(...)` — atomically updates `Accounts`, `Transactions.accountFrom`, `Transactions.accountTo`, and `RecurringRules.accountFrom` + bumps `updatedAt`.
  - `AccountsScreen` (`/accounts`): Total Assets vs Credit Card Owed header, grouped by `AccountType`. Credit Card cards display **Credit Utilization % progress bar** (`cardOwed / creditLimit`), **Available Credit**, **Statement & Due Day** pill (e.g., `"Due 15 Dec"`), and 1-tap **"Pay Bill"** (`Transfer` → card).
  - `AccountFormSheet`: Add / Edit / Archive account, duplicate name check, Credit Card specific section (`Amount Currently Owed` stored as negative paisa, optional `Credit Limit`, `Statement Day 1–31`, `Payment Due Day 1–31`).
  - `AccountLedgerScreen` (`/accounts/:id`): Summary + Balance Reconciliation dialog (enter actual balance → computes delta → adjusts opening balance or creates adjustment txn) + account transaction history.

- [ ] **Step 1: Write failing DAO tests in `test/data/accounts_dao_test.dart` (Review Focus #1 & #2)**
  Verify `renameWithCascade` updates `Transactions` (`accountFrom`/`accountTo`) and `RecurringRules` while preserving balance; verify case-insensitive duplicate rejection and persistence of `creditLimit`/`billingDay`/`dueDay`.
- [ ] **Step 2: Write failing widget tests in `test/widget/accounts_screen_test.dart`**
  Verify Credit Card utilization bar (`18%`), `"Pay Bill"` prefill, Add Account validation, and Reconciliation dialog.
- [ ] **Step 3: Run tests to verify failure**
  Run: `flutter test test/data/accounts_dao_test.dart test/widget/accounts_screen_test.dart` -> FAIL.
- [ ] **Step 4: Implement `AccountsDao` updates, `AccountsScreen`, `AccountFormSheet`, `AccountLedgerScreen`, and wire routes**
- [ ] **Step 5: Verify**
  Run: `flutter analyze && flutter test test/data/accounts_dao_test.dart test/widget/accounts_screen_test.dart` -> Expected: PASS.

---

### PHASE 3: Plan Hub, Recurring & Categories Managers, Visual Reports

#### Task 3.1: Plan Tab 1 — Loans & EMI Tracker
**Files:**
- Modify: `lib/data/database/daos/loans_dao.dart` (add `existsByName`, `renameWithCascade`)
- Create: `lib/presentation/screens/plan/loans_tab.dart`, `loan_form_sheet.dart`, `loan_detail_sheet.dart`
- Modify: `lib/presentation/screens/plan/plan_screen.dart`
- Test: `test/widget/loans_tab_test.dart`

**Interfaces:**
- Produces: `LoansDao.renameWithCascade` (updates `Transactions.linkedTo` where `type == 'debtPayment'`), `LoansTab` (Total EMI Outstanding summary, Loan cards with progress bar, `left` count, `nextDue`/`finalDue`, `StatusBadge.loan`, 1-tap **"Pay EMI"** button), `LoanDetailSheet` (payment history + Edit/Archive), `LoanFormSheet` (unique name validation).

- [ ] **Step 1: Write failing tests in `test/widget/loans_tab_test.dart` (Review Focus #1 & #2)**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/widget/loans_tab_test.dart` -> FAIL.
- [ ] **Step 3: Implement `LoansDao` cascade rename, `LoansTab`, `LoanFormSheet`, `LoanDetailSheet`, and wire into `PlanScreen`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/widget/loans_tab_test.dart` -> PASS.

---

#### Task 3.2: Plan Tab 2 — Savings Goals Tracker
**Files:**
- Modify: `lib/data/database/daos/savings_dao.dart` (add `existsByName`, `renameWithCascade`)
- Create: `lib/presentation/screens/plan/savings_tab.dart`, `savings_form_sheet.dart`, `savings_detail_sheet.dart`
- Modify: `lib/presentation/screens/plan/plan_screen.dart`
- Test: `test/widget/savings_tab_test.dart`

**Interfaces:**
- Produces: `SavingsDao.renameWithCascade` (updates `Transactions.linkedTo` for deposits/withdrawals), `SavingsTab` (Total Saved vs Target card, Goal cards with circular progress ring, `remaining`, `"Need ৳X/mo"` coaching pill, dual **"Deposit"** & **"Withdraw"** prefill buttons), `SavingsDetailSheet`, `SavingsFormSheet`.

- [ ] **Step 1: Write failing tests in `test/widget/savings_tab_test.dart` (Review Focus #1 & #2)**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/widget/savings_tab_test.dart` -> FAIL.
- [ ] **Step 3: Implement `SavingsDao` cascade rename, `SavingsTab`, `SavingsFormSheet`, `SavingsDetailSheet`, and wire into `PlanScreen`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/widget/savings_tab_test.dart` -> PASS.

---

#### Task 3.3: Plan Tab 3 — Monthly Budget Manager
**Files:**
- Modify: `lib/data/database/daos/budget_dao.dart` (add `existsByCategory`, `seedDefaultBudgets`)
- Create: `lib/presentation/screens/plan/budget_tab.dart`, `budget_form_sheet.dart`
- Modify: `lib/presentation/screens/plan/plan_screen.dart`
- Test: `test/widget/budget_tab_test.dart`

**Interfaces:**
- Produces: `BudgetTab` (`MonthSelectorBar`, Overall Budget Health Card, per-category progress rows with `CategoryBadge` & `StatusBadge.budget`, tap to inspect category transactions, `"Load Standard BDT Categories"` CTA when empty), `BudgetFormSheet` (category dropdown from live `categoryViewsProvider` + unique category check).

- [ ] **Step 1: Write failing tests in `test/widget/budget_tab_test.dart` (Review Focus #2)**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/widget/budget_tab_test.dart` -> FAIL.
- [ ] **Step 3: Implement `BudgetDao` helpers, `BudgetTab`, `BudgetFormSheet`, and wire into `PlanScreen`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/widget/budget_tab_test.dart` -> PASS.

---

#### Task 3.4: Recurring Bills & Salary Manager + Custom Categories Manager
**Files:**
- Create: `lib/presentation/screens/plan/recurring_screen.dart`
- Create: `lib/presentation/screens/plan/recurring_form_sheet.dart`
- Create: `lib/presentation/screens/more/categories_screen.dart`
- Create: `lib/presentation/screens/more/category_form_sheet.dart`
- Modify: `lib/app/router.dart`, `lib/presentation/screens/plan/plan_screen.dart`, `lib/presentation/screens/more/more_screen.dart`
- Test: `test/widget/recurring_and_categories_test.dart`

**Interfaces:**
- Produces:
  - `RecurringScreen` (`/recurring`): Grouped into `Due Now`, `Upcoming Income`, and `Upcoming Bills`; each rule card shows frequency badge (`Monthly • Day 1`), next due date, amount, account, and 1-tap **"Log Now"** (creates transaction + advances `nextDueDate` via `RecurringCalculator.nextOccurrence`) + **"Skip Cycle"** + Edit/Delete.
  - `RecurringFormSheet`: Title, Expense/Income toggle, Amount, Category (live `categoryViewsProvider`), Account, Frequency (`Weekly`/`Monthly`/`Yearly`), Next Due Date, optional Day-of-Month, Notes.
  - `CategoriesScreen` (`/categories`): Expense / Income segmented tabs showing all active categories with `CategoryBadge`, transaction count hint, Add / Edit / Archive.
  - `CategoryFormSheet`: Name (duplicate check per kind), Kind (`Expense`/`Income`), Icon grid picker (`CategoryIconCatalog`), Color swatch picker; editing name calls `CategoriesDao.renameWithCascade`.

- [ ] **Step 1: Write failing widget tests in `test/widget/recurring_and_categories_test.dart` (Review Focus #1, #2, #5)**
  Test: (1) Logging a monthly recurring bill inserts the transaction and advances `nextDueDate` (including day-31 Feb clamp); (2) Adding/renaming a custom category cascades into existing transactions and rejects duplicate names.
- [ ] **Step 2: Run test to verify failure** — `flutter test test/widget/recurring_and_categories_test.dart` -> FAIL.
- [ ] **Step 3: Implement `RecurringScreen`, `RecurringFormSheet`, `CategoriesScreen`, `CategoryFormSheet`, and wire routes**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/widget/recurring_and_categories_test.dart` -> PASS.

---

#### Task 3.5: Visual Reports & Analytics Screen (`fl_chart`)
**Files:**
- Create: `lib/domain/calculators/report_calculator.dart`
- Create: `lib/presentation/screens/reports/reports_screen.dart`
- Create: `lib/presentation/screens/reports/widgets/cash_flow_bar_chart.dart`
- Create: `lib/presentation/screens/reports/widgets/expense_donut_chart.dart`
- Create: `lib/presentation/screens/reports/widgets/net_worth_line_chart.dart`
- Modify: `lib/app/router.dart`, `lib/presentation/screens/more/more_screen.dart`
- Test: `test/domain/report_calculator_test.dart`, `test/widget/reports_screen_test.dart`

**Interfaces:**
- Produces: `ReportCalculator` (`monthlyTrend`, `categoryBreakdown`, `netWorthTrend`) and `ReportsScreen` (`/reports`) with `MonthSelectorBar`, `6M`/`12M` range toggle, Monthly Cash Flow Statement card, `CashFlowBarChart`, `ExpenseDonutChart` (colored by custom `CategoryBadge` colors), and `NetWorthLineChart`.

- [ ] **Step 1: Write failing unit & widget tests in `test/domain/report_calculator_test.dart` and `test/widget/reports_screen_test.dart`**
- [ ] **Step 2: Run tests to verify failure** — `flutter test test/domain/report_calculator_test.dart test/widget/reports_screen_test.dart` -> FAIL.
- [ ] **Step 3: Implement `ReportCalculator`, chart widgets, `ReportsScreen`, and wire `/reports`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/domain/report_calculator_test.dart test/widget/reports_screen_test.dart` -> PASS.

---

### PHASE 4: Resilient Sync, Outbox, Settings, Assumptions & App Lock

#### Task 4.1: `SyncDao` & Outbox Instrumentation Across All Synced Tables
**Files:**
- Create: `lib/data/database/daos/sync_dao.dart`
- Modify: `lib/data/database/database.dart`, `transactions_dao.dart`, `accounts_dao.dart`, `loans_dao.dart`, `savings_dao.dart`, `budget_dao.dart`, `categories_dao.dart`, `recurring_dao.dart`, `settings_dao.dart`
- Test: `test/data/sync_dao_test.dart`

**Interfaces:**
- Produces: `SyncDao` (`enqueue`, `watchPendingCount`, `clearOutbox`, `watchRecentLogs`, `pruneOldLogs`) wired into every local upsert/softDelete/cascadeRename.

- [ ] **Step 1: Write failing tests in `test/data/sync_dao_test.dart` (Review Focus #4)**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/data/sync_dao_test.dart` -> FAIL.
- [ ] **Step 3: Implement `SyncDao`, wire outbox calls across DAOs, regenerate Drift code via `build_runner`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/data/sync_dao_test.dart` -> PASS.

---

#### Task 4.2: Complete `SupabaseSyncService` (7 Tables + `user_settings` + Outbox) & `SyncScheduler`
**Files:**
- Create: `lib/data/supabase/sync_scheduler.dart`
- Modify: `lib/data/supabase/supabase_sync_service.dart`, `lib/presentation/providers.dart`
- Test: `test/data/sync_scheduler_test.dart`

**Interfaces:**
- Produces:
  - `SupabaseSyncService.syncNow()`: syncs all 7 data tables (`accounts` incl. `credit_limit`/`billing_day`/`due_day`, `transactions`, `loans`, `savings_goals`, `budget_lines`, `categories`, `recurring_rules`) + user-preference keys in `user_settings` (`trackingStartDate`, `firstMonthShown`, `currency`, `numberGrouping`, `emiReminderLeadDays`, `themeMode`, `localeCode`, `privacyMode`), clears `SyncOutbox` after successful push, prunes `SyncLogs` to 100.
  - `SyncScheduler`: 5-second debounce after local mutations + `connectivity_plus` reconnect flush when `pendingOutboxCount > 0` + respects `autoSyncEnabled`.

- [ ] **Step 1: Write failing tests in `test/data/sync_scheduler_test.dart` (Review Focus #4)**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/data/sync_scheduler_test.dart` -> FAIL.
- [ ] **Step 3: Update `SupabaseSyncService` and implement `SyncScheduler` + providers**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/data/sync_scheduler_test.dart` -> PASS.

---

#### Task 4.3: Biometric / PIN App Lock (`local_auth`), Sync Status, Settings & Assumptions Screens
**Files:**
- Modify: `pubspec.yaml` (add `local_auth: ^2.3.0`)
- Create: `lib/data/security/app_lock_service.dart`
- Create: `lib/presentation/widgets/app_lock_gate.dart`
- Create: `lib/presentation/screens/more/sync_status_screen.dart`
- Create: `lib/presentation/screens/more/settings_screen.dart`
- Create: `lib/presentation/screens/more/assumptions_screen.dart`
- Modify: `lib/main.dart`, `lib/app/router.dart`, `lib/data/supabase/auth_service.dart` (`updateDisplayName`), `lib/presentation/screens/more/more_screen.dart`
- Test: `test/data/app_lock_service_test.dart`, `test/widget/settings_and_sync_screens_test.dart`

**Interfaces:**
- Produces:
  - `AppLockService`: sets/verifies/clears salted SHA-256 4-digit PIN in `flutter_secure_storage`, queries `LocalAuthentication.canCheckBiometrics`, authenticates via biometrics with guaranteed PIN fallback (Review Focus #5).
  - `AppLockGate`: listens to `AppLifecycleState` (locks after 30s backgrounded or on cold start when enabled) and shows branded Navy/Teal unlock screen (biometric prompt + numeric PIN pad).
  - `SyncStatusScreen` (`/sync`): Connectivity banner, pending outbox badge, last synced time, auto-sync toggle, `"Sync Now"`, and scrollable `SyncLogs` history.
  - `SettingsScreen` (`/settings`): Theme Mode (`System`/`Light`/`Dark`), Language (`English`/`বাংলা`), Number Grouping (`en_IN`/`en_US` with live preview), Privacy Mode default, **App Lock (Biometric / PIN setup & toggle)**, Tracking Start Date, Reminder Lead Days (`0–14`), Edit Profile Name, and Data Tools.
  - `AssumptionsScreen` (`/assumptions`): Editable assumptions with direct edit shortcuts to Loans, Accounts, and Tracking Start Date.
  - `MoreScreen`: Organized into `Finance`, `Sync & Data`, `Security & Preferences` with zero `_todo` stubs left.

- [ ] **Step 1: Write failing tests in `test/data/app_lock_service_test.dart` and `test/widget/settings_and_sync_screens_test.dart` (Review Focus #5)**
  Test PIN hashing/verification, fallback when biometrics unavailable, lock gate unlocking on valid PIN, Settings live persistence, and zero TODOs in `MoreScreen`.
- [ ] **Step 2: Run tests to verify failure**
  Run: `flutter pub get && flutter test test/data/app_lock_service_test.dart test/widget/settings_and_sync_screens_test.dart` -> FAIL.
- [ ] **Step 3: Implement `AppLockService`, `AppLockGate`, `SyncStatusScreen`, `SettingsScreen`, `AssumptionsScreen`, and wire into `main.dart`, `router.dart`, and `MoreScreen`**
- [ ] **Step 4: Verify**
  Run: `flutter analyze && flutter test test/data/app_lock_service_test.dart test/widget/settings_and_sync_screens_test.dart` -> Expected: PASS.

---

### PHASE 5: Excel/PDF Export, EMI & Card Reminders, Bangla L10n & Polish

#### Task 5.1: Excel (`.xlsx`) Portable Backup & Conflict-Safe Import
**Files:**
- Create: `lib/data/export/excel_backup_service.dart`
- Create: `lib/presentation/screens/more/backup_export_screen.dart`
- Modify: `lib/app/router.dart`, `lib/presentation/screens/more/more_screen.dart`
- Test: `test/data/excel_backup_service_test.dart`

**Interfaces:**
- Produces: `ExcelBackupService` (`exportWorkbookBytes`, `parseWorkbook` returning `ExcelImportPreview` with non-fatal row errors, `importWorkbook` merging via `SyncMerger` across all 8 sheets: `Transactions`, `Accounts`, `Loans`, `SavingsGoals`, `BudgetLines`, `Categories`, `RecurringRules`, `Settings`) + `BackupExportScreen` (`/backup`).

- [ ] **Step 1: Write failing tests in `test/data/excel_backup_service_test.dart` (Review Focus #5)**
  Verify round-trip exact paisa & card fields, LWW preservation, tombstone preservation, and malformed row reporting without DB corruption.
- [ ] **Step 2: Run test to verify failure** — `flutter test test/data/excel_backup_service_test.dart` -> FAIL.
- [ ] **Step 3: Implement `ExcelBackupService`, `BackupExportScreen`, and wire `/backup`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/data/excel_backup_service_test.dart` -> PASS.

---

#### Task 5.2: Branded Monthly PDF Report Export & Sharing
**Files:**
- Create: `lib/data/export/pdf_report_service.dart`
- Modify: `lib/presentation/screens/reports/reports_screen.dart`, `lib/presentation/screens/more/backup_export_screen.dart`
- Test: `test/data/pdf_report_service_test.dart`

**Interfaces:**
- Produces: `PdfReportService.buildMonthlyReportPdf(...) -> Future<Uint8List>` generating an A4 branded statement (Net Position, Safe to Spend, Monthly Cash Flow, Category Breakdown, Loans & Credit Card Utilization, Budget Performance) + `Printing.sharePdf` / `Printing.layoutPdf` integration.

- [ ] **Step 1: Write failing test in `test/data/pdf_report_service_test.dart`**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/data/pdf_report_service_test.dart` -> FAIL.
- [ ] **Step 3: Implement `PdfReportService` and wire PDF export buttons in `ReportsScreen` & `BackupExportScreen`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/data/pdf_report_service_test.dart` -> PASS.

---

#### Task 5.3: Local EMI & Credit Card Due Reminder Notifications
**Files:**
- Create: `lib/data/notifications/reminder_notification_service.dart`
- Modify: `lib/main.dart`, `lib/presentation/providers.dart`, `lib/presentation/screens/more/settings_screen.dart`
- Test: `test/data/reminder_notification_service_test.dart`

**Interfaces:**
- Produces:
  - `ReminderPlan.compute({required Iterable<LoanView> loans, required Iterable<AccountView> accounts, required Iterable<TxnView> txns, required DateTime trackingStart, required int leadDays, required DateTime now}) -> List<ScheduledReminder>` — computes upcoming EMI reminders (skipping cleared loans) AND Credit Card bill due reminders (for cards with `dueDay != null && cardOwed > 0`) at `dueDate - leadDays` 09:00 local time.
  - `ReminderNotificationService`: initializes `flutter_local_notifications` + `timezone`, requests Android 13+ permission, cancels stale notifications, schedules active plan, supports `"Send Test Notification"` from Settings.

- [ ] **Step 1: Write failing tests in `test/data/reminder_notification_service_test.dart`**
  Verify Meghna EMI scheduling, Credit Card bill reminder scheduling when `cardOwed > 0`, skipping when `cardOwed == 0` or loan cleared, and advancing after payment.
- [ ] **Step 2: Run test to verify failure** — `flutter test test/data/reminder_notification_service_test.dart` -> FAIL.
- [ ] **Step 3: Implement `ReminderPlan`, `ReminderNotificationService`, and wire into `main.dart`, `providers.dart`, and `SettingsScreen`**
- [ ] **Step 4: Verify** — `flutter analyze && flutter test test/data/reminder_notification_service_test.dart` -> PASS.

---

#### Task 5.4: Full Bangla (`bn`) & English (`en`) Localization + Final Polish & Verification
**Files:**
- Modify: `lib/l10n/app_en.arb`, `l10n.yaml`, `lib/main.dart`, `README.md`
- Create: `lib/l10n/app_bn.arb`
- Modify: presentation screens to use `AppLocalizations.of(context)`.
- Test: `test/widget/localization_test.dart` + full test suite.

- [ ] **Step 1: Write failing localization test in `test/widget/localization_test.dart`**
- [ ] **Step 2: Run test to verify failure** — `flutter test test/widget/localization_test.dart` -> FAIL.
- [ ] **Step 3: Author `app_en.arb` & `app_bn.arb`, run `flutter gen-l10n`, wire `AppLocalizations` across screens, update `README.md`**
- [ ] **Step 4: Full Verification Gate**
  Run:
  ```bash
  flutter pub get
  flutter gen-l10n
  dart run build_runner build --delete-conflicting-outputs
  flutter analyze
  flutter test
  ```
  Expected: **0 analyzer issues**, **100% tests passing** across all unit, DAO, migration, widget, and golden suites.

---

## 7. Delivery Sequence & Parallelism Map

- **Wave 1 (Phase 2 Foundation):** Task `2.1` + Task `2.2` (schema v2, Tier 1 Supabase migration, shared UI primitives, reactive providers).
- **Wave 2 (Phase 2 Core Screens — parallelizable):** Task `2.3` (Quick Add), Task `2.4` (Home Dashboard + Safe to Spend + Privacy Toggle), Task `2.5` (Activity), Task `2.6` (Accounts + Credit Card Limits/Due Dates).
- **Wave 3 (Phase 3 Plan & Reports — parallelizable):** Task `3.1` (Loans), Task `3.2` (Savings), Task `3.3` (Budget), Task `3.4` (Recurring & Custom Categories), Task `3.5` (Reports & Charts).
- **Wave 4 (Phase 4 Sync, Settings & Security):** Task `4.1` (`SyncDao` + outbox) → Task `4.2` (`SupabaseSyncService` + `SyncScheduler`) + Task `4.3` (`AppLockService`/Gate + Sync Status + Settings + Assumptions).
- **Wave 5 (Phase 5 Export, Notifications & L10n — parallelizable):** Task `5.1` (Excel `.xlsx`), Task `5.2` (PDF), Task `5.3` (EMI + Card Reminders), Task `5.4` (Bangla L10n + final verification gate).
