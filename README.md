# Taka Tracker

A personal finance manager for Bangladesh (BDT ৳). Local-first with optional
personal OneDrive sync.

> **Status: Phase 1 complete.** Project scaffold, theme, navigation, drift
> schema, seed data, pure domain calculators and unit tests are in place.
> Phases 2–5 (Quick Add UX, Loans/Savings/Budget/Reports, OneDrive sync,
> export/polish) follow this plan.

## Stack

- Flutter stable (Dart 3, null-safe), Android-first, iOS-ready.
- Riverpod 2 (state), go_router (nav), drift + sqlite3_flutter_libs (DB).
- dio (Microsoft Graph drive file calls), flutter_appauth + flutter_secure_storage
  (personal-Microsoft-account auth, PKCE).
- fl_chart, intl, excel, pdf + printing + share_plus.
- flutter_local_notifications + timezone (EMI reminders).
- Freezed / json_serializable (optional, on demand).

## Project layout

```
lib/
  app/                  theme, router, secrets (gitignored)
  data/
    database/           drift schema, DAOs, AppDatabase
    seed/               seed snapshot (22 Nov 2026)
    onesync/            pure sync merge logic (Phase 4 wires transport)
  domain/
    entities/           TxnView, AccountView, LoanView, SavingsGoalView, …
    calculators/        pure, unit-tested business logic
  presentation/
    screens/            home, transactions, plan, more, quick_add
    widgets/            scaffold_with_nav (bottom nav + center FAB)
    providers.dart      Riverpod providers tying DB → domain → UI
test/
  domain/               calculator + validator unit tests
  widget/               Quick Add widget test
  golden/               Dashboard golden test (Phase 1: palette swatch)
```

## Build & run

> The Linux sandbox used to scaffold this project does not have the Flutter
> SDK installed. Run these commands on your dev machine.

1. Install Flutter stable (`>=3.19.0`): <https://docs.flutter.dev/get-started>.
2. `flutter create . --org com.takatracker --platforms=android,ios` *only if*
   you want to regenerate the `android/` and `ios/` platform folders — the
   `android/` folder here is already configured for the appauth redirect.
3. `flutter pub get`
4. Generate drift / freezed code:
   `dart run build_runner build --delete-conflicting-outputs`
5. `cp lib/app/secrets.example.dart lib/app/secrets.dart`
   and fill in your Azure values (see "Azure app registration" below).
6. `flutter analyze` — should be clean.
7. `flutter test` — runs all unit + widget + golden tests.
8. `flutter run` (debug) or `flutter build apk --release`.

### Required Azure values (Phase 4 uses these; Phase 1 does not)

`lib/app/secrets.dart` (gitignored):
- `azureClientId` — Application (client) ID from the Azure portal.
- `azureRedirectUri` — `msauth://com.takatracker.app/<signature-hash>`.

## Azure app registration (click-by-click) — Phase 4

> The brief requires personal OneDrive (consumer Microsoft account) sync.
> Microsoft's Excel workbook REST endpoints are **not supported** for personal
> accounts, so we use only the plain Graph drive FILE endpoints with the
> `Files.ReadWrite.AppFolder` scope.

1. Sign in to <https://portal.azure.com> with any Microsoft account.
2. **Microsoft Entra ID → App registrations → New registration.**
3. Name: `Taka Tracker`. Supported account types: **Personal Microsoft
   accounts only** (or "Accounts in any organizational directory and personal
   Microsoft accounts" — both work; personal-only is narrower).
4. Redirect URI: **Mobile and desktop applications** → Add URI:
   `msauth://com.takatracker.app/<signature-hash>`.
   To get the signature hash:
   ```
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey \
     -storepass android -keypass android | grep SHA1
   ```
   Then URL-encode the SHA1 (e.g. `AB:CD:..` → `AB%3ACD%3A..`) and paste as
   `msauth://com.takatracker.app/AB%3ACD%3A..`.
5. **Certificates & secrets**: leave empty — public client, no secret.
6. **API permissions → Add a permission → Microsoft Graph → Delegated**:
   - `Files.ReadWrite.AppFolder`
   - `offline_access`
   - `User.Read`
   - `openid`, `profile` (selected automatically)
   Click **Grant admin consent** (consumer accounts self-consent at runtime).
7. **Authentication → Advanced settings → Allow public client flows → Yes.**
8. Copy the **Application (client) ID** into `lib/app/secrets.dart`.

## How sync works (Phase 4) — brief summary

- Local SQLite (drift) is the runtime source of truth.
- OneDrive holds one file `TakaTracker_Data.xlsx` in the app's own folder
  (`OneDrive/Apps/TakaTracker/`) via the `Files.ReadWrite.AppFolder` scope —
  it never touches the user's other files.
- Transport is **plain Graph drive FILE endpoints** (`GET .../content`,
  `PUT .../content` with `If-Match: <eTag>`), not the workbook REST API.
- Sync algorithm: pull metadata → if eTag unchanged and outbox empty, stop →
  download, parse with `excel` package, merge by id (newest `updatedAt`
  wins, tombstones persist), apply to local DB, write merged workbook, PUT
  with `If-Match`. On `412 Precondition Failed`, re-download, merge, retry
  (max 3 with backoff).
- Triggers: app start, pull-to-refresh, after each save (debounced ~5 s),
  connectivity regained, manual "Sync now".
- Outbox: local pending changes queued when offline; flushed on next sync.
- Backups: last 5 dated `TakaTracker_Backup_YYYY-MM-DD.xlsx`, pruned weekly.
- The app is 100% usable with sync disabled (offline-only) and ships manual
  Export/Import of the same `.xlsx` format as a fallback.

## Known limits

- If the data file is open in Excel on a PC, an upload may fail or conflict —
  sync retries and surfaces a clear message.
- Two devices editing offline are merged per row, last write wins.
- No end-to-end encryption: OneDrive is consumer storage. Don't put secrets in
  notes.

## Assumptions (also surfaced in-app, all editable)

1. Both ৳8,000 (Meghna) and ৳4,920 (bKash) are **monthly** EMIs. If bKash
   ৳4,920 is actually the total over 3 months, change the bKash EMI to ৳1,640.
2. The original Excel file's "Total Expenses" ৳31,132 = 18,212 (card) +
   4,920 (bKash EMI) + 8,000 (Meghna EMI) — i.e. **what falls due next
   cycle**, not historical spending. The app models these correctly as
   debt/card obligations, not expenses.
3. Package name `com.takatracker.app` — change in `pubspec.yaml`,
   `android/app/build.gradle` (applicationId) and the Azure redirect URI
   together if you want a different one.

## Phase 1 verification (run locally)

```
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze           # expect clean
flutter test              # all required tests (a)–(g) + seed sanity check
```

Required tests included:

- (a) ৳250 Cash Expense → Cash = ৳28,750.
- (b) DBBL bill ৳18,212 as Transfer → card = 0, Cash = ৳10,788, expenses 0.
- (c) One Meghna DebtPayment → 11 left, nextDue = 2027-01-08.
- (d) Transfer never changes income/expense totals.
- (e) Status flips to "Due soon" within 7 days.
- (f) Sync merge: newest `updatedAt` wins; deleted rows stay deleted.
- (g) Merge+retry loop converges (idempotent second round).
- Seed-data check: netPosition = -৳99,972.
