# Taka Tracker — Release & In-App Update Guide

A step-by-step reference for versioning, building, signing, publishing, and verifying Android releases for **Taka Tracker** (`com.takatracker.app`), including how the built-in GitHub Releases in-app updater works.

---

## 1. Quick Release Checklist (TL;DR)

1. **Database & backend:** Apply any new SQL migrations in `supabase/migrations/` to Supabase first; verify Drift migrations if `schemaVersion` in `lib/data/database/database.dart` changed.
2. **Bump version:** Update `version: X.Y.Z+N` in `pubspec.yaml` (always increment `+N`).
3. **Codegen & checks:** Run `flutter pub get`, `flutter gen-l10n`, `dart run build_runner build --delete-conflicting-outputs`, `flutter analyze`, and `flutter test`.
4. **Build release APK:** Run `flutter build apk --release` (produces `build/app/outputs/flutter-apk/taka_tracker-vX.Y.Z+N-release.apk`).
5. **Test upgrade locally:** Install over a prior build via `adb install -r build/app/outputs/flutter-apk/taka_tracker-vX.Y.Z+N-release.apk` and check **Settings → App & Updates**.
6. **Commit, tag, and push:** Commit your release changes, create matching tag `vX.Y.Z+N`, and push commit + tag to `origin`.
7. **Publish GitHub Release:** Create a published (non-draft, non-prerelease) GitHub Release for tag `vX.Y.Z+N` with `taka_tracker-vX.Y.Z+N-release.apk` attached.
8. **Verify live update:** Confirm `https://api.github.com/repos/Ryangom/taka_tracker/releases/latest` returns the new tag + APK asset, and test **Check for Updates** on an older installed build.

---

## 2. How In-App Updates Work

Taka Tracker ships an Android-only in-app updater powered by GitHub Releases:

- **Core logic:** `lib/data/update/app_update_service.dart` (`AppUpdateService`, `AppVersion`)
- **State controller:** `lib/presentation/providers.dart` (`AppUpdateController`)
- **UI dialog & entry points:** `lib/presentation/widgets/app_update_dialog.dart` (`AppUpdateDialog`), `lib/presentation/screens/home/home_screen.dart`, and `lib/presentation/screens/more/settings_screen.dart`
- **Native Android bridge:** `android/app/src/main/kotlin/com/takatracker/app/MainActivity.kt` (`MethodChannel('com.takatracker.app/app_updater')`), `android/app/src/main/AndroidManifest.xml` (`REQUEST_INSTALL_PACKAGES` + `FileProvider` `${applicationId}.apk_installer_provider`), and `android/app/src/main/res/xml/apk_installer_paths.xml` (`updates/` cache directory)

### Runtime Flow

1. **Endpoint queried:** `GET https://api.github.com/repos/Ryangom/taka_tracker/releases/latest`.
2. **Automatic check (`HomeScreen` startup):**
   - Runs at most **once per app session** (`hasAutoCheckedThisSession`).
   - Enforces a **6-hour cooldown** stored locally in `lastUpdateCheckAt`.
   - Respects **"Skip this version"** stored locally in `dismissedUpdateTag`.
3. **Manual check (`Settings → App & Updates → Check for Updates`):**
   - Bypasses session deduplication, the 6-hour cooldown, and `dismissedUpdateTag`.
4. **Release & asset filtering (`AppUpdateService.parseReleaseJson`):**
   - Ignores releases where `draft == true` or `prerelease == true`.
   - Scans release assets for HTTPS URLs ending in `.apk`, preferring filenames containing `release` and **not** containing `debug`.
5. **Download, verification & install:**
   - Downloads the `.apk` into the app's temporary `updates/` directory (reusing a cached file if filename and byte size already match).
   - Verifies that the downloaded file is non-empty and matches GitHub's reported `size` in bytes before renaming from `.tmp`.
   - Launches Android's system package installer via `FileProvider`.

---

## 3. Versioning Rules (`pubspec.yaml` & Git Tags)

Taka Tracker uses standard Flutter/Dart semantic versioning with an integer Android build number:

```yaml
# pubspec.yaml
version: MAJOR.MINOR.PATCH+BUILD_NUMBER
```

- `MAJOR.MINOR.PATCH` becomes Android `versionName` (via `flutter.versionName` in `android/app/build.gradle`).
- `BUILD_NUMBER` becomes Android `versionCode` (via `flutter.versionCode` in `android/app/build.gradle`).

### Rules to Follow Every Release

1. **Always increment `+BUILD_NUMBER`** on every release (Android forbids upgrading an installed app to a lower or equal `versionCode`).
2. **Match the Git/GitHub tag to `pubspec.yaml`:** use `vMAJOR.MINOR.PATCH+BUILD_NUMBER` (for example, `v0.1.1+3` for `version: 0.1.1+3`).
3. **How version comparison works (`AppVersion.isNewerThan`):**
   - Compares `major`, then `minor`, then `patch`, and enforces a strictly greater `buildNumber` (`versionCode`).
   - Installed version is read from Android's `PackageManager` (`versionName` + `versionCode`).
   - Release version is parsed from GitHub's `tag_name` (stripping leading `v`/`V` and any `-prerelease` suffix), falling back to `+<digits>` in the APK asset filename (e.g. `taka_tracker-v0.1.1+3-release.apk`) if the tag omits `+BUILD_NUMBER`.
   - Before invoking the installer, `AppUpdateDialog` verifies the downloaded APK's package name (`com.takatracker.app`) and compiled `versionCode` against the installed build.

> **Important Pitfall — Tag vs. APK Version Mismatch:**  
> Never publish a GitHub Release with a tag newer than the `version:` compiled into its attached APK (for example, tag `v0.1.1+2` containing an APK built with `0.1.0+2`). Even after the user installs that APK, `PackageManager` still reports `0.1.0+2`, so `0.1.1+2.isNewerThan(0.1.0+2)` stays `true` and causes an infinite update prompt loop.

---

## 4. Step-by-Step Release Build Instructions

All commands below assume PowerShell in `d:\CODE\taka_tracker`.

### Step 1: Database & Backend Migrations (If Changed)

- **Supabase Postgres:** Apply any new SQL files in `supabase/migrations/` to your Supabase project **before** publishing the APK so older and newer clients stay compatible with the database schema and RLS policies.
- **Local Drift SQLite:** Currently `schemaVersion` is `4` in `lib/data/database/database.dart`. If you bump `schemaVersion`, add the `MigrationStrategy.onUpgrade` step and verify it with tests in `test/data/schema_migration_and_daos_test.dart`.

### Step 2: Bump Version in `pubspec.yaml`

Update line 4 of `pubspec.yaml` to the next version and incremented build number, for example:

```yaml
# Before
version: 0.1.0+2

# After
version: 0.1.1+3
```

### Step 3: Regenerate Localization & Codegen Files

```powershell
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
```

### Step 4: Run Quality Checks

```powershell
flutter analyze
flutter test
```

Ensure static analysis reports zero issues and all unit, data, widget, and golden tests pass before building.

### Step 5: Build the Release APK

Standard release build (uses defaults in `lib/app/supabase_config.dart`):

```powershell
flutter build apk --release
```

If you need to override Supabase credentials at compile time:

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://<project>.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable_key>
```

**What `android/app/build.gradle` does automatically:**
- Enables R8/ProGuard shrinking (`minifyEnabled true`, `shrinkResources true`) using `android/app/proguard-rules.pro`.
- Uses `android/key.properties` for release signing when present (otherwise falls back to debug signing — see [Section 5](#5-android-release-signing-setup-important-for-updates)).
- Copies the compiled APK to:
  ```text
  build/app/outputs/flutter-apk/taka_tracker-v<versionName>+<versionCode>-release.apk
  ```
  *(Example: `build/app/outputs/flutter-apk/taka_tracker-v0.1.1+3-release.apk`)*

> **Note on Google Play App Bundles (`.aab`):**  
> If publishing to Google Play, use `flutter build appbundle --release`. However, the GitHub Releases in-app updater strictly requires an `.apk` asset — never upload only an `.aab` to a GitHub Release.

### Step 6: Test the Upgrade Locally

Connect an Android device (or emulator) that already has the previous version installed and run an in-place upgrade:

```powershell
adb install -r build/app/outputs/flutter-apk/taka_tracker-v0.1.1+3-release.apk
```

Verify on device:
1. Installation succeeds without uninstalling the previous version (confirms matching signing key and higher `versionCode`).
2. Existing local SQLite data and auth session remain intact.
3. **Services → Settings → App & Updates** displays `Current version: v0.1.1+3`.

### Step 7: Commit, Tag, and Push

```powershell
git status
git add pubspec.yaml # plus any other release changes
git commit -m "chore(release): bump version to v0.1.1+3"
git tag v0.1.1+3
git push origin HEAD --tags
```

### Step 8: Publish the GitHub Release

#### Option A: GitHub CLI (`gh`)

Prepare concise release notes (note that `AppUpdateDialog` renders `releaseNotes` as plain `Text`, not rendered Markdown, so plain `- ` bullet lines display cleanly):

```powershell
gh release create v0.1.1+3 `
  build/app/outputs/flutter-apk/taka_tracker-v0.1.1+3-release.apk `
  --title "Taka Tracker v0.1.1+3" `
  --notes "- Summary of change 1`n- Summary of change 2"
```

#### Option B: GitHub Web UI

1. Open `https://github.com/Ryangom/taka_tracker/releases/new`.
2. **Choose a tag:** Select `v0.1.1+3` (must match `pubspec.yaml`).
3. **Release title:** `Taka Tracker v0.1.1+3`.
4. **Describe this release:** Write plain-text `- ` bullet points for the in-app **What's new** dialog.
5. **Attach binaries:** Upload `build/app/outputs/flutter-apk/taka_tracker-v0.1.1+3-release.apk` only (do not attach `-debug.apk`).
6. Keep **Set as the latest release** checked, and leave **Set as a pre-release** and **Save draft** unchecked.
7. Click **Publish release**.

### Step 9: Post-Release Verification

1. Verify GitHub's latest release JSON endpoint in PowerShell:
   ```powershell
   Invoke-RestMethod https://api.github.com/repos/Ryangom/taka_tracker/releases/latest |
     Select-Object tag_name, draft, prerelease, @{N='assets';E={$_.assets.name}}
   ```
   Confirm `tag_name` is `v0.1.1+3`, `draft` and `prerelease` are `False`, and `taka_tracker-v0.1.1+3-release.apk` is listed.
2. On an Android device running an older build, open **Settings → App & Updates → Check for Updates**, verify the update dialog shows the new version + notes, download completes, and the Android installer opens cleanly.

---

## 5. Android Release Signing Setup (Important for Updates)

In `android/app/build.gradle`:
- When `android/key.properties` exists (with a valid `storeFile`), release builds are signed with your release keystore.
- When `android/key.properties` is absent, release builds fall back to `signingConfigs.debug`.

**Why this matters:** Android requires every update APK to be signed with the **exact same certificate** as the installed APK. If the signing key changes, Android rejects the in-app update with a package conflict / "App not installed" error.

### One-Time Keystore Setup

1. Generate a persistent upload/release keystore outside the repository (or in `android/app/`, which is ignored via `*.jks` in `.gitignore`):
   ```powershell
   keytool -genkey -v -keystore android/app/taka-tracker-release.jks `
     -keyalg RSA -keysize 2048 -validity 10000 -alias taka_tracker
   ```
2. Create `android/key.properties` (already gitignored):
   ```properties
   storePassword=<YOUR_STORE_PASSWORD>
   keyPassword=<YOUR_KEY_PASSWORD>
   keyAlias=taka_tracker
   storeFile=taka-tracker-release.jks
   ```
   *(In `android/app/build.gradle`, `file(keystoreProperties['storeFile'])` resolves relative to `android/app/`.)*
3. Back up both the `.jks` file and `android/key.properties` in a secure password manager or encrypted drive. Never commit them to Git.

> **Migration Note (Debug Key → Release Keystore):**  
> If earlier builds were distributed using the debug signing fallback (`android/key.properties` absent), switching to a new release keystore is a one-time breaking signature change. Existing users must back up their data first (**Supabase Sync** or **More → Backup & Export → Export Excel**), uninstall the debug-signed app once, and install the new release-signed APK. All subsequent updates signed with that same release keystore will upgrade seamlessly in place.

---

## 6. Troubleshooting Reference

| Symptom | Likely Cause | Fix |
|---|---|---|
| **Update dialog keeps appearing after installing the new APK** | GitHub Release `tag_name` is newer than the `version:` in `pubspec.yaml` compiled into the APK (e.g., tag `v0.1.1+2` with APK `0.1.0+2`). | Rebuild with `pubspec.yaml` matching the release tag (`0.1.1+2` or higher) and re-upload the release APK. |
| **Android shows "App not installed" / package conflict** | APK is signed with a different keystore than the installed build, or `versionCode` is not greater than the installed `versionCode`. | Build with the same signing keystore and increment `+BUILD_NUMBER` in `pubspec.yaml`. |
| **App says "You're on the latest version" even though a release exists** | Release is marked `draft` or `prerelease`, has no `.apk` asset, tag/APK version is not newer than installed, or user tapped **Skip this version** (for auto-checks). | Publish the release as Latest (non-draft, non-prerelease) with a valid `.apk` asset; use manual check in Settings to bypass skipped versions. |
| **"GitHub rate limit reached. Try again later." (HTTP 403)** | Unauthenticated GitHub API limit (60 requests/hour per IP) exceeded on shared Wi-Fi/NAT. | Wait for the rate-limit window to reset or retry on another network. |
| **Installer does not open or asks for permission** | Android requires per-app permission to install unknown apps (`REQUEST_INSTALL_PACKAGES`). | Grant **Allow from this source** when prompted, then tap **Install** again in the dialog. |
| **Gradle/Kotlin build fails on Windows across drives (`C:` vs `D:`)** | Kotlin incremental cache issue across drives on Windows. | Already mitigated via `kotlin.incremental=false` in `android/gradle.properties`; run `flutter clean` if stale caches persist. |
