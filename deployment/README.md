# Taka Tracker — One-Click Release Deployment

## 1-Click Release (Windows)

Double-click **`release.bat`** (in `deployment\release.bat`) to run the full release pipeline:

1. Verifies `flutter`, `git`, and authenticated `gh` (GitHub CLI).
2. Checks git working tree cleanliness.
3. Suggests the next `MAJOR.MINOR.(PATCH+1)+(BUILD+1)` version (enforces `BUILD > current` and unused tag `v...`).
4. Generates release notes from commits since the last tag (editable before proceeding).
5. Bumps `pubspec.yaml`, runs `flutter pub get`, `flutter analyze`, and `flutter test` (automatically rolls back `pubspec.yaml` on failure).
6. Builds `build\app\outputs\flutter-apk\taka_tracker-vX.Y.Z+N-release.apk`.
7. Commits `pubspec.yaml`, creates tag `vX.Y.Z+N`, and pushes `HEAD` + tags to `origin`.
8. Publishes the GitHub Release via `gh release create` and verifies `releases/latest`.

## Optional CLI Flags

```powershell
# Fully non-interactive release using next patch+build & commit notes
deployment\release.bat -Auto

# Explicit version and release notes
deployment\release.bat -Version 0.2.0+4 -Notes "- Added new report filters"

# Dry run (validates tools, version bump, tag uniqueness, and notes without changing anything)
deployment\release.bat -DryRun -Auto

# Skip flutter test or allow dirty working tree
deployment\release.bat -SkipTests -AllowDirty
```
