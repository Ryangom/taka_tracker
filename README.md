# Taka Tracker

A personal finance manager built for Bangladesh (BDT ৳). Offline-first with local SQLite storage, Supabase Auth & Postgres Row-Level Security (RLS) bidirectional sync, portable `.xlsx` backup/import, monthly PDF statements, and full English + বাংলা (Bangla) localization.

> **Status: Phases 1–5 & Tier 1 features complete.** Local drift database, pure domain calculators, Quick Add & Activity ledger, Loans/EMI, Savings, Monthly Budgets, Reports, Supabase Auth + Postgres RLS bidirectional sync, `.xlsx` 8-sheet export/import, branded A4 Monthly PDF Statement, Safe to Spend, Privacy Mode + Biometric/PIN App Lock, Recurring Bills & Salary, Custom Categories, Credit Card Limits & Due Reminders, and English + বাংলা localization are all implemented.

## Features

### Core Money Management (Phases 1–3)
- **Home Dashboard**: Net Position (Assets − Liabilities), **Safe to Spend** (liquid cash/bank minus obligations due in the next 14 days), Cash & Bank, Credit Card Owed, EMI Outstanding, Savings, This Month summary, Action Required cards, and Recent Activity.
- **Quick Add & Activity Ledger**: Fast entry and editing for Expense, Income, Transfer, EMI (Debt Payment), and Savings Deposit/Withdrawal transactions, with search, category/type filters, and running balances.
- **Plan (Loans, Savings & Budget)**:
  - **Loans & EMIs**: Remaining installment tracking, next due date calculation, one-tap Pay EMI, and status badges (`Cleared`, `Overdue`, `Due soon`, `On track`).
  - **Savings Goals**: Target progress tracking with Deposit/Withdraw flows and completion milestones.
  - **Monthly Budgets**: Per-category limits with `OK`, `Watch`, and `Over` status indicators.
- **Accounts & Reports**: Multi-account management (Cash, Bank, MFS, Credit Card) and interactive spending/cash-flow charts (`fl_chart`).

### Cloud Sync & Portability (Phases 4–5)
- **Supabase Auth & Postgres RLS Bidirectional Sync** *(primary cloud sync)*:
  - Email/password authentication with in-app Change Password and Sign Out.
  - Bidirectional row-level sync across **7 core data tables** (`accounts`, `categories`, `transactions`, `loans`, `savings_goals`, `budgets`, `recurring_rules`) plus `user_settings`, protected by Postgres Row-Level Security (RLS).
  - Persistent local **outbox** for offline edits, **5-second debounced** background sync after saves, automatic **reconnect flush** when connectivity returns, pull-to-refresh, and manual "Sync now".
  - Deterministic last-write-wins merge by `updatedAt` with tombstone preservation so deleted rows stay deleted across devices.
- **Portable Excel Backup & Import (`.xlsx`)**:
  - 8-sheet `.xlsx` export covering all domain tables and metadata for offline archival or spreadsheet inspection.
  - Conflict-safe `.xlsx` import using the same timestamp + tombstone merge semantics.
- **Branded A4 Monthly PDF Statement**:
  - Clean printable/shareable A4 monthly financial statement (`pdf` + `printing` + `share_plus`) summarizing net position, cash flow, category spend, and transactions.

### Tier 1 Polish & Security
- **Safe to Spend**: Instant visibility into truly spendable liquid funds after upcoming credit card bills, EMIs, and recurring bills.
- **Privacy Mode & Biometric/PIN App Lock**: One-tap balance masking across the UI plus hardware biometric (`local_auth`) and hashed PIN lock backed by `flutter_secure_storage`.
- **Recurring Bills & Salary**: Automated schedules for rent, utilities, subscriptions, and salary with Log / Skip actions and due reminders.
- **Custom Categories**: Create, edit, and archive custom expense and income categories.
- **Credit Card Limits & Due Reminders**: Utilization tracking against credit limits and local notifications (`flutter_local_notifications` + `timezone`) ahead of card and EMI due dates.
- **English + বাংলা Localization**: Full UI localization (`lib/l10n/app_en.arb`, `lib/l10n/app_bn.arb`) via `flutter gen-l10n`, with South Asian (Lakh/Crore) or standard number formatting options.

## Stack

- **Flutter** (Dart 3, null-safe), Android-first, iOS-ready.
- **State & Routing**: Riverpod (`flutter_riverpod`), `go_router`.
- **Local Database**: `drift` + `sqlite3_flutter_libs` (offline-first SQLite source of truth).
- **Cloud Auth & Sync**: `supabase_flutter` (Auth + Postgres RLS), `connectivity_plus`, `dio`.
- **Security**: `local_auth`, `flutter_secure_storage`, `crypto`.
- **Charts, Export & Localization**: `fl_chart`, `excel`, `pdf`, `printing`, `share_plus`, `intl`, `flutter_localizations`.
- **Notifications**: `flutter_local_notifications`, `timezone`.

## Project Layout

```text
lib/
  app/                  theme, router, secrets (gitignored)
  data/
    database/           drift schema, DAOs, AppDatabase
    seed/               initial seed snapshot
    supabase/           Supabase Auth & Postgres RLS sync client, outbox, merger
    onesync/            portable .xlsx workbook serializer & pure merge engine
    security/           biometric/PIN lock & secure storage helpers
  domain/
    entities/           TxnView, AccountView, LoanView, SavingsGoalView, …
    calculators/        pure, unit-tested financial calculators (Net Position, Safe to Spend, EMI, Budget)
  l10n/                 app_en.arb, app_bn.arb, generated AppLocalizations
  presentation/
    screens/            auth, home, transactions, plan, loans, savings, budget,
                        accounts, categories, recurring, reports, quick_add, more
    widgets/            shared navigation shell, cards, privacy mask, lock overlay
    providers.dart      Riverpod providers tying DB → domain → UI
test/
  data/                 sync, merge, excel/pdf export & persistence tests
  domain/               calculator + validator unit tests
  widget/               UI & localization widget tests
  golden/               visual regression golden tests
```

## Build & Run

1. Install Flutter stable (`>=3.19.0`): <https://docs.flutter.dev/get-started>.
2. Install dependencies:
   ```bash
   flutter pub get
   ```
3. Generate localization and drift/freezed code:
   ```bash
   flutter gen-l10n
   dart run build_runner build --delete-conflicting-outputs
   ```
4. Configure secrets:
   ```bash
   cp lib/app/secrets.example.dart lib/app/secrets.dart
   ```
   Fill in your Supabase project URL and publishable/anon key in `lib/app/secrets.dart` (gitignored).
5. Verify analysis and tests:
   ```bash
   flutter analyze
   flutter test
   ```
6. Run or build:
   ```bash
   flutter run
   # or release APK:
   flutter build apk --release
   ```

## How Sync Works

- **Local SQLite (`drift`) is always the runtime source of truth.** The app works 100% offline with zero network dependency.
- Every local write records an entry in the local outbox with a UTC `updatedAt` timestamp (and `deletedAt` tombstone for deletes).
- When signed in to Supabase:
  - Saves trigger a **5-second debounced** sync so rapid edits batch cleanly.
  - Connectivity restoration (`connectivity_plus`) automatically flushes pending outbox rows and pulls remote deltas.
  - Sync covers 7 data tables (`accounts`, `categories`, `transactions`, `loans`, `savings_goals`, `budgets`, `recurring_rules`) plus `user_settings`, enforced per-user by Postgres RLS policies.
  - Conflicts resolve deterministically per row by newest `updatedAt`; tombstones persist across devices.
- Portable `.xlsx` export/import and Monthly PDF Statement generation remain available at any time from **More → Backup & Export**.

## Assumptions (also surfaced in-app, all editable)

1. Both ৳8,000 (Meghna) and ৳4,920 (bKash) are **monthly** EMIs. If bKash ৳4,920 is actually the total over 3 months, change the bKash EMI to ৳1,640.
2. The original Excel file's "Total Expenses" ৳31,132 = 18,212 (card) + 4,920 (bKash EMI) + 8,000 (Meghna EMI) — i.e. **what falls due next cycle**, not historical spending. The app models these correctly as debt/card obligations, not expenses.
3. Package name `com.takatracker.app` — update `pubspec.yaml` and `android/app/build.gradle` (`applicationId`) together if you customize the bundle identifier.
