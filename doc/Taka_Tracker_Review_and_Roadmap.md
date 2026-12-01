# Taka Tracker --- Product, Architecture & Engineering Review

**Project:** Taka Tracker\
**Package:** `taka_tracker`\
**Platform:** Flutter / Dart\
**Primary market:** Bangladesh\
**Currency model:** BDT (৳), stored as integer paisa\
**Review basis:** `APPLICATION_REPORT.md` cross-checked against the current Dart source tree (`lib/`)\
**Review type:** Code-verified product, architecture, and engineering review & delivery roadmap.

------------------------------------------------------------------------

## 1. Executive summary

Taka Tracker is an offline-first personal finance application for
Bangladesh. Its scope goes beyond basic expense tracking: it includes
multi-account balances, income and expense transactions, transfers,
budgets, loans and EMIs, savings goals, Pabo/Dibo IOUs, recurring
transactions, reports, CSV import, Excel backup/restore, local privacy
controls and optional Supabase synchronization.

The implemented foundation is strong:

-   Local-first data access through Drift and SQLite (`AppDatabase`,
    `PRAGMA foreign_keys = ON`, schema version 3 with incremental v1 → v2
    → v3 migrations).
-   Exact integer-paisa monetary storage across tables, calculators, and
    exports.
-   A distinct, database-free domain-calculation layer (`lib/domain/`).
-   Riverpod state management and GoRouter navigation.
-   English and Bangla localization (`344` keys, Bangladesh-specific
    number grouping, MFS terminology, and `Asia/Dhaka` reminders).
-   Automated test coverage across domain, data, widget, and golden
    suites.

**Main recommendation:** prioritize financial correctness, historical
balance integrity, sync concurrency/scaling, idempotent recurring
automation, and backup validation before expanding the feature set. In a
finance application, users must be able to trust balances and historical
records.

### Code-verification summary

| Area | Status | Primary source file(s) |
| :--- | :--- | :--- |
| EMI & Net Position accounting | **Confirmed Design Risk** | `lib/domain/calculators/loan_calculator.dart`, `lib/domain/calculators/dashboard_calculator.dart` |
| Safe to Spend calculation & clarity | **Confirmed Defect + UX Gap** | `lib/domain/calculators/recurring_calculator.dart`, `lib/domain/calculators/dashboard_calculator.dart` |
| Historical balance reconciliation | **Confirmed Defect** | `lib/presentation/screens/accounts/account_ledger_screen.dart`, `lib/domain/calculators/report_calculator.dart` |
| Supabase sync & outbox recovery | **Confirmed Defects + New Findings** | `lib/data/supabase/supabase_sync_service.dart`, `lib/data/onesync/sync_merger.dart`, `lib/data/database/daos/sync_dao.dart`, `lib/data/supabase/sync_scheduler.dart` |
| Auto-logged recurring idempotency | **Confirmed High-Severity Defect** | `lib/data/database/daos/recurring_dao.dart` |
| Excel backup restore validation | **Partially Addressed — Gap Remains** | `lib/data/export/excel_backup_service.dart` |
| App-lock PIN & privacy controls | **Confirmed — Reprioritized** | `lib/data/security/app_lock_service.dart`, `lib/presentation/widgets/app_lock_gate.dart` |
| Notifications & hardcoded copy | **Confirmed Defects** | `lib/data/notifications/reminder_notification_service.dart`, `lib/main.dart`, `lib/presentation/screens/more/assumptions_screen.dart`, `lib/presentation/screens/accounts/account_ledger_screen.dart` |
| Credit-card statement accounting | **Rescoped to Phase 3** | `lib/domain/calculators/account_calculator.dart`, `lib/domain/entities/entities.dart` |

------------------------------------------------------------------------

## 2. Current product and technical baseline

According to `APPLICATION_REPORT.md` and the current repository structure:

  -----------------------------------------------------------------------
  Area                                Implementation
  ----------------------------------- -----------------------------------
  Framework                           Flutter, Dart 3

  State management                    Riverpod

  Navigation                          GoRouter

  Local database                      Drift / SQLite (`schemaVersion = 3`)

  Cloud backend                       Supabase Auth, Postgres and RLS

  Charts                              `fl_chart`

  Currency                            BDT, stored as integer paisa

  Localization                        English and Bangla

  Core screens                        28 screens and modal sheets

  Domain calculations                 12 pure calculators

  Localization coverage               344 English and Bangla keys with
                                      reported key parity

  Automated tests                     40 test files across domain, data,
                                      widget, and golden suites

  Backup and reporting                9-sheet XLSX, CSV import and A4 PDF
                                      statements
  -----------------------------------------------------------------------

### Main feature areas

1.  Dashboard: Net Position, Safe to Spend, monthly cash flow, accounts
    and recent activity.
2.  Transactions: income, expenses, transfers, debt payments, and
    savings deposits/withdrawals.
3.  Accounts: cash, bank, MFS (`mobileWallet`) and credit-card accounts.
4.  Planning: budgets, loans, EMIs, savings goals and Pabo/Dibo IOUs.
5.  Recurring items: salary and recurring bills (manual post or
    `autoLog`).
6.  Reports: monthly summaries, cash-flow charts, expense breakdown and
    net-worth trend.
7.  Data tools: CSV import, Excel backup/restore and PDF statements.
8.  Security and privacy: Privacy Mode, app lock (4-digit PIN) and
    biometrics.
9.  Sync: local outbox, Last-Write-Wins merging (`SyncMerger`) and
    Supabase RLS.

------------------------------------------------------------------------

## 3. Code-verified engineering findings

### 3.1 Clarify Net Position and EMI accounting (`Confirmed Design Risk`)

In `lib/domain/calculators/loan_calculator.dart` (`LoanCalculator.paid`,
`LoanCalculator.outstanding`) and
`lib/domain/calculators/dashboard_calculator.dart`
(`DashboardCalculator.totalEmiOutstanding`,
`DashboardCalculator.emiDueWithin`):

-   `outstanding(loan, leftCount)` computes `loan.monthlyEmi * leftCount`,
    which represents **total future installment commitments** (including
    any embedded interest/fees), not necessarily **outstanding
    principal**.
-   `paid()` counts `TransactionType.debtPayment` transactions matching
    `linkedTo.trim() == loan.name.trim()` assuming **1 `debtPayment` row
    = 1 installment** regardless of the payment amount. Partial
    installments or double-installment prepayments skew remaining counts
    and next due dates.
-   `emiDueWithin()` adds `loan.monthlyEmi` at most **once** per active
    loan whose `nextDue` is on or before `today + 30 days`, even if
    multiple installments are overdue.

**Recommended model and presentation**

-   Keep outstanding principal distinct from total future installment
    commitments where loan data supports it.
-   Define explicitly whether Net Position uses outstanding principal or
    remaining scheduled payments; if offering an adjusted view, label it
    clearly (e.g., "Adjusted Position") and explain the formula.
-   Support amount-aware or multi-installment `debtPayment` tracking
    instead of relying strictly on `1 row = 1 installment` and string
    `linkedTo` matching.
-   Update `emiDueWithin()` to sum all overdue plus 30-day upcoming
    installments, and add tests for early repayment, partial payments,
    overdue installments, and fully paid loans.

### 3.2 Fix Safe to Spend calculation gaps & make it explainable (`Confirmed Defect + UX Gap`)

`DashboardCalculator.safeToSpend` (`lib/domain/calculators/dashboard_calculator.dart`)
computes:

`cashAndBank + totalCardPositiveCredit - totalCardOwed - emiDueWithin(30d) - recurringBillsDueWithin(30d)`

Inspection of `RecurringCalculator.upcomingBillsAmount`
(`lib/domain/calculators/recurring_calculator.dart`) revealed a concrete
calculation bug:

-   **Weekly recurring bills are undercounted:** `upcomingBillsAmount()`
    adds `r.amount` only **once** per expense rule whose `nextDueDate`
    is `<= today + 30 days`. A weekly expense rule (e.g., weekly
    commute, groceries, or maid/utility payment) deducts 1 week instead
    of all occurrences (~4×) falling inside the 30-day window.
-   As noted in §3.1, overdue EMIs are also counted only once in
    `emiDueWithin()`.

**Recommended improvements**

-   Fix `upcomingBillsAmount()` to advance through all occurrences of each
    recurring expense rule falling on or before `today + windowDays`.
-   Add an interactive "How this is calculated" breakdown sheet from
    Dashboard showing each included account, card balance, EMI, and bill.
-   Allow an optional user-defined minimum cash reserve and keep
    earmarked savings commitments explicit/optional.
-   Add boundary tests for weekly/monthly/yearly rules inside the 30-day
    window, overdue items, and obligations on day 30 vs day 31.

### 3.3 Protect historical balance integrity during reconciliation (`Confirmed Defect`)

`AccountLedgerScreen._reconcile`
(`lib/presentation/screens/accounts/account_ledger_screen.dart`) adjusts
an account's balance by writing `openingBalance: account.openingBalance + delta`
directly to the `Accounts` row. Meanwhile,
`ReportCalculator.netWorthTrend`
(`lib/domain/calculators/report_calculator.dart`) reconstructs historical
end-of-month Net Worth by replaying transactions through each month-end
starting from `account.openingBalance`.

-   **Impact:** reconciling an account today silently shifts **every
    past month** on the Net Worth trend chart retroactively.
-   **Secondary consistency bug:** `AccountLedgerScreen.build` filters
    account history by name (`t.accountFrom == acc.name || t.accountTo == acc.name`)
    rather than using UUID-first matching (`accountFromId` /
    `accountToId`) like `AccountCalculator.computeAll`.

**Recommendation**

-   Represent reconciliations as dated balance-adjustment events (or a
    dedicated adjustment transaction type / table) excluded from income,
    expense, and budget totals, while preserved chronologically in
    `netWorthTrend` and `AccountCalculator`.
-   Switch `AccountLedgerScreen` transaction filtering to UUID-first
    matching with name fallback, matching `AccountCalculator`.

### 3.4 Harden Supabase sync reliability, concurrency & scaling (`Confirmed Defects + New Findings`)

Inspection of `SupabaseSyncService`
(`lib/data/supabase/supabase_sync_service.dart`), `SyncMerger`
(`lib/data/onesync/sync_merger.dart`), `SyncDao`
(`lib/data/database/daos/sync_dao.dart`), and `SyncScheduler`
(`lib/data/supabase/sync_scheduler.dart`) confirmed the report's outbox
concern and uncovered three additional sync bugs:

1.  **Outbox wipe race (`Confirmed`):** `syncNow()` calls
    `_db.syncDao.clearOutbox()` unconditionally after pushing. Any local
    mutation enqueued while `syncNow()` is awaiting network I/O is
    erased from the outbox without being uploaded.
2.  **Full-table pull on every sync (`Newly Discovered`):**
    `_fetchTable()` downloads **100% of all 9 remote tables** (paginated
    in batches of 1,000) on every single `syncNow()`, without an
    incremental `updated_at > lastSyncAt` cursor. This creates growing
    latency, mobile data consumption, and Supabase egress long before
    50,000 transactions.
3.  **In-flight local overwrite race (`Newly Discovered`):** Local rows
    are read into memory before remote pull/merge, and `toPull` rows are
    applied via `insertOnConflictUpdate` afterwards. A user edit saved
    while a sync request is in flight can be overwritten by the stale
    in-memory snapshot or older remote row.
4.  **Timestamp-tie divergence (`Newly Discovered`):** `SyncMerger.merge`
    selects remote when `r.updatedAt` is equal to `existing.updatedAt`
    (`!r.updatedAt.isBefore(existing.updatedAt)`), whereas
    `SupabaseSyncService._diffToApply` only flags rows where
    `m.updatedAt.isAfter(existing.updatedAt)`. If local and remote share
    an exact timestamp with different payloads, neither side applies the
    change and devices stay diverged.
5.  **No retry/backoff (`Confirmed`):** `SyncScheduler` provides a 5s
    debounce and reconnect flush, but failed sync rounds do not retry
    with bounded exponential backoff.

**Recommended fixes**

-   Track outbox entries by row ID or sequence watermark and delete only
    the exact entries included in the completed upload batch.
-   Guard local merge/apply against concurrent local writes (re-check
    local `updatedAt` inside the Drift write transaction, or serialize
    writes/sync).
-   Resolve `updatedAt` ties deterministically (e.g., payload hash or
    tie-breaker comparison so `toPull` / `toPush` stay consistent with
    `SyncMerger`).
-   Add incremental pulls keyed on a per-table/global server
    `updated_at` watermark (with periodic or schema-upgrade full
    re-sync fallback).
-   Add bounded exponential backoff retries in `SyncScheduler` and two-device
    integration tests against a test Supabase project.

### 3.5 Make recurring auto-logging transactional and idempotent (`Confirmed High-Severity Defect`)

`RecurringDao.processAutoLogDueRules`
(`lib/data/database/daos/recurring_dao.dart`) loops through due cycles
(up to 12 catch-up cycles), calls `db.transactionsDao.upsert(...)` with
a fresh random `Uuid().v4()` **outside** a database transaction, and
updates `nextDueDate` on the `RecurringRules` row only after the loop
finishes.

-   **Impact:** A crash/app kill mid-loop, concurrent invocation, or
    **two synced devices** both running `processAutoLogDueRules` for the
    same due date will insert duplicate transactions with different
    UUIDs that `SyncMerger` will keep side by side.

**Recommendation**

-   Wrap each rule's catch-up loop and `nextDueDate` update inside a
    single Drift `transaction(...)` with an idempotency/re-entry guard.
-   Generate a deterministic UUID (e.g., UUID v5 / SHA-based deterministic
    ID from `rule.id + scheduledDueDate`) for auto-logged transactions so
    retries and multi-device sync converge to a single row.

### 3.6 Tighten Excel backup validation and format versioning (`Partially Addressed — Real Gap Remains`)

Inspection of `ExcelBackupService`
(`lib/data/export/excel_backup_service.dart`) clarifies the actual risk:

-   **Already solid:** `importWorkbook()` already executes all table
    inserts/updates inside a single `db.transaction(...)`, so SQLite
    commits atomically.
-   **Real remaining gap:** `_parseInternal()` logs invalid rows to
    `parsed.errors` and continues parsing, and `importWorkbook()` still
    applies the remaining valid rows even when `parsed.errors` is
    non-empty. A corrupted or partially invalid workbook can silently drop
    transactions and break account balances.
-   **Missing versioning:** Exported 9-sheet workbooks have no `Metadata`
    sheet or backup `schemaVersion`.

**Recommendation**

-   Fail closed in `importWorkbook()` whenever `parsed.errors` is
    non-empty (abort before mutating the database, or require explicit
    user confirmation for partial recovery).
-   Add a `Metadata` sheet containing `formatVersion`, `dbSchemaVersion`,
    `exportedAtUtc`, and row checksums/counts.
-   Keep encrypted backup files as a Phase 4 capability.

### 3.7 Strengthen app-lock security practically (`Confirmed — Reprioritized`)

`AppLockService` (`lib/data/security/app_lock_service.dart`) enforces a
strict 4-digit PIN (`^\d{4}$`) stored as a single-round salted SHA-256
hash in `FlutterSecureStorage`, paired with `AppLockGate`
(`lib/presentation/widgets/app_lock_gate.dart`).

-   **Nuance:** For a 4-digit PIN (only 10,000 possible combinations),
    replacing SHA-256 with PBKDF2/Argon2 alone provides minimal protection
    against offline brute force if secure storage is ever extracted.
-   **Higher-impact priorities:**
    1.  Enforce failed-attempt throttling / exponential lockout in
        `AppLockGate` / `AppLockService`.
    2.  Support configurable 6-digit PINs or alphanumeric passphrases.
    3.  Hide sensitive balances in the Android/iOS app switcher
        (`FLAG_SECURE` / privacy overlay on inactive lifecycle state).
    4.  Upgrade PIN hashing to a slow KDF (e.g., PBKDF2-HMAC-SHA256)
        when migrating PIN storage.
    5.  Provide a clear lock-recovery path (e.g., re-authenticate via
        Supabase or reset local lock) without exposing unauthenticated
        data, and evaluate SQLCipher/local DB encryption against the
        target threat model.

### 3.8 Eliminate notification churn and scrub hardcoded strings (`Confirmed Defects`)

-   **Notification churn:** `TakaTrackerApp.build` (`lib/main.dart`)
    listens to `scheduledRemindersProvider` and calls
    `ReminderNotificationService.syncReminders`
    (`lib/data/notifications/reminder_notification_service.dart`), which
    calls `cancelAll()` and reschedules every notification on each
    emission.
-   **Hardcoded copy & seed values:**
    -   `AssumptionsScreen`
        (`lib/presentation/screens/more/assumptions_screen.dart`)
        contains hardcoded English body copy and hardcoded starter seed
        values (`"Both ৳8,000 (Meghna) and ৳4,920 (bKash)..."`) visible in
        production UI even after users customize or delete those loans.
    -   `ReminderNotificationService` and `AccountLedgerScreen` also
        contain hardcoded English notification strings, dialog titles,
        and snackbars that bypass `AppLocalizations`.

**Recommendation**

-   Diff active vs. desired `ScheduledReminder` sets (only cancel removed
    IDs and reschedule changed triggers/payloads).
-   Remove seed-specific numbers from `AssumptionsScreen` and move all
    remaining hardcoded strings in UI and notifications into `app_en.arb`
    and `app_bn.arb`.

### 3.9 Credit-card statement accounting (`Feature Expansion — Moved to Phase 3`)

The current schema models card `creditLimit`, `billingDay`, `dueDay`, and
negative `openingBalance` (`Accounts` / `AccountCalculator`), with card
payments handled as transfers. A complete statement model would add:

-   Current balance vs. last statement balance vs. remaining payable on
    current statement.
-   Unbilled transactions since the last statement closing date.
-   Minimum payment due, statement due date, partial statement payments,
    and optional interest/late fees, while preserving transfer neutrality
    in reports.

**Roadmap decision:** Do **not** keep full statement-cycle accounting in
Phase 1. Building statement snapshots, cycle closing jobs, and minimum
due tracking is a distinct feature subsystem that would delay critical
data-integrity and sync fixes. Keep Phase 1 focused on correctness;
deliver full credit-card statement accounting in Phase 3.

------------------------------------------------------------------------

## 4. Product improvements

**Scope discipline note:** Below is a broad backlog of product ideas. Do
not attempt to ship all of them simultaneously—prioritize the few
high-leverage additions (Explainable Safe to Spend, Partial Pabo/Dibo
settlements, Financial Calendar, Global Search, and Split Transactions)
that fit daily Bangladesh workflows without bloating the schema or UI.

### 4.1 Transaction management

Potential additions:

-   Split transactions across multiple categories (sum of splits must
    equal parent amount in integer paisa).
-   Merchant/payee field and multiple tags.
-   Receipt or invoice attachments.
-   Reusable transaction templates.
-   Duplicate detection during manual entry and CSV statement import.
-   Partial refunds and linked refund records.
-   Saved filters and stronger search.

### 4.2 Partial Pabo/Dibo settlements

Currently `Ious` (`lib/data/database/daos/ious_dao.dart`) supports
paid/unpaid status (`isPaid`, `paidDate`). Supporting partial
settlements against a single IOU would match real-world informal lending
in Bangladesh:

-   Original amount, settled amount so far, and remaining amount (derived
    in integer paisa, preventing unintended negative balances).
-   Individual settlement dates, accounts, and notes/references.

### 4.3 Financial calendar

Unify existing scheduled items into one calendar view without building
separate subsystems:

-   Salary dates, loan EMI due dates, credit-card payment dates, rent
    and utility bills, subscriptions, savings contributions, Pabo/Dibo
    due dates, and user reminders.

### 4.4 Subscription manager

Layer subscription metadata (provider, plan, billing frequency, trial
expiry, active/paused/cancelled state, monthly/annual summary) on top of
existing `RecurringRules` rather than duplicating scheduling logic.

### 4.5 Savings goals and emergency fund planning

Enhance savings goals with contribution history, milestones, priority,
planned monthly contribution, and an optional emergency-fund target
estimator (clearly labeled as a planning estimate, not financial advice).

### 4.6 Offline financial insights

Use deterministic, explainable rules (e.g., month-over-month category
changes, upcoming weekly dues, savings pace vs. target date, budget
overruns) with visible underlying numbers and comparison periods.

### 4.7 Bangladesh-specific opportunities

-   Better bKash and Nagad CSV statement mapping and MFS fee/reference
    tracking.
-   Utility bill reminders, salary breakdowns, and shared household
    expense tracking.
-   Optional Ramadan/Eid budget templates and Zakat calculation with
    explicit methodology/assumptions.
-   Bangla voice entry only if reliable and privacy-preserving.
-   Do not assume private bank or MFS API access; rely on user-supplied
    statements and supported exports.

------------------------------------------------------------------------

## 5. UX and navigation recommendations

### Dashboard

Consider prioritizing:

1.  Net Position, with a clear definition and formula link.
2.  Safe to Spend, with a "how this is calculated" breakdown sheet.
3.  Income versus expenses for the selected period.
4.  Upcoming payments.
5.  Budget progress.
6.  Recent transactions and short evidence-based insights.

Keep Quick Add immediately accessible.

### Transaction entry

-   Remember last-used category and account where appropriate.
-   Validate amounts and account combinations before saving.
-   Make transfer, card payment, and refund semantics clear.
-   Avoid silently changing a user's selected date or account.

### Search

Global search across transactions, accounts, categories, loans, savings
goals, IOUs, and recurring items.

### Accessibility and localization

-   Audit every screen and service for hardcoded English strings and seed
    copy.
-   Verify long Bangla labels, text scaling, and both numeral modes.
-   Verify date and month boundaries in `Asia/Dhaka`.
-   Ensure charts and status badges include non-color labels.

------------------------------------------------------------------------

## 6. Engineering reliability checklist

### Financial calculations

-   [x] Use integer paisa for all persisted and calculated monetary
    values (verified across Drift tables, calculators, and XLSX export).
-   [x] Exclude transfers from income/expense totals in reports
    (verified in `ReportCalculator`).
-   [ ] Fix `RecurringCalculator.upcomingBillsAmount` to count all weekly
    occurrences inside the 30-day window.
-   [ ] Fix `DashboardCalculator.emiDueWithin` to include multiple overdue
    installments.
-   [ ] Separate loan principal from future installment commitments and
    support amount-aware/multi-installment `debtPayment` tracking.
-   [ ] Replace `openingBalance` reconciliation mutation with dated
    balance-adjustment events so historical `netWorthTrend` stays intact.
-   [ ] Update `AccountLedgerScreen` to use UUID-first transaction
    filtering.
-   [ ] Test rounding/parsing at half-paisa boundaries, negative balances,
    refunds, and overpayments.

### Database and migrations

-   [x] Enforce `PRAGMA foreign_keys = ON` on DB open (`AppDatabase`).
-   [ ] Test every supported migration path (`v1 → v2 → v3` and future
    versions) with realistic data.
-   [ ] Verify archive, delete, and restore semantics and preserve
    audit-relevant historical data.
-   [ ] Benchmark and index large ledgers (50,000+ transactions).

### Recurring transactions and reminders

-   [ ] Wrap `RecurringDao.processAutoLogDueRules` in a DB transaction
    and use deterministic IDs (`ruleId + dueDate`) so restarts and
    multi-device sync cannot double-post.
-   [ ] Test missed cycles, catch-up limits, and `Asia/Dhaka` date
    boundaries.
-   [ ] Diff reminders in `ReminderNotificationService.syncReminders`
    instead of calling `cancelAll()` on every state emission, and
    localize notification strings.

### Sync

-   [ ] Acknowledge only uploaded outbox entries/watermarks instead of
    unconditional `clearOutbox()`.
-   [ ] Add incremental `updated_at` pulls instead of downloading all 9
    tables in full on every `syncNow()`.
-   [ ] Protect against in-flight local edit overwrites during sync apply.
-   [ ] Make `SyncMerger` and `_diffToApply` agree on exact `updatedAt`
    timestamp ties.
-   [ ] Add bounded exponential backoff retries in `SyncScheduler`.
-   [ ] Test concurrent edits, deletion tombstones, account switching,
    and RLS policies against a test Supabase project.

### Backup and import

-   [x] Execute `ExcelBackupService.importWorkbook` inside a single DB
    transaction.
-   [ ] Fail closed (reject or require explicit override) when
    `_parseInternal` records row errors instead of silently importing a
    partial backup.
-   [ ] Add a `Metadata` sheet with backup `formatVersion` and schema
    version.
-   [ ] Detect duplicate CSV statement imports and test malformed/old
    workbooks.
-   [ ] Evaluate encrypted backups for sensitive financial data.

### Localization and UI

-   [x] Maintain English and Bangla ARB key parity.
-   [ ] Remove hardcoded English and seed-data copy (`AssumptionsScreen`,
    `AccountLedgerScreen`, `ReminderNotificationService`, and full screen
    audit).
-   [ ] Test Bangla numerals, South-Asian grouping, small phones, tablets,
    desktop widths, text scaling, and accessibility labels.

### Security & release engineering

-   [ ] Add PIN failed-attempt lockout/backoff, configurable 6-digit PIN,
    `FLAG_SECURE` app-switcher protection, and KDF upgrade in
    `AppLockService` / `AppLockGate`.
-   [ ] Run `dart format`, `flutter analyze`, full automated test suite,
    and release APK smoke tests on physical Android devices in CI.

------------------------------------------------------------------------

## 7. Recommended delivery roadmap

### Phase 1A --- Critical data-integrity & sync fixes

**Goal:** eliminate confirmed data-loss, duplicate-posting, and history
corruption risks before adding features.

1.  Make `RecurringDao.processAutoLogDueRules` transactional and
    idempotent using deterministic IDs (`ruleId + dueDate`).
2.  Fix `SupabaseSyncService` and `SyncScheduler`: ID/watermark-based
    outbox acknowledgement, incremental `updated_at` pulls, in-flight
    edit protection, deterministic tie-breaking, and bounded exponential
    backoff.
3.  Replace `openingBalance` mutation in `AccountLedgerScreen._reconcile`
    with dated balance-adjustment events and switch `AccountLedgerScreen`
    to UUID-first filtering.
4.  Fix `RecurringCalculator.upcomingBillsAmount` (multiple weekly
    occurrences in 30 days) and `DashboardCalculator.emiDueWithin`
    (multiple overdue EMIs).
5.  Make `ExcelBackupService.importWorkbook` fail closed on parse errors
    and add a versioned `Metadata` sheet.

**Exit criteria:** zero duplicate recurring posts across crashes/sync,
incremental + race-safe sync verified with concurrency tests, immutable
historical Net Worth across reconciliations, accurate 30-day bill/EMI
deductions, and fail-closed backup restores.

### Phase 1B --- Transparency, security, notifications & l10n polish

**Goal:** make calculations explainable, notifications quiet, security
practical, and Bangla localization complete.

1.  Add "How this is calculated" breakdown sheets for Net Position and
    Safe to Spend; separate loan principal vs. future commitments and
    fix partial/multi-installment `debtPayment` handling.
2.  Diff reminders in `ReminderNotificationService` instead of calling
    `cancelAll()`, and localize reminder text.
3.  Remove hardcoded seed-data copy in `AssumptionsScreen` and complete
    the English/Bangla localization audit across all screens.
4.  Add failed-attempt lockout, configurable 6-digit PIN / passphrase,
    `FLAG_SECURE` app-switcher privacy, and slow KDF PIN hashing.

### Phase 2 --- Everyday usability (focused Bangladesh-first set)

**Goal:** reduce daily tracking friction with high-ROI, low-bloat
features.

1.  Partial Pabo/Dibo settlements.
2.  Financial calendar (reusing existing loans, cards, recurring rules,
    and IOUs).
3.  Global search across transactions, accounts, categories, loans,
    goals, and IOUs.
4.  Split transactions across multiple categories.
5.  Custom report date ranges and budget rollover options.

### Phase 3 --- Credit-card statements & explainable insights

**Goal:** deepen card accounting and proactive offline planning.

1.  Full credit-card statement accounting (statement vs. unbilled
    balances, minimum due, partial statement payments, optional
    interest/fees, preserving transfer neutrality).
2.  Offline deterministic rule-based insights with transparent evidence.
3.  7-, 30-, and 90-day predictive cash-flow view.
4.  Emergency-fund planner and savings-goal pace/milestones.
5.  Subscription manager layered on `RecurringRules`.

### Phase 4 --- Advanced capabilities

**Goal:** add external integrations, encrypted backups, and specialized
workflows.

1.  Encrypted cloud/local backups.
2.  Improved bKash, Nagad, and bank statement import mapping with
    duplicate detection.
3.  Receipt/invoice attachments.
4.  Optional shared household finances, Ramadan/Eid budget templates,
    Zakat helper with explicit methodology, Bangla voice entry, and
    privacy-gated AI explanations.

------------------------------------------------------------------------

## 8. Five differentiating features worth prioritizing

1.  **Predictive cash flow:** a transparent 7-, 30- and 90-day view
    using known balances, recurring items, and due dates.
2.  **Offline-first insights:** useful explanations that work without
    sending financial data to a server.
3.  **Unified financial overview:** cash, bank, MFS, cards, loans,
    savings, and IOUs presented with consistent definitions.
4.  **Financial calendar:** one place to see upcoming money events.
5.  **Explainable financial health indicators:** clear inputs and
    formulas rather than an opaque score.

These should follow Phase 1A/1B reliability work, not replace it.

------------------------------------------------------------------------

## 9. Suggested success metrics

Track product quality with measurable outcomes:

  -----------------------------------------------------------------------
  Area                                Suggested metric
  ----------------------------------- -----------------------------------
  Financial correctness               All critical calculator edge cases
                                      (weekly recurring, overdue EMIs,
                                      reconciliations, partial payments)
                                      covered by automated tests

  Sync reliability                    Incremental sync + recovery from
                                      concurrent edits, tie-breakers, and
                                      in-flight mutations verified

  Data safety                         Fail-closed validation and restore
                                      tests pass across supported backup
                                      versions

  Recurring automation                Zero duplicate postings across
                                      crash/restart and two-device sync
                                      tests

  Localization                        Zero missing keys or hardcoded
                                      English/seed-data user strings

  Performance                         Responsive ledger browsing and sync
                                      with 50,000+ transactions

  Usability                           Users can inspect exact inputs for
                                      Net Position and Safe to Spend

  Release quality                     `dart format`, `flutter analyze`,
                                      tests, and release APK smoke tests
                                      pass in CI
  -----------------------------------------------------------------------

Set numeric targets only after measuring the current baseline.

------------------------------------------------------------------------

## 10. Final recommendation

Taka Tracker already has a strong offline-first architecture, integer
paisa accounting, local-language support, and comprehensive personal
finance domain coverage.

The immediate priority is **Phase 1A & 1B**: close the verified code
gaps in recurring auto-logging, sync concurrency/incremental pulls,
historical reconciliation, 30-day bill math, fail-closed Excel restores,
app-lock hardening, and localization. Once those trust guarantees are
locked in with regression tests, expand with Partial Pabo/Dibo
settlements, the Financial Calendar, Global Search, and Split
Transactions.

------------------------------------------------------------------------

## Appendix A --- Commands from the supplied application report

``` bash
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk --release
```

Supabase configuration is documented through compile-time defines:

``` bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable_key>
```

## Appendix B --- Review scope & verification boundary

This updated document combines the architecture in
`APPLICATION_REPORT.md` with direct static inspection of the current
Dart source files across `lib/domain/`, `lib/data/`, and
`lib/presentation/`. It is **not** a live penetration test, runtime
two-device Supabase integration run, or physical-device performance
benchmark; runtime fixes and migrations should be verified with automated
tests and device smoke testing as part of Phase 1A/1B execution.
