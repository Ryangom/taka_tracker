# Taka Tracker — Comprehensive Application Report & Architecture Reference

> **Package:** `taka_tracker` | **Version:** `0.1.0+1` | **Android Application ID:** `com.takatracker.app`  
> **Primary Currency:** Bangladeshi Taka (`BDT ৳`, stored internally as exact integer paisa) | **Target Stack:** Flutter (Dart 3), Drift SQLite, Riverpod, GoRouter, Supabase (Auth + Postgres RLS)

---

## Table of Contents

1. [Executive Overview](#1-executive-overview)
2. [Technology Stack & Platform Configuration](#2-technology-stack--platform-configuration)
3. [System Architecture, State Management & Design System](#3-system-architecture-state-management--design-system)
4. [Navigation Map & Complete Screen Inventory](#4-navigation-map--complete-screen-inventory)
5. [Data Layer: Local Drift SQLite & Remote Supabase Postgres](#5-data-layer-local-drift-sqlite--remote-supabase-postgres)
6. [Domain Model & Financial Calculation Engine](#6-domain-model--financial-calculation-engine)
7. [Complete Feature Catalog & End-to-End Workflows](#7-complete-feature-catalog--end-to-end-workflows)
8. [Shared UI Components & UX Engineering](#8-shared-ui-components--ux-engineering)
9. [Localization & Bangladesh-First Design](#9-localization--bangladesh-first-design)
10. [Quality Assurance & Testing Architecture](#10-quality-assurance--testing-architecture)
11. [Build, Setup & Deployment Guide](#11-build-setup--deployment-guide)
12. [Documented Financial Assumptions & Engineering Notes](#12-documented-financial-assumptions--engineering-notes)

---

## 1. Executive Overview

**Taka Tracker** is an offline-first personal finance manager built specifically for users in Bangladesh (`BDT ৳`). It combines fast daily expense/income/transfer logging with multi-account balance tracking (Cash, Bank, Mobile Financial Services such as bKash/Nagad, and Credit Cards), loan/EMI schedules, savings goals, monthly category budgets, a **Pabo / Dibo** (receivable/payable IOU) ledger, recurring bills & salary automation, interactive analytics charts, portable backups, and optional cloud synchronization.

### Core Capabilities at a Glance
- **Offline-First Source of Truth:** Every read and write operates against a local SQLite database (`taka_tracker.sqlite` via Drift). The app functions 100% offline in either authenticated offline-capable mode or explicit **Local-Only Mode** with zero network dependency.
- **Exact Integer Paisa Arithmetic:** All monetary amounts are stored, calculated, synced, and exported as 64-bit integer **paisa** (`1 BDT = 100 paisa`), eliminating IEEE-754 floating-point rounding drift.
- **Bidirectional Cloud Sync (Supabase Auth + Postgres RLS):** Signed-in users synchronize 8 core financial tables plus synced user preferences across devices using deterministic **Last-Write-Wins (LWW)** merges by UTC `updatedAt`, boolean tombstones (`deleted`), a local outbox (`sync_outbox`), connectivity-aware reconnect flushing, and strict per-user Postgres Row-Level Security (RLS).
- **Safe to Spend & Net Position Visibility:** Real-time dashboard metrics distinguish true **Net Position** (`Assets - Liabilities`) from **Safe to Spend** (liquid cash/bank/MFS plus card credit minus credit card owed, 30-day EMIs, and 30-day recurring bills, intentionally excluding earmarked savings).
- **Bangladesh-First Ergonomics:** Native South-Asian Lakh/Crore grouping (`en_IN`: `৳10,00,000`) alongside Western grouping (`en_US`), full English + বাংলা (`bn`) UI localization with optional Bengali numerals (`০–৯`), starter accounts (`Cash`, `Bank Account`, `bKash Wallet`), `Pabo / Dibo` IOU terminology, `Asia/Dhaka` reminder scheduling, and smart CSV auto-mapping for Bangladeshi bank, bKash, and Nagad statements.
- **Data Portability & Reporting:** Lossless 9-sheet `.xlsx` workbook export/restore, flexible RFC-4180 CSV statement import, and branded A4 Monthly PDF Financial Statements with native print preview and OS sharing.
- **Device Security & Privacy:** One-tap **Privacy Mode** (`৳ ••••••` masking across all monetary displays) and hardware-backed **App Lock** combining a salted SHA-256 4-digit PIN (`flutter_secure_storage`) with biometrics (`local_auth`) and a 30-second background re-lock grace period.

---

## 2. Technology Stack & Platform Configuration

### 2.1 Dependencies (`pubspec.yaml`)
- **SDK Constraints:** Dart `>=3.3.0 <4.0.0`, Flutter `>=3.19.0`.

| Category | Packages | Role in Taka Tracker |
|---|---|---|
| **UI & Localization** | `flutter`, `flutter_localizations`, `intl: ^0.20.2` | Material 3 UI, `en`/`bn` ARB localization (`flutter gen-l10n`), date/number formatting |
| **State & Routing** | `flutter_riverpod: ^3.1.0`, `riverpod_annotation: ^4.0.0`, `go_router: ^14.2.0` | Reactive providers/notifiers, `StatefulShellRoute.indexedStack` tab shell, auth redirect guard |
| **Local Database** | `drift: ^2.18.0`, `sqlite3_flutter_libs: ^0.5.24`, `path_provider: ^2.1.3`, `path: ^1.9.0` | Typed SQLite tables, 10 DAOs, schema migrations (`v1 → v3`), background isolate DB |
| **Cloud Backend & Network** | `supabase_flutter: ^2.8.4`, `dio: ^5.5.0`, `connectivity_plus: ^6.0.3` | Supabase Auth & PostgREST RLS sync, network-restoration reconnect flush |
| **Security & Auth** | `flutter_secure_storage: ^11.2.0`, `local_auth: ^2.3.0`, `crypto: ^3.0.5` | Secure PIN hash/salt storage, biometric authentication, SHA-256 hashing |
| **Charts, Export & Files** | `fl_chart: ^0.68.0`, `excel: ^4.0.6`, `pdf: ^3.11.0`, `printing: ^5.13.1`, `share_plus: ^13.3.1`, `file_picker: ^13.4.1` | Bar/Donut/Line charts, 9-sheet `.xlsx` backup/restore, A4 PDF statements, file picking & sharing |
| **Notifications & Time** | `flutter_local_notifications: ^17.2.2`, `timezone: ^0.9.4` | Scheduled payment/budget reminders pinned to `Asia/Dhaka` |
| **Utilities & Codegen** | `uuid: ^4.4.0`, `decimal: ^3.0.2`, `collection: ^1.18.0`, `freezed_annotation: ^3.1.0`, `json_annotation: ^4.9.0`, `build_runner`, `drift_dev`, `freezed`, `json_serializable`, `flutter_lints`, `custom_lint`, `riverpod_lint` | Deterministic UUID v5 & UUID v4 generation, Drift DAO & code generation, lint rules |

### 2.2 Android Configuration (`android/app/build.gradle` & `AndroidManifest.xml`)
- **Namespace & Package:** `com.takatracker.app`, Java 17 / Kotlin JVM 17 target, `coreLibraryDesugaringEnabled true` with `com.android.tools:desugar_jdk_libs:2.1.4` (required by `flutter_local_notifications`).
- **Build & Signing:** Release builds enable `minifyEnabled true` and `shrinkResources true` with ProGuard rules (`proguard-rules.pro`). Uses `android/key.properties` for release signing when present, falling back to debug signing otherwise.
- **Versioned APK Post-Build Hook:** `afterEvaluate` automatically copies debug/release outputs to `build/app/outputs/flutter-apk/taka_tracker-v<versionName>+<versionCode>-<variant>.apk`.
- **Android Manifest Permissions & Receivers:**
  - Network: `INTERNET`, `ACCESS_NETWORK_STATE`.
  - Notifications & Alarms: `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`.
  - Background Receiver: `com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver` (`android:exported="false"`).
- **Supabase Compile-Time Configuration (`lib/app/supabase_config.dart`):**
  - Reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` via `String.fromEnvironment(...)` with project default fallbacks.
  - *(Note: `lib/app/secrets.example.dart` remains as a legacy Azure/OneDrive AppFolder template and is unused by the active Supabase sync implementation.)*

---

## 3. System Architecture, State Management & Design System

### 3.1 Project Structure
```text
lib/
  main.dart                   # App bootstrap, Supabase init, ProviderScope, AppLockGate
  app/
    router.dart               # GoRouter, auth/localOnly guard, 4-tab shell, 16 standalone routes
    theme.dart                # Material 3 light/dark themes, AppColors, AppGradients
    supabase_config.dart      # Compile-time SUPABASE_URL & SUPABASE_PUBLISHABLE_KEY
    secrets.example.dart      # Legacy Azure/OneDrive template (unused at runtime)
  data/
    database/
      database.dart           # AppDatabase (schemaVersion 3, migrations v1->v3, clearAllUserData)
      tables.dart             # 11 Drift tables (8 domain, settings, sync_outbox, sync_logs)
      daos/                   # 10 DAOs with reactive watch streams & sync outbox hooks
    export/
      csv_import_service.dart # RFC-4180 CSV parser, BD bank/bKash auto-mapping, transaction import
      excel_backup_service.dart # 9-sheet .xlsx export, preview validation, LWW merge restore
      pdf_report_service.dart # Branded A4 Monthly PDF Statement generator + print/share
    notifications/
      reminder_notification_service.dart # ReminderPlan (5 kinds) + Asia/Dhaka zonedSchedule
    onesync/
      sync_merger.dart        # Pure LWW conflict-count & tombstone-preserving merge engine
    security/
      app_lock_service.dart   # 4-digit salted SHA-256 PIN + local_auth biometrics
    seed/
      default_categories.dart # 20 canonical system categories (5 income, 13 expense, 2 both)
      seed_data.dart          # StarterAccountIds (UUID v5), blank ৳0 accounts, default settings
      seed_data_builder.dart  # SeedData fixture & 11 standard BDT monthly budget lines
    supabase/
      auth_service.dart       # Sign up/in/out, password reset/change, profile display name
      supabase_sync_service.dart # Bidirectional paginated pull, LWW merge, batched push, logs
      sync_scheduler.dart     # Connectivity reconnect flush & 5-second debounced sync timer
  domain/
    entities/entities.dart    # 5 enums, signedAmountForType, 9 immutable entity views
    calculators/              # 12 pure calculators (Account, Dashboard, Loan, Savings, Budget, IOU, etc.)
  l10n/
    app_en.arb, app_bn.arb    # 344 localization keys each (100% parity) + generated classes
  presentation/
    providers.dart            # Riverpod providers linking Drift -> Domain -> UI & SyncController
    screens/                  # 28 screens & modal bottom sheets across 14 feature folders
    widgets/                  # Shared MoneyText, StatusBadge, AppLockGate, ScaffoldWithNav, etc.
supabase/
  migrations/                 # 5 chronological SQL migrations (schema, grants, auth trigger, RLS)
test/
  domain/ data/ widget/ golden/ # 40 test files, 230 test cases + 1 golden image
```

### 3.2 High-Level Architecture Diagram

```mermaid
flowchart TD
  UI["Presentation Layer (Screens, Sheets & Shared Widgets)"] -->|"watch / read"| Providers["Riverpod Providers (providers.dart & SyncController)"]
  Providers -->|"pure calculations"| Domain["Domain Layer (entities.dart & 12 Pure Calculators)"]
  Providers -->|"reactive streams & writes"| DAOs["10 Drift DAOs (lib/data/database/daos/)"]
  DAOs -->|"SQLite queries & transactions"| LocalDB["Local Drift SQLite (taka_tracker.sqlite)"]
  DAOs -->|"enqueue mutations"| Outbox["SyncOutbox & SyncLogs Tables"]
  Providers -->|"orchestrates"| Services["Data Services (Sync, Auth, Lock, Reminders, Export)"]
  Services -->|"LWW merge & outbox diff"| LocalDB
  Services -->|"HTTPS + JWT (RLS enforced)"| Supabase["Supabase Backend (Auth + Postgres RLS)"]
  Services -->|"zonedSchedule (Asia/Dhaka)"| OSNotif["OS Local Notifications"]
  Services -->|"SHA-256 PIN & Biometrics"| SecureStore["FlutterSecureStorage & local_auth"]
```

### 3.3 Startup Lifecycle (`lib/main.dart`)
1. Calls `WidgetsFlutterBinding.ensureInitialized()`.
2. Instantiates `ReminderNotificationService` and starts `initialize()` fire-and-forget (`unawaited`) so startup never blocks on notification plugin setup.
3. Initializes `Supabase.initialize(url: SupabaseConfig.url, publishableKey: SupabaseConfig.publishableKey)`.
4. Mounts `ProviderScope` overriding `reminderNotificationServiceProvider` with the initialized instance.
5. Inside `TakaTrackerApp.build`, listens to `scheduledRemindersProvider` and automatically calls `ReminderNotificationService.syncReminders(list)` whenever any underlying loan, account, transaction, recurring rule, IOU, budget, or setting changes.
6. Configures `MaterialApp.router` with `themeMode`, `lightTheme()`, `darkTheme()`, `Locale(localeCode)`, `AppLocalizations` delegates, `routerProvider`, and wraps the entire widget tree in `AppLockGate` via `builder`.

### 3.4 Key Riverpod Providers (`lib/presentation/providers.dart`)
- **Settings & Preferences:** `settingsMapProvider` (`StreamProvider<Map<String, String>>`), `themeModeProvider`, `localeCodeProvider`, `banglaDigitsProvider`, `numberGroupingProvider`, `localOnlyModeProvider`, `onboardingCompletedProvider`, `autoSyncEnabledProvider`, `appLockEnabledProvider`, `privacyModeNotifierProvider` / `privacyModeProvider`, `mainBankAccountIdProvider` / `mainBankAccountProvider`, `appSettingsProvider`.
- **Auth & Sync:** `supabaseClientProvider`, `authServiceProvider`, `authStateProvider`, `currentUserProvider`, `pendingOutboxCountProvider`, `syncLogsProvider`, `supabaseSyncServiceProvider`, `syncSchedulerProvider`, `syncControllerProvider`.
- **Core Entity Streams:** `txnViewsProvider`, `accountViewsProvider` (active non-archived, sorted canonically), `allAccountViewsProvider` (active + archived for net worth), `loanViewsProvider`, `savingsViewsProvider`, `budgetViewsProvider`, `categoryViewsProvider`, `recurringViewsProvider`, `iouViewsProvider`.
- **Computed Financial State:** `selectedMonthProvider`, `transactionFilterProvider`, `filteredTxnsProvider`, `accountBalancesProvider`, `upcomingLoansProvider`, `budgetWatchProvider`, `monthlySummaryProvider`, `dueRecurringProvider`, `safeToSpendProvider`, `iouSummaryProvider`, `dashboardSnapshotProvider`, `scheduledRemindersProvider`.

### 3.5 Material 3 Design System & Responsive Shell
- **Color Palette (`AppColors` in `lib/app/theme.dart`):**
  - Primary Navy `#12263F`, Secondary Teal `#0F8B8D`, Mint `#E6F4F1`, Light Grey `#F4F6F8`.
  - Semantic Transaction Colors: Income Green `#1E8E5A`, Expense Red `#C0392B`, Debt Amber `#D98E04`, Savings Teal `#0F8B8D`.
  - Dark Surface: Scaffold `#0A1320`, Card `#15263B`, Primary `#3D6E9E`.
  - Hero Gradients: `AppGradients.hero` (`#12263F → #0F8B8D`) and `AppGradients.heroDark` (`#15263B → #1E344D`).
- **Component Tokens:** Material 3 with `Roboto` font, `InkSparkle` splash, 0-elevation cards with `14px` rounded corners and subtle `outlineVariant` borders, filled borderless inputs (`12px` radius), pill chips (`999px` radius), and `20px` dialog corners.
- **Responsive Breakpoints (`AppBreakpoints` in `responsive_layout.dart`):**
  - `compact`: `< 360px` | `tablet`: `>= 640px` | `rail`: `>= 760px` | `desktop`: `>= 1040px`.
- **Adaptive Navigation (`ScaffoldWithNav`):**
  - **Phone (`< 760px`):** `BottomAppBar` with `CircularNotchedRectangle` (`notchMargin: 8`), 4 equal tabs flanking a `56px` center notch, and a center-docked circular `+` Quick Add FAB.
  - **Tablet (`760px–1039px`):** Compact `NavigationRail` (`labelType: all`) with `AppLogo` and standard Quick Add FAB in `leading`.
  - **Desktop (`>= 1040px`):** Extended `NavigationRail` (`extended: true`) with `AppLogo` and `FloatingActionButton.extended` ("Quick Add").
- **Back-Button Handling (`PopScope(canPop: false)`):**
  - Pressing Back on Activity, Plan, or Services switches cleanly to the **Home** branch (`goBranch(0)`).
  - Pressing Back on **Home** displays a floating `"Press back again to exit"` SnackBar; a second press within `2 seconds` (`exitConfirmWindow`) calls `SystemNavigator.pop()`.

---

## 4. Navigation Map & Complete Screen Inventory

### 4.1 Routing & Auth Guard (`lib/app/router.dart`)
`routerProvider` wraps `GoRouter` with an `_AuthRefreshListenable` bound to `authService.onAuthStateChange` and `localOnlyModeProvider`. Access is permitted when `authService.currentUser != null` **or** `localOnlyModeProvider == true`. Unauthenticated users without Local-Only mode are redirected to `/auth`; signed-in users visiting `/auth` are redirected to `/home`.

```mermaid
flowchart LR
  Launch["App Launch (Auth Guard)"] -->|"Unauthenticated and not Local-Only"| Auth["/auth (AuthScreen)"]
  Auth -->|"Local-Only or First Sign-Up"| Onboard["/onboarding (OnboardingScreen)"]
  Auth -->|"Signed In (Existing)"| Home["/home (HomeScreen)"]
  Onboard -->|"Finish or Skip Setup"| Home

  subgraph Shell ["StatefulShellRoute (4 Persistent Tabs + Global Quick Add FAB)"]
    Home
    Txns["/transactions (TransactionsScreen)"]
    Plan["/plan (PlanScreen: Loans, Savings, Budget, Pabo/Dibo)"]
    More["/more (MoreScreen / ServicesScreen)"]
  end

  QuickAdd["Global Modal: QuickAddSheet (6 Txn Types)"] -.->|"Opened via FAB or Quick Actions"| Shell

  Home -->|"/accounts & /accounts/:id"| Accounts["Accounts & AccountLedger"]
  Home -->|"/ious"| Ious["IousScreen"]
  Plan -->|"/recurring"| Recurring["RecurringScreen"]
  More -->|"/loans, /savings, /budget"| PlanRoutes["Standalone Plan Routes"]
  More -->|"/categories"| Categories["CategoriesScreen"]
  More -->|"/reports"| Reports["ReportsScreen"]
  More -->|"/sync, /backup, /settings, /assumptions, /change-password"| UtilityRoutes["Sync, Backup, Settings & Security"]
```

### 4.2 Complete Inventory of Screens & Modal Sheets (28 Total)

| Route / Entry | Class & File | Purpose & Key Actions |
|---|---|---|
| `/auth` | `AuthScreen` (`screens/auth/auth_screen.dart`) | Email/password Sign In & Create Account, Forgot Password dialog, Continue Offline (Local-Only) |
| `/onboarding` | `OnboardingScreen` (`screens/onboarding/onboarding_screen.dart`) | 3-step first-run wizard (Locale/Formatting, Starting BDT Accounts, Monthly Budget starter) or Skip Setup |
| `/home` (Tab 0) | `HomeScreen` (`screens/home/home_screen.dart`) | Net Position, Safe to Spend, KPI grid, Quick Actions, Monthly Cash Flow, Action Required (EMIs/Recurring), Accounts strip, Pabo/Dibo card, Budget Watch alert, Recent Activity |
| `/transactions` (Tab 1) | `TransactionsScreen` (`screens/transactions/transactions_screen.dart`) | Searchable, filterable, day-grouped Activity ledger; swipe-to-delete (Undo) & swipe-to-duplicate |
| Modal Sheet | `TransactionDetailSheet` (`screens/transactions/transaction_detail_sheet.dart`) | Inspect full transaction metadata, Edit, Duplicate, Delete |
| Modal Sheet (FAB) | `QuickAddSheet` (`screens/quick_add/quick_add_sheet.dart`) | Create/edit all 6 transaction types with `+৳` chips, smart account defaults, live validator warnings, Save & Add Another |
| `/plan` (Tab 2) | `PlanScreen` (`screens/plan/plan_screen.dart`) | 4-tab host embedding Loans, Savings, Budget, and Pabo/Dibo + `/recurring` shortcut & contextual `+` action |
| `/more` (Tab 3) | `MoreScreen` (`screens/more/more_screen.dart`) | Profile summary (Sign In/Out), live service search, Quick Actions bar, 3 categorized service grids |
| `/accounts` | `AccountsScreen` (`screens/accounts/accounts_screen.dart`) | Assets vs Card Owed summary, canonical grouped accounts, CC utilization & Pay Bill CTA, Archived accounts restore |
| Modal Sheet | `AccountFormSheet` (`screens/accounts/account_form_sheet.dart`) | Create/edit account, set Main Bank, CC limit/billing/due day, Include in Net Worth, cascade rename, safe Archive |
| `/accounts/:id` | `AccountLedgerScreen` (`screens/accounts/account_ledger_screen.dart`) | Per-account balance, transaction history, non-polluting Balance Reconciliation dialog, edit/restore |
| `/loans` & Plan Tab 0 | `LoansScreen` / `LoansTabBody` (`screens/loans/loans_screen.dart`) | Total EMI outstanding & monthly commitment, progress cards, 1-tap Mark Paid, `_LoanHistorySheet` |
| Modal Sheet | `LoanFormSheet` (`screens/loans/loan_form_sheet.dart`) | Create/edit loan & EMI schedule, cascade rename, soft-delete preserving payment history |
| `/savings` & Plan Tab 1 | `SavingsScreen` / `SavingsTabBody` (`screens/savings/savings_screen.dart`) | Savings goals progress, monthly pace needed & ETA, prefilled Deposit / Withdraw flows |
| Modal Sheet | `SavingsFormSheet` (`screens/savings/savings_form_sheet.dart`) | Create/edit savings goal, opening saved, target date, cascade rename, soft-delete |
| `/budget` & Plan Tab 2 | `BudgetScreen` / `BudgetTabBody` (`screens/budget/budget_screen.dart`) | Month selector, total budget/spent/remaining, category status bars, seed standard BDT budgets, drill-down to `/transactions` |
| Modal Sheet | `BudgetFormSheet` (`screens/budget/budget_form_sheet.dart`) | Create/edit per-category monthly limit, soft-delete |
| `/ious` & Plan Tab 3 | `IousScreen` / `IousTabBody` (`screens/ious/ious_screen.dart`) | Searchable Pabo/Dibo ledger, summary card, direction/status filters, overdue badges, 1-tap Mark Paid/Unpaid |
| Modal Sheet | `IouFormSheet` (`screens/ious/iou_form_sheet.dart`) | Create/edit Pabo or Dibo entry with contact quick-pick chips, `+৳` chips, due date, paid toggle & date |
| `/recurring` | `RecurringScreen` (`screens/recurring/recurring_screen.dart`) | Due Now & Upcoming recurring rules; manual Log (posts txn + advances due date) & Skip |
| Modal Sheet | `RecurringFormSheet` (`screens/recurring/recurring_form_sheet.dart`) | Create/edit weekly/monthly/yearly Expense or Income rule with `autoLog` switch |
| `/categories` | `CategoriesScreen` (`screens/categories/categories_screen.dart`) | Grouped Expense, Income & Both categories (system & custom) |
| Modal Sheet | `CategoryFormSheet` (`screens/categories/category_form_sheet.dart`) | Create/edit custom category (25 icons, 8 colors), cascade rename, guarded delete |
| `/reports` | `ReportsScreen` (`screens/reports/reports_screen.dart`) | 6M/12M Monthly Statement with MoM delta, CashFlowBarChart, ExpenseDonutChart (tap drill-down), NetWorthLineChart, PDF export |
| `/sync` | `SyncStatusScreen` (`screens/more/sync_status_screen.dart`) | Sync status banner, pending outbox badge, Sync Now, Auto-sync toggle, expandable Sync History logs |
| `/backup` | `BackupExportScreen` (`screens/more/backup_export_screen.dart`) | 9-sheet `.xlsx` export/local save/import preview, Bank/bKash CSV importer, local backup list, Monthly PDF generator |
| `/settings` | `SettingsScreen` (`screens/more/settings_screen.dart`) | Theme, Language, Number Grouping & Bangla Digits, Privacy Mode, App Lock PIN/Biometrics, Reminders, Main Bank, Profile Name, Cache Reset |
| `/assumptions` | `AssumptionsScreen` (`screens/more/assumptions_screen.dart`) | Interactive documentation of the 4 financial modeling assumptions with quick links |
| `/change-password` | `ChangePasswordScreen` (`screens/more/change_password_screen.dart`) | Re-auth password verification, 4-tier password strength meter, revoke other sessions |

---

## 5. Data Layer: Local Drift SQLite & Remote Supabase Postgres

### 5.1 Local Drift SQLite Database (`AppDatabase`)
- **Database File:** `<ApplicationDocumentsDirectory>/taka_tracker.sqlite` opened in a background isolate via `NativeDatabase.createInBackground` (with `applyWorkaroundToOpenSqlite3OnOldAndroidVersions()` on Android). Also provides `AppDatabase.forTesting(QueryExecutor)`.
- **Schema Version:** `3`. `PRAGMA foreign_keys = ON` is enabled on open, though relationships in `tables.dart` are logical (display names + dual-written UUID references `accountFromId`/`accountToId`, and `linkedTo` loan/goal names) rather than SQL `REFERENCES` constraints.
- **Sync & Tombstone Convention:** All 8 synced domain tables carry `updatedAt` (`DateTime`, non-null UTC) and `deleted` (`Bool`, default `false`) boolean tombstones (there is no `deletedAt` column). `Settings` carries a nullable `updatedAt` without a `deleted` column.
- **Migration History (`MigrationStrategy`):**
  - `onCreate`: Creates all 11 tables.
  - `v1 → v2`: Added `creditLimit`, `billingDay`, `dueDay` to `accounts`; created `categories` and `recurring_rules`.
  - `v2 → v3`: Added `isArchived` and `includeInNetWorth` to `accounts`; added `accountFromId`/`accountToId` to `transactions` and `accountFromId` to `recurring_rules`; added `updatedAt` to `settings`; created `ious`; ran a SQL backfill matching historical display names to `accounts.id` (preferring active, most recently updated accounts).
- **Helper Methods:** `clearAllUserData()` atomically deletes all rows from all 11 tables on sign-out or account switch; `recordSyncLog(...)` records sync outcomes to `sync_logs`.

### 5.2 Complete Drift Table Inventory (11 Tables)

| # | Table (`tables.dart`) | Primary Key | Sync / Tombstone Fields | Domain & Operational Columns |
|---|---|---|---|---|
| 1 | `Transactions` (`transactions`) | `id` (TEXT UUID v4) | `updatedAt`, `deleted` | `date`, `type`, `category`, `description`, `accountFrom`, `amount` (paisa > 0), `accountTo?`, `accountFromId?`, `accountToId?`, `linkedTo?`, `notes?` |
| 2 | `Accounts` (`accounts`) | `id` (TEXT) | `updatedAt`, `deleted` | `name`, `type`, `openingBalance` (paisa; card debt negative), `notes?`, `creditLimit?`, `billingDay?`, `dueDay?`, `isArchived` (false), `includeInNetWorth` (true) |
| 3 | `Categories` (`categories`) | `id` (TEXT) | `updatedAt`, `deleted` | `name`, `kind` (`expense`/`income`/`both`), `iconKey`, `colorValue` (ARGB int), `sortOrder`, `isSystem` |
| 4 | `RecurringRules` (`recurring_rules`) | `id` (TEXT) | `updatedAt`, `deleted` | `title`, `type` (`expense`/`income`), `category`, `accountFrom`, `accountFromId?`, `amount`, `frequency` (`weekly`/`monthly`/`yearly`), `dayOfMonth?`, `nextDueDate`, `autoLog`, `notes?` |
| 5 | `Loans` (`loans`) | `id` (TEXT) | `updatedAt`, `deleted` | `name`, `type` (`EMI`/`Loan`), `monthlyEmi`, `firstDueDate`, `installmentsRemainingAtStart`, `notes?` |
| 6 | `SavingsGoals` (`savings_goals`) | `id` (TEXT) | `updatedAt`, `deleted` | `name`, `target`, `openingSaved`, `targetDate`, `notes?` |
| 7 | `BudgetLines` (`budget_lines`) | `id` (TEXT) | `updatedAt`, `deleted` | `category`, `monthlyBudget` |
| 8 | `Ious` (`ious`) | `id` (TEXT) | `updatedAt`, `deleted` | `direction` (`pabo`/`dibo`), `personName`, `amount`, `givenDate`, `dueDate?`, `isPaid`, `paidDate?`, `notes?` |
| 9 | `Settings` (`settings`) | `key` (TEXT) | `updatedAt?` (no `deleted`) | `value` (TEXT) |
| 10 | `SyncOutbox` (`sync_outbox`) | `id` (Int autoInc) | Local-only queue | `queuedAt`, `entity`, `entityId` |
| 11 | `SyncLogs` (`sync_logs`) | `id` (Int autoInc) | Local-only audit log | `at`, `result` (`ok`/`conflict`/`error`), `rowsPushed`, `rowsPulled`, `conflicts`, `message?` |

### 5.3 Data Access Objects (10 DAOs)
Every DAO exposes typed `Future` queries, reactive `watch*` streams, soft-delete methods (`deleted = true`, bumping `updatedAt`), and automatic `syncDao.enqueue(...)` hooks:

1. **`TransactionsDao`:** Dual-writes `accountFromId`/`accountToId` by resolving display names via `AccountsDao.byName`; provides `watchActive()`, `activeInRange()`, `forAccount()` (matches by UUID **or** display name), `forLoan()`, `forSavingsGoal()`, and `allRows()` (including tombstones).
2. **`AccountsDao`:** Manages active (`!deleted && !archived`) vs non-deleted (`!deleted`) streams, `setArchived()`, duplicate name checks (`existsByName` also checking deleted accounts that still own active transactions), and atomic `renameWithCascade` / `updateAccountWithOptionalRename` (updating `transactions.accountFrom`, `transactions.accountTo`, `recurringRules.accountFrom` and enqueuing all modified rows).
3. **`CategoriesDao`:** `seedDefaultsIfEmpty()` inserts all 20 system categories in a single batch; `renameWithCascade` atomically updates `transactions.category`, `budgetLines.category`, `recurringRules.category`, and `categories.name`.
4. **`RecurringDao`:** `markPosted()` advances `nextDueDate` via `RecurringCalculator.nextOccurrence`; `processAutoLogDueRules()` automatically inserts transactions for overdue/due `autoLog` rules up to a safety cap of **12 cycles per rule**.
5. **`LoansDao`:** `existsByName()` duplicate check and `renameWithCascade()` atomically updating `transactions.linkedTo` (`debtPayment`) and enqueuing both loan and transaction rows.
6. **`SavingsDao`:** `existsByName()` duplicate check and `renameWithCascade()` atomically updating `transactions.linkedTo` (`savingsDeposit`/`savingsWithdrawal`).
7. **`BudgetDao`:** `existsByCategory()` uniqueness check and idempotent `seedDefaultBudgets()` inserting the 11 standard BDT budget lines.
8. **`IousDao`:** Normalizes UTC dates and `paidDate` state, provides `markPaid()` and `markUnpaid()`, and sorts `watchActive()` with unpaid entries first (`isPaid ASC, givenDate DESC`).
9. **`SettingsDao`:** Restricts cloud sync outbox queuing to the **11 `syncedSettingKeys`**: `trackingStartDate`, `firstMonthShown`, `currency`, `numberGrouping`, `emiReminderLeadDays`, `themeMode`, `localeCode`, `banglaDigits`, `privacyMode`, `autoSyncEnabled`, and `mainBankAccountId`. Device-local keys (`localOnlyMode`, `onboardingCompleted`, `appLockEnabled`, `syncUserId`, `schemaVersion`, `deviceId`, `lastSyncAt`, `remoteETag`) stay local-only. Includes `getMainBankAccountId()` / `setMainBankAccountId()`.
10. **`SyncDao`:** Manages `syncOutbox` (`enqueue`, `pendingCount`, `watchPendingCount`, `clearOutbox`) and `syncLogs` (`watchRecentLogs(limit: 50)`, `pruneOldLogs(keep: 100)`).

### 5.4 Seed Data & Default Categories (`lib/data/seed/`)
- **First-Run Seeding (`seedIfEmpty` in `seed_data.dart`):**
  - Seeds the 20 default system categories (`CategoriesDao.seedDefaultsIfEmpty()`).
  - If `accounts` is empty, creates 3 blank `৳0` starter accounts using deterministic **UUID v5** identifiers (`StarterAccountIds.cash`, `StarterAccountIds.bank`, `StarterAccountIds.bkash`) so separate offline devices converge on identical IDs without duplicates: `Cash` (`cash`), `Bank Account` (`bank`), and `bKash Wallet` (`mobileWallet`).
  - Sets `mainBankAccountId = StarterAccountIds.bank` and initializes 10 default settings (`trackingStartDate`, `firstMonthShown`, `currency: BDT`, `numberGrouping: en_IN`, `emiReminderLeadDays: 3`, `themeMode: system`, `schemaVersion: 3`, `deviceId`, `lastSyncAt`, `remoteETag`).
- **20 Default System Categories (`default_categories.dart`):**
  - **Income (5):** `Salary`, `Business`, `Freelance`, `Gift Received`, `Other Income`.
  - **Expense (13):** `Food & Groceries`, `Transport`, `Rent & Utilities`, `Mobile & Internet`, `Health`, `Education`, `Shopping`, `Entertainment`, `Family & Gifts`, `Bills & Fees`, `EMI / Loan`, `Credit Card Payment`, `Other`.
  - **Both (2):** `Savings`, `Transfer`.
- **11 Standard BDT Monthly Budget Lines (`SeedData.budgetLines()` in `seed_data_builder.dart`):**
  - `Food & Groceries` (`৳8,000`), `Transport` (`৳3,000`), `Rent & Utilities` (`৳5,000`), `Mobile & Internet` (`৳1,000`), `Health` (`৳1,500`), `Education` (`৳2,000`), `Shopping` (`৳2,000`), `Entertainment` (`৳1,500`), `Family & Gifts` (`৳2,000`), `Bills & Fees` (`৳1,000`), `Other` (`৳1,500`).

### 5.5 Remote Supabase Postgres Schema (`supabase/migrations/`)
5 chronological SQL migrations configure the cloud backend:
1. `20261128000000_initial_taka_tracker_schema.sql` — `private` schema, `handle_new_user()` trigger, initial 7 `public` tables, RLS policies, indexes.
2. `20261128000001_grant_authenticated_table_access.sql` — `select, insert, update, delete` grants to `authenticated`.
3. `20261128000002_grant_auth_admin_profile_trigger.sql` — `usage`/`execute` grants to `supabase_auth_admin` for `private.handle_new_user()`.
4. `20261128000003_tier1_categories_recurring_cards.sql` — Credit card fields on `accounts`; `categories` and `recurring_rules` tables + RLS + grants.
5. `20261129000004_phase3_accounts_and_ious.sql` — `is_archived`, `include_in_net_worth` & 4 `CHECK` constraints on `accounts`; `account_from_id`/`account_to_id` on `transactions` & `recurring_rules`; `ious` table + RLS + grants.

- **Profile Provisioning Trigger:** `on_auth_user_created` (`AFTER INSERT ON auth.users`) executes `SECURITY DEFINER` function `private.handle_new_user()` (`SET search_path = ''`) to insert `(id, full_name, email)` into `public.profiles`.
- **Row-Level Security (RLS):** Enabled on all **10 `public.*` tables** (`profiles`, `accounts`, `transactions`, `loans`, `savings_goals`, `budget_lines`, `user_settings`, `categories`, `recurring_rules`, `ious`). Every table has 4 policies (`select`, `insert`, `update`, `delete` for `authenticated`) using `(select auth.uid()) = user_id` (or `id` on `profiles`).
- **Local ↔ Remote Table Mapping:**
  - `Transactions` ↔ `public.transactions` | `Accounts` ↔ `public.accounts` | `Categories` ↔ `public.categories` | `RecurringRules` ↔ `public.recurring_rules` | `Loans` ↔ `public.loans` | `SavingsGoals` ↔ `public.savings_goals` | `BudgetLines` ↔ `public.budget_lines` | `Ious` ↔ `public.ious` | `Settings` (11 synced keys) ↔ `public.user_settings`.
  - Remote-only: `public.profiles`. Local-only: `sync_outbox`, `sync_logs`.
  - Remote Postgres enforces composite PKs `(user_id, id)` / `(user_id, key)`, `CHECK` constraints (positive amounts, valid enum strings, non-blank names, billing/due days `1..31`), and `(user_id, updated_at DESC)` / `(user_id, date DESC)` indexes.

---

## 6. Domain Model & Financial Calculation Engine

### 6.1 Monetary Convention & Formatting
- **Integer Paisa:** Every monetary field is an `int` in paisa (`100 paisa = ৳1`). Floating-point `double` values are strictly restricted to utilization/progress ratios and final string formatting.
- **`signedAmountForType(type, amount, {transferUnsigned = true})`:**
  - `income`, `savingsWithdrawal` → positive (`+`), signed & colorized green.
  - `expense`, `debtPayment`, `savingsDeposit` → negative (`-`), signed & colorized red/amber/teal.
  - `transfer` → unsigned (`transferUnsigned: true`) and neutral teal (`colorizeBySign: false`).
- **`MoneyFormat` (`lib/domain/calculators/money_format.dart`):**
  - Supports South-Asian (`en_IN`: `#,##,##0`) and Western (`en_US`: `#,##0`) grouping.
  - `taka(paisa)` renders up to 2 decimals (`৳1,23,456.5`, minus before `৳`), `takaWhole(paisa)` truncates to whole taka (`৳1,23,456`), `decimal(paisa)` outputs plain 2-decimal ASCII for inputs, and `toBanglaDigits()` converts `0–9` to `০–৯`.
- **`AmountParser` (`lib/domain/calculators/amount_parser.dart`):**
  - Strips `৳`, commas, and whitespace; accepts strict ASCII `^\d*\.?\d*$`; pads 1 decimal digit and rounds 3+ decimal digits **half-up** on the 3rd digit directly in integer paisa (`12.345 → 1235`).
  - `tryParsePaisa()` requires `> 0`; `tryParseSignedOrZeroPaisa()` permits `0` and negatives (for balance reconciliation).

### 6.2 Domain Enums & Immutable View Entities (`lib/domain/entities/entities.dart`)
- **Enums:**
  1. `TransactionType`: `income`, `expense`, `debtPayment`, `transfer`, `savingsDeposit`, `savingsWithdrawal`.
  2. `AccountType`: `cash`, `bank`, `mobileWallet`, `creditCard` (`isCreditCard`).
  3. `CategoryKind`: `expense`, `income`, `both` (`accepts(TransactionType)` validates expense/income compatibility).
  4. `RecurringFrequency`: `weekly`, `monthly`, `yearly`.
  5. `IouDirection`: `pabo` (owed to user / পাবো), `dibo` (user owes / দিবো).
- **Entities:** `TxnView`, `AccountView`, `CategoryView`, `RecurringRuleView`, `IouView`, `LoanView`, `SavingsGoalView`, `BudgetLineView`, `AppSettings`.

### 6.3 Exact Formulas & Business Rules (`lib/domain/calculators/`)

1. **`AccountCalculator` (`account_calculator.dart`):**
   - Matches transactions to accounts **UUID-first** (`accountFromId`/`accountToId`), falling back to display name (`accountFrom`/`accountTo`).
   - `moneyIn` = `income(from) + savingsWithdrawal(from) + transfer(to)`.
   - `moneyOut` = `expense(from) + debtPayment(from) + savingsDeposit(from) + transfer(from)`.
   - `currentBalance` = `openingBalance + moneyIn - moneyOut`.
   - Credit Cards: `cardOwed = max(0, -balance)`; `creditUtilization = cardOwed / creditLimit` (unclamped `double?`); `availableCredit = max(0, creditLimit - cardOwed)`.
   - `nextCardDueDate(account, today)`: clamps `dueDay` to month length; if candidate `< today_dayStart`, advances 1 month via `LoanCalculator.addMonths`.
   - `sortCanonical`: `0` Primary Bank → `1` Other Bank → `2` Cash → `3` Mobile Wallet → `4` Credit Card, tie-broken alphabetically then by `id`.
   - `defaultAccountFor(type, accounts)`: ignores archived accounts; defaults `income`/`debtPayment`/`savings*`/`transfer` to `Main Bank → first Bank → first non-CC`, and `expense` to `first Cash/MobileWallet → Main Bank → first Bank → first account` (never defaulting to a credit card if a non-CC account exists).
   - `computeAll(accounts, txns)`: single-pass $O(A + T)$ balance & credit-card summary map.

2. **`DashboardCalculator` (`dashboard_calculator.dart`):**
   - Respects `account.includeInNetWorth == true`:
     - `cashAndBank` = sum of `currentBalance` for non-credit-card accounts.
     - `totalCardPositiveCredit` = sum of `max(0, balance)` for overpaid/refunded credit cards.
     - `totalCardOwed` = sum of `cardOwed` for credit cards.
     - `totalEmiOutstanding` = sum of `loan.monthlyEmi * left` across loans.
     - `totalSavings` = sum of `SavingsCalculator.saved(goal, txns)` across goals.
   - **Net Position:**
     $$\text{Net Position} = \text{Cash \& Bank} + \text{Card Positive Credit} + \text{Total Savings} - \text{Card Owed} - \text{EMI Outstanding}$$
   - **Safe to Spend (30-day obligation window, excluding earmarked savings):**
     $$\text{Safe to Spend} = \text{Cash \& Bank} + \text{Card Positive Credit} - \text{Card Owed} - \text{EMIs Due}(\le 30\text{d}) - \text{Recurring Expense Bills}(\le 30\text{d})$$
     *(Both `emiDueWithin` and `recurringBillsDueWithin` include overdue items and count 1 installment/bill per active rule/loan within `today + 30 days`.)*

3. **`MonthlyCalculator` (`monthly_calculator.dart`):**
   - Operates on a month's transactions (**excludes `transfer`**):
     - `netCashFlow = income - expenses - debtPaid`
     - `savedNet = savingsDeposited - savingsWithdrawn`
     - `leftAfterSavings = netCashFlow - savedNet`
     - `savingsRatePerMille = income <= 0 ? 0 : (savedNet * 1000) ~/ income` (integer `‰`).

4. **`LoanCalculator` (`loan_calculator.dart`):**
   - Flat-installment model (1 `debtPayment` transaction with `linkedTo == loan.name` on or after `trackingStartDate` UTC day counts as 1 installment, clamped to `installmentsRemainingAtStart`).
   - `left = max(0, installmentsRemainingAtStart - paid)`; `outstanding = monthlyEmi * left`.
   - `nextDue = null` if cleared, else `addMonths(firstDueDate, paid)` (clamping end-of-month days, e.g., Jan 31 + 1m → Feb 28/29).
   - `LoanStatus` (UTC day comparison): `nextDue == null` → `Cleared`; `dueDay < todayDay` → `Overdue`; `0 <= days <= 7` → `Due soon`; `> 7 days` → `On track`.

5. **`SavingsCalculator` (`savings_calculator.dart`):**
   - `saved = openingSaved + sum(savingsDeposit where linkedTo == goal.name) - sum(savingsWithdrawal where linkedTo == goal.name)`.
   - `progress = clamp(saved / target, 0.0, 1.0)`; `remaining = max(0, target - saved)`.
   - `neededPerMonth = remaining == 0 ? 0 : ceil(remaining / max(1, monthsBetween(today, targetDate)))`.

6. **`BudgetCalculator` (`budget_calculator.dart`):**
   - `spentFor` sums `expense` transactions matching `line.category` in the selected month.
   - `BudgetStatus`: `spent == 0` → `none` (`-`); `pct > 1.0` → `over` (`Over`); `pct >= 0.80` → `watch` (`Watch`); otherwise `ok` (`OK`).

7. **`IouCalculator` (`iou_calculator.dart`):**
   - Binary settlement (`isPaid: true/false`).
   - `totalPabo` / `totalDibo` sum open (`!isPaid`) entries; `netPaboDibo = totalPabo - totalDibo`.
   - `overdue(ious, today)` returns open entries whose `dueDate` UTC day is strictly before today.
   - `personSummaries(ious)` aggregates open Pabo/Dibo and open/paid counts per case-insensitive trimmed `personName`, sorted by total open exposure descending.

8. **`RecurringCalculator` (`recurring_calculator.dart`):**
   - `nextOccurrence(rule, from)` advances `nextDueDate` by `+7 days` (weekly), `+1 month` (monthly), or `+12 months` (yearly) with `dayOfMonth` clamping until strictly after `from`.
   - `dueRules(rules, today)` returns rules due today or overdue; `upcomingBillsAmount(rules, today, windowDays: 30)` sums expense rules due within 30 days.

9. **`ReportCalculator` (`report_calculator.dart`):**
   - `monthlyTrend(txns, endMonth, {months: 6})` computes chronological `MonthlyTrendPoint` series.
   - `categoryBreakdown(monthTxns)` ranks expense categories descending with `share = amount / grandTotal`.
   - `netWorthTrend(...)` replays cumulative transactions `t.date < nextMonthStart` through `DashboardCalculator.netPosition` for each historical month.

10. **`TxnValidator` (`txn_validator.dart`):**
    - **Hard Errors (block save):** `amount <= 0`; unknown `accountFrom`; for `transfer`, missing/unknown/same-as-source `accountTo`; `accountTo` set on non-transfer; missing/unknown `linkedTo` loan on `debtPayment` or goal on `savings*`; `linkedTo` set on `expense`/`income`/`transfer`.
    - **Soft Warning (non-blocking amber banner):** Paying debt or saving from a `creditCard` account.

---

## 7. Complete Feature Catalog & End-to-End Workflows

### 7.1 Authentication, Offline Local-Only Mode & Onboarding Wizard

```mermaid
flowchart TD
  Start["App Open"] --> Guard{"Signed In OR localOnlyMode == 1?"}
  Guard -->|"No"| AuthPage["/auth (Sign In / Create Account / Local-Only)"]
  AuthPage -->|"Email + Password Sign In"| CheckOnboard{"Signed In"}
  AuthPage -->|"Create Account"| EmailCheck{"Session Issued?"}
  EmailCheck -->|"No (Email Confirm Required)"| InfoBanner["Show Confirmation Banner & Switch to Sign In"]
  EmailCheck -->|"Yes"| CheckOnboard
  AuthPage -->|"Forgot Password"| ResetDlg["Send Supabase Reset Link"]
  AuthPage -->|"Continue Offline"| SeedCats["Seed 20 Default Categories & Set localOnlyMode = 1"]
  SeedCats --> OnboardCheck{"onboardingCompleted == 1?"}
  OnboardCheck -->|"No"| Wizard["/onboarding (3-Step Setup Wizard)"]
  OnboardCheck -->|"Yes"| Home["/home (HomeScreen)"]
  Wizard -->|"Step 1: Locale & Grouping -> Step 2: BDT Accounts -> Step 3: Budget Starter"| FinishWiz["Persist Accounts/Settings + Set onboardingCompleted = 1"]
  FinishWiz --> Home
  CheckOnboard --> Home
  Guard -->|"Yes"| Home
```

- **Auth Workflow (`AuthScreen` + `AuthService`):**
  - *Sign Up:* Validates non-empty Full Name, Email, Password (`>= 6` chars), and matching Confirm Password. Calls `supabase.auth.signUp` with `data: {'full_name': trimmedName}`. Detects duplicate accounts when `session == null && identities.isEmpty`.
  - *Sign In:* Calls `signInWithPassword`; router automatically transitions to `/home` via `_AuthRefreshListenable`.
  - *Forgot Password:* Opens `_ForgotPasswordDialog` and calls `resetPasswordForEmail`.
  - *Continue Offline:* Seeds default categories, persists `localOnlyMode = '1'` (local-only setting), and enters `/onboarding` (first run) or `/home`.
- **3-Step Onboarding Wizard (`OnboardingScreen`):**
  - *Step 1 — Preferences:* Choose Display Language (`English` / `বাংলা`), Number Grouping (`South-Asian 10,00,000` vs `Western 1,000,000`), and Bangla Digits (`০–৯`) with a live formatted `৳10,00,000` preview.
  - *Step 2 — Starting Accounts (BDT):* Option to keep all balances at `৳0`, or set starting balances and custom names for **Cash**, **Main Bank Account** (marked primary via `mainBankAccountId`), and **Mobile Wallet** (default `bKash Wallet`). Validates non-duplicate names and numeric amounts.
  - *Step 3 — Monthly Budget Starter:* Toggle to pre-populate the 11 standard Bangladesh monthly budget lines (`SeedData.budgetLines()`). Pressing **Finish** persists accounts/settings/budgets, sets `onboardingCompleted = '1'`, and routes to `/home` (or **Skip Setup** calls `seedIfEmpty(db)` directly).

### 7.2 Home Dashboard (`HomeScreen` — `/home`)
- **Launch & Refresh Lifecycle:**
  1. On first frame, calls `db.recurringDao.processAutoLogDueRules()` (auto-posting due `autoLog` recurring rules and showing a SnackBar summary if any posted) and `syncController.ensureInitialSync(user.id)` when signed in.
  2. Pull-to-refresh or tapping the AppBar sync icon runs `syncNow()`.
  3. AppBar includes a one-tap **Privacy Mode** eye icon toggling `৳ ••••••` masking globally.
- **Dashboard Sections:**
  1. **Hero Card (`_HeroCard`):** Brand gradient showing **Net Position**, **Safe to Spend** pill (`bolt` icon), and **Assets** (`cashAndBank + totalSavings`) vs **Liabilities** (`cardOwed + emiOutstanding`).
  2. **KPI Grid (`_KpiGrid`):** 2-column (phone) / 4-column (tablet/desktop) cards with left accent borders: *Cash & Bank* (green), *Credit Card Owed* (red), *EMI Outstanding* (amber), and *Savings* (teal).
  3. **Quick Actions Row (`_QuickActionsRow`):** 4 circular shortcuts (*Expense*, *Income*, *Transfer*, *Pay EMI*) opening `QuickAddSheet` prefilled with `AccountCalculator.defaultAccountFor(...)`.
  4. **This Month Cash Flow (`_CashFlowCard`):** Income, Expenses, Debt Paid, Net Cash Flow, and `Saved X%` pill.
  5. **Action Required (`_ActionStrip`):** Up to 3 upcoming/overdue Loan EMIs (1-tap **Pay** → prefilled `QuickAddSheet`) and up to 3 due Recurring rules (1-tap **Log** → inserts transaction, calls `markPosted`, and syncs).
  6. **Accounts Strip (`_AccountsStrip`):** Horizontal scrollable account cards displaying balances, `Main` badge on primary bank, and utilization progress bars on credit cards; tap navigates to `/accounts/:id`.
  7. **Pabo / Dibo Summary Card (`_PaboDiboHomeCard`):** Visible when open IOUs exist; displays Total Pabo, Total Dibo, and Net; tap opens `/ious`.
  8. **Budget Watch Alert (`_BudgetWatchAlert`):** Visible when any category reaches `>= 80%` used; highlights the worst category with `StatusBadge.budget`.
  9. **Recent Activity (`_RecentActivity`):** Latest 5 transactions with "See all" → `/transactions`.

### 7.3 Quick Add & Activity Ledger (`QuickAddSheet`, `TransactionsScreen`, `TransactionDetailSheet`)
- **Quick Add Workflow (`QuickAddSheet`):**
  1. Select type via horizontal `ChoiceChip`s: **Expense**, **Income**, **Transfer**, **EMI**, or **Save** (which reveals a **Deposit / Withdraw** `SegmentedButton`).
  2. Enter amount (`৳`) or tap additive quick chips (`+৳100`, `+৳500`, `+৳1,000`, `+৳5,000`).
  3. Pick Account (label adapts: `"From account"` vs `"To account"`). Smart defaults ensure Expense prefers Cash/MFS and Income/Transfer/EMI/Savings prefer Main Bank, never defaulting to a Credit Card unless no other account exists.
  4. Fill type-specific fields:
     - *Expense / Income:* Category dropdown filtered by `CategoryKind.accepts(type)`.
     - *Transfer:* Destination `AccountPickerField` excluding the source account.
     - *EMI:* Active Loan dropdown (auto-selects first active loan and auto-fills `monthlyEmi` + `"<Loan> EMI"` description).
     - *Save:* Savings Goal dropdown.
  5. Choose Date, optional Description, and collapsible Notes. Live `TxnValidator.validateWithAccounts` renders an inline amber warning if paying debt/saving from a credit card; hard errors show a SnackBar on save.
  6. Tap **Save / Update** (upserts to Drift SQLite, triggers `syncNow()`, closes sheet) or **Save & add another** (persists and resets form while keeping sheet open).
- **Activity Ledger Workflow (`TransactionsScreen`):**
  - Toggleable search bar (`description`, `category`, `notes`), `MonthSelectorBar` (including `All time`), and filter chips: 6 `TransactionType` multi-select chips, Account picker sheet, Category picker sheet, and Clear button.
  - Displays `_SummaryStrip` (*In*, *Out*, *Net* for filtered items) and day-grouped sections (`Today`, `Yesterday`, or formatted date) with daily net totals.
  - **Gestures & Actions:** Tap row → `TransactionDetailSheet` (**Edit**, **Duplicate**, **Delete**); swipe right-to-left → soft delete with **Undo** SnackBar; swipe left-to-right → duplicate in prefilled `QuickAddSheet`.

### 7.4 Multi-Account Management, Main Bank, Credit Cards & Reconciliation (`AccountsScreen`, `AccountFormSheet`, `AccountLedgerScreen`)
- **Accounts Overview (`AccountsScreen`):**
  - Header summary card (*Total Assets* vs *Card Owed*).
  - Active accounts rendered in canonical order (`Bank Account` → `Cash` → `Mobile Wallet` → `Credit Card`) in a responsive 1/2-column grid.
  - Credit card tiles display owed balance, utilization bar + `StatusBadge.utilization`, available credit, next due date pill, and a 1-tap **Pay Bill** button (launches `QuickAddSheet` prefilled as a `transfer` from default non-card account to the card for `cardOwed`).
  - Collapsible **Archived Accounts** `ExpansionTile` allows one-tap **Restore**.
- **Create / Edit / Archive Workflow (`AccountFormSheet`):**
  - Configures Name (case-insensitive uniqueness check), Account Type, Opening Balance (stored negated for credit cards when entering "Amount Currently Owed"), Credit Card parameters (`creditLimit`, `billingDay` 1–31, `dueDay` 1–31), Notes, **Include in Net Worth** toggle, and **Set as Main Bank Account** toggle (updates `mainBankAccountId` setting).
  - Renaming executes `updateAccountWithOptionalRename`, atomically cascading the new name across transactions and recurring rules.
  - Archiving enforces keeping at least 1 active account, warns about active recurring rules or non-zero balances, auto-promotes the sole remaining active bank if archiving the Main Bank, clears matching Activity filters, and sets `isArchived = true`.
- **Per-Account Ledger & Balance Reconciliation (`AccountLedgerScreen` — `/accounts/:id`):**
  - Shows current computed balance, transfer direction arrows (`→` / `←`), and full account transaction history.
  - **Reconcile Flow (`_ReconcileDialog`):** User enters the real-world balance (or current card amount owed). The app computes `delta = targetBalance - currentBalance` and adjusts `openingBalance` directly (`newOpening = oldOpening + delta`), keeping monthly income/expense reports free of artificial adjustment transactions.

### 7.5 Plan Hub — Loans & EMIs (`PlanScreen` Tab 0 / `/loans`)
- **Summary & Cards:** `_LoansSummaryCard` shows total *EMI Outstanding*, total *Monthly EMI*, and `active/total` badge. Each `_LoanCard` displays remaining balance, `StatusBadge.loan` (`Cleared`, `Overdue`, `Due soon`, `On track`), `Paid X/Y` progress bar, monthly EMI, next due date, and projected final debt-free month.
- **Workflows:**
  - *Pay EMI:* Tapping **Mark Paid** launches `QuickAddSheet` prefilled as `debtPayment` linked to that loan for `monthlyEmi` from the default bank account.
  - *Payment History:* History icon opens `_LoanHistorySheet` listing all linked `debtPayment` transactions and total amount paid; tapping any entry opens `TransactionDetailSheet`.
  - *Create / Edit / Delete (`LoanFormSheet`):* Computes total scheduled amount live (`N × EMI`), cascades renames across `debtPayment` transactions (`LoansDao.renameWithCascade`), and soft-deletes with confirmation while preserving historical payments in the Activity Ledger.

### 7.6 Plan Hub — Savings Goals (`PlanScreen` Tab 1 / `/savings`)
- **Goal Cards:** Display progress percentage, progress bar, saved vs target amounts, and monthly pace needed + target month (`৳X/mo needed • ETA YYYY-MM` or `Goal reached 🎉`).
- **Workflows:**
  - *Deposit / Withdraw:* Dedicated buttons open `QuickAddSheet` prefilled as `savingsDeposit` or `savingsWithdrawal` linked to the goal.
  - *Create / Edit / Delete (`SavingsFormSheet`):* Configures Goal Name (cascade-renamed via `SavingsDao.renameWithCascade`), Target, Opening Saved, and Target Date.

### 7.7 Plan Hub — Monthly Budgets (`PlanScreen` Tab 2 / `/budget`)
- **Budget Tracking:** Controlled by `MonthSelectorBar`, displaying overall *Budget*, *Spent*, and *Remaining* totals alongside per-category cards with `CategoryBadge`, `StatusBadge.budget` (`OK`, `Watch`, `Over`), and color-coded progress bars (teal `<80%`, amber `80–100%`, red `>100%`).
- **Workflows:**
  - *Drill-Down:* Tapping a category card sets `transactionFilterProvider` to `(month, TransactionType.expense, category)` and routes directly to `/transactions`.
  - *Empty State Quick Seed:* Offers a 1-tap **Load Standard BDT Categories** button calling `BudgetDao.seedDefaultBudgets()`.
  - *Create / Edit (`BudgetFormSheet`):* Assigns a unique monthly limit to any `expense` or `both` category.

### 7.8 Plan Hub — Pabo / Dibo (IOU Ledger) (`PlanScreen` Tab 3 / `/ious`)
- **Summary & Filters:** Brand gradient `_SummaryHeaderCard` shows `X open • Y paid`, *Total Pabo (Owed to Me)*, *Total Dibo (I Owe)*, and *Net (Pabo − Dibo)*. Supports live search (person/notes), Direction filter (`All`, `Pabo`, `Dibo`), and Status filter (`All Status`, `Unpaid`, `Paid`).
- **Workflows:**
  - *Create / Edit (`IouFormSheet`):* Toggle `Pabo (I Gave)` vs `Dibo (I Took)`, type Person Name or tap quick-pick `ActionChip`s of `knownPeople`, enter Amount with `+500` / `+1,000` / `+5,000` chips, set Given/Taken Date, optional Due Date, **Marked as Paid** switch + Paid Date, and Notes.
  - *Settle / Reopen:* 1-tap **Mark Paid** opens `_MarkPaidDialog` with a paid-date picker and persists `isPaid = true`; **Mark Unpaid** reopens the entry. Overdue open entries display red warning badges.

### 7.9 Recurring Bills & Salary (`RecurringScreen` — `/recurring`)
- **Organization:** Partitions active rules via `RecurringCalculator.dueRules` into **Due now** and **Upcoming**.
- **Workflows:**
  - *Create / Edit (`RecurringFormSheet`):* Configure `Expense` or `Income`, Title, Amount, Category, Account, Frequency (`Weekly`, `Monthly`, `Yearly`), optional Day of Month, Next Due Date, and **Auto-log when due** toggle.
  - *Manual Log / Skip:* Due items provide **Log** (inserts transaction via `transactionsDao.upsert`, advances `nextDueDate` via `recurringDao.markPosted`, and triggers `syncNow()`); upcoming items provide **Skip** (advances `nextDueDate` without logging).
  - *Automated Background Posting:* Every time `HomeScreen` initializes, `processAutoLogDueRules()` automatically logs any due `autoLog` rules (up to 12 catch-up cycles per rule).

### 7.10 Custom Categories (`CategoriesScreen` — `/categories`)
- **Display & Management:** Lists system and custom categories grouped by `CategoryKind` (`Expense`, `Income`, `Both`).
- **Create / Edit / Delete (`CategoryFormSheet`):** Pick Name (unique per kind; editing cascades across `transactions`, `budgetLines`, and `recurringRules`), Kind, Icon (25 curated options in `CategoryIconCatalog`), and Color (8 palette chips). Deletion prevents removing the last remaining category.

### 7.11 Reports & Interactive Analytics (`ReportsScreen` — `/reports`)
- **Controls:** `MonthSelectorBar`, `6M` / `12M` range `SegmentedButton`, and AppBar **Export Monthly PDF** button.
- **4 Interactive Report Cards:**
  1. **Monthly Statement Card:** Income, Expenses with MoM `%` comparison pill (`↑/↓ X% vs last month`), Debt Paid, Net Cash Flow, Saved Net, Left After Savings, and Savings Rate pill.
  2. **Cash Flow Trend (`CashFlowBarChart`):** Grouped `fl_chart` `BarChart` comparing Income (green), Expenses (red), and Debt Paid (amber) with compact South-Asian axis scaling (`k`, `L`, `Cr`) and touch tooltips.
  3. **Expense Breakdown (`ExpenseDonutChart`):** Interactive `fl_chart` `PieChart` donut displaying center total or selected slice share, plus a ranked legend where tapping any category drills down into filtered `/transactions`.
  4. **Net Worth Trend (`NetWorthLineChart`):** Smooth curved `fl_chart` `LineChart` with gradient area fill, dashed zero line when crossing zero, and monthly touch tooltips.

### 7.12 Cloud Sync Engine & Conflict Resolution (`SupabaseSyncService`, `SyncScheduler`, `SyncMerger`)

```mermaid
sequenceDiagram
  autonumber
  participant UI as "UI / SyncScheduler"
  participant Sync as "SupabaseSyncService"
  participant DB as "Local Drift SQLite"
  participant Supa as "Supabase Postgres (RLS)"

  UI->>Sync: "syncNow()"
  Sync->>Sync: "Check signed-in user & _syncing lock"
  Sync->>DB: "Check syncUserId setting"
  alt "User switched on device"
    Sync->>DB: "clearAllUserData() + store new syncUserId"
  end
  Sync->>Supa: "Upsert public.profiles row"
  Sync->>Supa: "Parallel paginated pull (9 tables, 1000 rows/page)"
  Supa-->>Sync: "Remote rows + tombstones"
  opt "Both local & remote accounts/categories empty"
    Sync->>DB: "seedIfEmpty(db) / seedDefaultsIfEmpty()"
  end
  Sync->>DB: "Read all local rows (active + deleted)"
  Sync->>Sync: "SyncMerger LWW diff by UTC updatedAt (remote wins ties)"
  Sync->>DB: "Atomic transaction: apply pulled rows (insertOnConflictUpdate)"
  Sync->>Supa: "Sequential batched push (500 rows/batch, onConflict user_id,id)"
  Sync->>DB: "clearOutbox() + update lastSyncAt + insert SyncLogs + prune to 100"
  Sync-->>UI: "SyncRoundResult (pushed, pulled, conflicts, ok)"
```

- **Sync Triggers:**
  - *Initial Sync:* `HomeScreen` triggers `ensureInitialSync(user.id)` once per authenticated session.
  - *Post-Mutation Sync:* Create/update/delete sheets trigger `syncController.syncNow()`, while `SyncScheduler.scheduleDebouncedSync()` batches rapid edits behind a `5-second` timer when used.
  - *Connectivity Reconnect Flush:* `SyncScheduler` listens to `Connectivity().onConnectivityChanged`; when transitioning from offline to online with `autoSyncEnabled == true` and `pendingCount > 0`, it automatically flushes via `onSync()`.
  - *Sync Status & Log (`SyncStatusScreen` — `/sync`):* Shows live status, last synced timestamp, pending outbox badge, **Sync Now**, **Auto-sync** toggle, and expandable `SyncLogs` history cards.

### 7.13 Data Portability: `.xlsx` Backup/Restore, CSV Import & A4 PDF Statement (`BackupExportScreen`)
1. **9-Sheet `.xlsx` Backup & Merge Restore (`ExcelBackupService`):**
   - Exports all 8 domain tables (including `deleted` tombstones and exact `paisa` ints / UTC ISO-8601 dates) plus `Settings` (11 `syncedSettingKeys`): `Transactions`, `Accounts`, `Loans`, `SavingsGoals`, `BudgetLines`, `Categories`, `RecurringRules`, `Ious`, `Settings`.
   - Saves locally to `<ApplicationDocuments>/backups/TakaTracker_Backup_YYYY-MM-DD.xlsx` or shares via OS share sheet.
   - **Restore Flow:** Picking an `.xlsx` file (from device or the built-in local backups list) runs `parseWorkbook` to render `_ImportPreviewDialog` with per-sheet row counts and validation errors. Confirming executes `importWorkbook` inside a single SQLite transaction using `SyncMerger` LWW semantics and **enqueues every modified row into `sync_outbox`** so restored data syncs to Supabase.
2. **Bank / bKash / Nagad CSV Statement Import (`CsvImportService`):**
   - Pure-Dart RFC-4180 parser (handles UTF-8 BOM, `\r\n`/`\n`/`\r`, quoted commas/newlines).
   - `inspect()` auto-detects header rows and suggests column mappings for Bangladesh bank, bKash, and Nagad terminology (`txn date`, `debit`/`withdraw`/`dr`, `credit`/`deposit`/`cr`, `amount`/`taka`/`bdt`, `particular`/`narration`/`merchant`, `cash out`, `send money`, `cash in`, `add money`, etc.).
   - `_CsvImportDialog` lets users select the Target Account, toggle header row and single Amount vs Debit/Credit mode, adjust column mappings, inspect a live 3-row parsed preview, review row warnings, and import into SQLite (supports Bangla digits `০–৯`, accounting negatives `(500)`, DMY/ISO/named dates, and half-up paisa rounding). *Note: CSV import does not deduplicate against existing transactions.*
3. **Branded A4 Monthly PDF Statement (`PdfReportService`):**
   - Generates `TakaTracker_Statement_YYYY-MM.pdf` (`PdfPageFormat.a4`) with ASCII-safe `BDT` formatting (replacing `৳` because built-in PDF Helvetica lacks U+09F3) across 7 sections: Header Band, Financial Snapshot (2×3 KPI grid), Monthly Cash Flow, Top Expense Categories, Loans & EMI Status, Credit Card Utilization, and Budget Performance, with a repeating `Page X of Y` footer.
   - Supports both native print/preview (`Printing.layoutPdf`) and OS share (`Printing.sharePdf`).

### 7.14 Security, Privacy & Local Reminder Notifications
- **App Lock (`AppLockService` & `AppLockGate`):**
  - **PIN Security:** Enforces 4 numeric digits (`^\d{4}$`), generates a 16-byte cryptographically random hex salt, stores `sha256("$salt:$pin")` and salt in `FlutterSecureStorage` (`app_lock_pin_hash`, `app_lock_pin_salt`, `app_lock_enabled`), and verifies using constant-time bitwise comparison.
  - **Biometrics:** Checks `isDeviceSupported()`, `canCheckBiometrics`, and `getAvailableBiometrics()`; authenticates via `LocalAuthentication` (`biometricOnly: true, stickyAuth: true`).
  - **Lifecycle Gate:** Locks on cold launch when `appLockEnabled == '1'`; tracks `AppLifecycleState.paused` and automatically re-locks upon `resumed` if backgrounded for `>= 30 seconds`.
- **Privacy Mode:** Toggling the eye icon in `HomeScreen` or the Settings switch masks every `MoneyText` and `TxnAmountText` across the app as `৳ ••••••` and persists `privacyMode` to `SettingsDao`.
- **Local Notifications (`ReminderNotificationService` & `ReminderPlan`):**
  - Uses `Asia/Dhaka` timezone (`tz.getLocation('Asia/Dhaka')`), Android channel `'taka_tracker_reminders'` (`Importance.high`), and deterministic 31-bit FNV-1a IDs (`'${kind.name}:$entityId'`).
  - Reactively recomputes and replaces all pending notifications (`cancelAll()` → `zonedSchedule()`) whenever `scheduledRemindersProvider` emits for 5 reminder types:
    1. **Loan EMIs (`emi`)** — scheduled at `09:00` (`dueDate - leadDays`).
    2. **Credit Card Bills (`creditCard`)** — when `dueDay != null && cardOwed > 0`, scheduled at `09:00` (`nextCardDueDate - leadDays`).
    3. **Recurring Expense Bills (`recurring`)** — scheduled at `09:00` (`nextDueDate - leadDays`).
    4. **Open IOUs (`iou`)** — `"Collect <amount> from <person>"` / `"Repay <amount> to <person>"` at `09:00` (`dueDate - leadDays`).
    5. **Budget Alerts (`budget`)** — when `pctUsed >= 0.80`, scheduled for `20:00` today (or `09:00` tomorrow if past 20:00).

### 7.15 Services Hub, Settings, Profile, Change Password & Assumptions
- **Services Hub (`MoreScreen` / `ServicesScreen` — `/more`):** Displays user profile card (with Sign In / Sign Out confirmation dialog), live keyword search across all services, 4 Quick Action buttons, and 3 categorized grids: *Finance* (9 tiles), *Sync & Data* (4 tiles including live pending outbox count & Sync Now spinner), and *Security & Preferences* (Settings, Setup Wizard, Change Password).
- **Settings (`SettingsScreen` — `/settings`):** 8 structured sections covering Appearance (`ThemeMode`), Language (`en`/`bn`, auto-syncing `banglaDigits`), Number Grouping & Bangla Digits (with live `৳10,00,000` preview), Privacy Mode & App Lock PIN setup, Tracking Start Date, EMI Reminder Lead Days (`0–14` stepper/slider + OS permission + Test Reminder), Main Bank Account picker, Profile Display Name editor, and **Clear Local Cache & Re-sync** (warns about pending outbox count, wipes SQLite, re-pulls from Supabase).
- **Change Password (`ChangePasswordScreen` — `/change-password`):** Requires current password verification (`AuthService.changePassword`), displays a 4-tier live password strength meter (`Weak`/`Fair`/`Good`/`Strong`), validates confirmation, optionally revokes all other sessions (`SignOutScope.others`), and is hidden in Local-Only mode.
- **Assumptions (`AssumptionsScreen` — `/assumptions`):** Explains the 4 core financial modeling principles with direct action links to `/loans`, `/accounts`, and `/settings`.

---

## 8. Shared UI Components & UX Engineering

| Component | File | Purpose & Behavior |
|---|---|---|
| `MoneyText` & `TxnAmountText` | `widgets/money_text.dart` | `ConsumerWidget` rendering paisa with `tabularFigures()`, reacting to `privacyModeProvider`, `numberGroupingProvider`, and `banglaDigitsProvider`; `TxnAmountText` adds directional signs & semantic colors |
| `CategoryBadge` & `CategoryIconCatalog` | `widgets/category_badge.dart` | Circular tinted avatar mapping 25 icon keys & 8 palette colors with deterministic fallback heuristics |
| `StatusBadge` | `widgets/status_badge.dart` | Localized pill badges via factories `.loan(LoanStatus)`, `.budget(BudgetStatus)`, and `.utilization(double pct)` |
| `MonthSelectorBar` | `widgets/month_selector_bar.dart` | `< Mon YYYY >` month switcher emitting normalized first-of-month `DateTime` + optional `All time` action |
| `AccountPickerField` | `widgets/account_picker_field.dart` | `DropdownButtonFormField` with account type icons, `Main` badge, `excludeAccountName` filter, and safe preservation of archived/deleted legacy references |
| `AppLockGate` | `widgets/app_lock_gate.dart` | Full-screen brand-gradient 4-digit PIN & biometric overlay with animated PIN dots, custom keypad, and 30s background timeout |
| `showAppBottomSheet` | `widgets/app_bottom_sheet.dart` | Modal bottom sheet (`maxWidth: 560`) wrapped in `_KeyboardAwareSheet` that tracks OS IME insets and scrolls active fields into view |
| `ResponsiveCenter` & `ResponsiveGrid` | `widgets/responsive_layout.dart` | `LayoutBuilder`-driven responsive column grid & centered container adapting to phone, tablet rail, and desktop |
| `StateViews` | `widgets/state_views.dart` | Standardized `SectionHeader`, `EmptyStateView`, `ErrorStateView`, and animated shimmer `SkeletonCard` |
| `AppIcons` & `TintedIconBadge` | `widgets/app_icons.dart` | Canonical icons, colors, and localized labels for `AccountType`, `TransactionType`, and `CategoryKind` |
| `AppLogo` | `widgets/app_logo.dart` | Renders `assets/branding/taka_tracker_logo.png` with graceful `৳` badge fallback in headless tests |

---

## 9. Localization & Bangladesh-First Design

- **Configuration (`l10n.yaml`):** `arb-dir: lib/l10n`, `template-arb-file: app_en.arb`, `output-localization-file: app_localizations.dart`, `output-class: AppLocalizations`, `preferred-supported-locales: [en, bn]`, `nullable-getter: false`.
- **Translation Coverage:** Both `app_en.arb` and `app_bn.arb` define **344 localization keys** (**100% key parity**, including parameterized templates `homeSavedPct(pct)` and `loansPaidProgress(paid, total)`).
- **Locale & Numeral Ergonomics:**
  - Switching Display Language to `বাংলা` in `SettingsScreen` automatically enables `banglaDigits` (`'1'`); switching to `English` disables it (`'0'`), while users can still toggle Bangla Digits independently.
  - `MoneyFormat` formats numbers with South-Asian Lakh/Crore separators (`en_IN`) by default and converts digits `0–9` to `০–৯` when enabled.
  - `CsvImportService` natively handles Bangla digits (`০–৯`), DMY date formats, and local MFS terminology (`cash out`, `send money`, `cash in`, `add money`).
  - `ReminderNotificationService` anchors schedules to `Asia/Dhaka`.
- *(Note: A few secondary form sheets such as `AccountFormSheet`, `BudgetFormSheet`, `CategoryFormSheet`, `IouFormSheet`, `SavingsFormSheet`, and `RecurringFormSheet` still contain some hardcoded English labels alongside localized strings.)*

---

## 10. Quality Assurance & Testing Architecture

The repository includes **40 test files containing 230 automated test cases** plus **1 golden snapshot asset** (`test/golden/golden/palette_swatch.png`):

| Layer | Directory | Files | Test Cases | Key Coverage Areas |
|---|---|---:|---:|---|
| **Domain Unit** | `test/domain/` | 7 | 80 | `account_system_test` (28), `calculators_test` (15), `iou_and_phase3_calculators_test` (10), `txn_validator_test` (9), `amount_parser_test` (8), `tier1_calculators_test` (6), `report_calculator_test` (4) |
| **Data, DAO & Services** | `test/data/` | 10 | 65 | `app_lock_service_test` (10), `csv_import_service_test` (10), `reminder_notification_service_test` (10), `schema_migration_and_daos_test` (9), `plan_daos_test` (7), `sync_dao_test` (6), `excel_backup_service_test` (5), `accounts_dao_test` (3), `sync_scheduler_test` (3), `pdf_report_service_test` (2) |
| **Widget & UI** | `test/widget/` | 22 | 82 | `responsive_layout_test` (8), `quick_add_widget_test` (7), `shared_widgets_test` (7), `accounts_screen_test` (5), `account_picker_field_test` (5), `loans_screen_test` (5), `transactions_screen_test` (5), `budget_screen_test` (4), `home_screen_test` (4), `ious_screen_test` (4), `onboarding_and_auth_test` (4), `settings_and_sync_screens_test` (4), `backup_export_screen_test` (3), `localization_test` (3), `recurring_screen_test` (3), `scaffold_back_exit_test` (3), `categories_screen_test` (2), `reports_screen_test` (2), `auth_screen_test` (1), `change_password_screen_test` (1), `savings_screen_test` (1), `services_screen_test` (1) |
| **Golden / Theme** | `test/golden/` | 1 | 3 | `dashboard_golden_test.dart` verifying light/dark theme palette tokens against `palette_swatch.png` |

---

## 11. Build, Setup & Deployment Guide

1. **Install Dependencies:**
   ```bash
   flutter pub get
   ```
2. **Generate Localization & Drift Code:**
   ```bash
   flutter gen-l10n
   dart run build_runner build --delete-conflicting-outputs
   ```
3. **Configure Supabase Backend:**
   - Apply the 5 migrations in `supabase/migrations/` to your Supabase Postgres instance (creates `public.*` tables, `private.handle_new_user()`, RLS policies, and `authenticated` grants).
   - Provide credentials at build/run time (or update defaults in `lib/app/supabase_config.dart`):
     ```bash
     flutter run --dart-define=SUPABASE_URL=https://<project>.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable_key>
     ```
4. **Verify Static Analysis & Full Test Suite:**
   ```bash
   flutter analyze
   flutter test
   ```
5. **Build Release APK (Android):**
   ```bash
   flutter build apk --release
   ```
   Output APK is copied automatically to `build/app/outputs/flutter-apk/taka_tracker-v0.1.0+1-release.apk`.

---

## 12. Documented Financial Assumptions & Engineering Notes

### 12.1 In-App Financial Assumptions (`AssumptionsScreen`)
1. **Monthly EMIs:** Loan EMIs are modeled as recurring monthly installments (`monthlyEmi × installmentsRemaining`).
2. **Cycle Obligations vs. Historical Expenses:** Upcoming credit card bills and loan EMIs represent upcoming cash obligations (modeled via transfers/debt payments and **Safe to Spend**), not double-counted as historical monthly expenses.
3. **Tracking Start Date & Opening Balances:** Account opening balances capture real-world starting states on `trackingStartDate`; only transactions on or after `trackingStartDate` count toward loan EMI installment progress.
4. **Transfer Neutrality:** Account-to-account transfers (including credit card bill payments) move liquidity without inflating Income or Expenses in monthly summaries or reports.

### 12.2 Verified Implementation Nuances
- **Sync Conflict Tie-Breaker:** When local and remote rows share the exact same `updatedAt` UTC timestamp, `SyncMerger.merge` resolves ties in favor of the **remote** row.
- **Cascade Rename Outbox Behavior:** `AccountsDao.renameWithCascade` and `LoansDao.renameWithCascade` enqueue all affected child transaction/recurring rows into `sync_outbox`, whereas `CategoriesDao.renameWithCascade` and `SavingsDao.renameWithCascade` update child rows locally and enqueue only the parent category/goal (the full-table diff in `SupabaseSyncService.syncNow()` still detects and pushes modified child rows by `updatedAt`).
- **CSV Import Deduplication:** `CsvImportService.importRows` generates fresh UUID v4 IDs and does not deduplicate against previously imported statements.
- **Numeral Input vs. Import:** `CsvImportService` translates Bengali numerals (`০–৯`) to ASCII before parsing, whereas interactive form `AmountParser` accepts ASCII digits (`0–9`) only.
- **Credit Card Statement Day:** `AccountView.billingDay` (`1–31`) is persisted, synced, and exported, while reminder & cycle due-date calculations currently use `dueDay`.
- **Legacy Template File:** `lib/app/secrets.example.dart` holds an unused Azure/OneDrive configuration template from an earlier sync design; active cloud sync uses `SupabaseConfig`.
