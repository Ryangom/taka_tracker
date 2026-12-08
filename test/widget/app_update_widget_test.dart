import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/update/app_update_service.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/home/home_screen.dart';
import 'package:taka_tracker/presentation/screens/more/more_screen.dart';
import 'package:taka_tracker/presentation/screens/more/settings_screen.dart';
import 'package:taka_tracker/presentation/widgets/app_update_dialog.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(
    this._apkSize, {
    this.failWithError = false,
    this.tagName = 'v0.2.0+2',
  });

  final int _apkSize;
  final bool failWithError;
  final String tagName;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (failWithError) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'Network unreachable',
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'tag_name': tagName,
        'name': 'Taka Tracker $tagName',
        'body': 'Improved reports and bug fixes.',
        'draft': false,
        'prerelease': false,
        'assets': [
          {
            'name': 'taka_tracker-$tagName-release.apk',
            'browser_download_url':
                'https://github.com/Ryangom/taka_tracker/releases/download/$tagName/taka_tracker-$tagName-release.apk',
            'size': _apkSize,
          },
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeUpdatePlatform implements AppUpdatePlatform {
  _FakeUpdatePlatform({
    this.canInstall = true,
    this.apkMetadata,
  });

  final bool canInstall;
  final ApkMetadata? apkMetadata;
  final List<String> installedPaths = [];
  int openSettingsCalls = 0;

  @override
  bool get isAndroid => true;

  @override
  Future<AppVersion?> getInstalledVersion() async =>
      AppVersion.tryParse('0.1.0+1');

  @override
  Future<ApkMetadata?> getApkMetadata(String filePath) async => apkMetadata;

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<void> installApk(String filePath) async {
    installedPaths.add(filePath);
  }

  @override
  Future<Directory> getUpdatesCacheDirectory() async => Directory.systemTemp;
}

class _ControllableUpdateService extends AppUpdateService {
  _ControllableUpdateService({
    required super.dio,
    required super.platform,
    this.downloadGate,
  });

  final Completer<void>? downloadGate;
  int clearCachedApksCalls = 0;

  @override
  Future<void> clearCachedApks() async {
    clearCachedApksCalls++;
  }

  @override
  Future<String> downloadApk(
    AppReleaseInfo release, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    onProgress?.call(release.apkSizeBytes ~/ 2, release.apkSizeBytes);
    if (downloadGate != null) {
      await downloadGate!.future;
    }
    onProgress?.call(release.apkSizeBytes, release.apkSizeBytes);
    return '/cache/updates/${release.apkName}';
  }
}

void main() {
  const apkSize = 1024 * 1024; // 1.0 MB

  _ControllableUpdateService buildService(
    _FakeUpdatePlatform platform, {
    Completer<void>? downloadGate,
    bool failWithError = false,
    String tagName = 'v0.2.0+2',
  }) {
    final dio = Dio()
      ..httpClientAdapter = _FakeHttpClientAdapter(
        apkSize,
        failWithError: failWithError,
        tagName: tagName,
      );
    return _ControllableUpdateService(
      dio: dio,
      platform: platform,
      downloadGate: downloadGate,
    );
  }

  testWidgets(
    'SettingsScreen Check for Updates opens dialog, shows progress, and installs APK',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final platform = _FakeUpdatePlatform();
      final downloadGate = Completer<void>();
      final service = buildService(platform, downloadGate: downloadGate);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            currentUserProvider.overrideWithValue(null),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Check for Updates'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Current version: v0.1.0+1'), findsOneWidget);

      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();

      expect(find.text('Update Available'), findsOneWidget);
      expect(find.text('v0.1.0+1 → v0.2.0+2'), findsOneWidget);
      expect(find.text('Improved reports and bug fixes.'), findsOneWidget);

      await tester.tap(find.text('Update Now'));
      await tester.pump();

      expect(find.text('Downloading update…'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      downloadGate.complete();
      await tester.pumpAndSettle();

      expect(platform.installedPaths, ['/cache/updates/taka_tracker-v0.2.0+2-release.apk']);
      expect(find.text('Install'), findsOneWidget);
    },
  );

  testWidgets(
    'AppUpdateDialog Skip this version persists dismissedUpdateTag',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final platform = _FakeUpdatePlatform();
      final service = buildService(platform);
      final release = AppReleaseInfo(
        tagName: 'v0.2.0+2',
        title: 'v0.2.0',
        releaseNotes: 'Bug fixes',
        version: AppVersion.tryParse('0.2.0+2')!,
        apkName: 'taka_tracker-v0.2.0+2-release.apk',
        apkDownloadUrl: 'https://example.com/app.apk',
        apkSizeBytes: apkSize,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showAppUpdateDialog(
                    context,
                    release: release,
                    installedVersion: AppVersion.tryParse('0.1.0+1'),
                    allowSkip: true,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip this version'));
      await tester.pumpAndSettle();

      expect(find.text('Update Available'), findsNothing);
      expect(await db.settingsDao.get('dismissedUpdateTag'), 'v0.2.0+2');
    },
  );

  testWidgets(
    'HomeScreen auto-checks on launch and shows Update Available dialog',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final service = buildService(_FakeUpdatePlatform());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            currentUserProvider.overrideWithValue(null),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update Available'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeScreen suppresses auto-prompt when version tag was already dismissed',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await db.settingsDao
          .put('dismissedUpdateTag', 'v0.2.0+2', queueOutbox: false);
      final service = buildService(_FakeUpdatePlatform());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            currentUserProvider.overrideWithValue(null),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update Available'), findsNothing);
    },
  );

  test(
    'Second auto-check in same session does not re-return updateAvailable',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final service = buildService(_FakeUpdatePlatform());

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          appUpdateServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      final first = await container
          .read(appUpdateControllerProvider.notifier)
          .checkForUpdate(manual: false);
      expect(first.status, UpdateCheckStatus.updateAvailable);

      final second = await container
          .read(appUpdateControllerProvider.notifier)
          .checkForUpdate(manual: false);
      expect(second.status, UpdateCheckStatus.upToDate);
    },
  );

  test(
    'Network error on auto-check does not persist lastUpdateCheckAt cooldown',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final service = buildService(_FakeUpdatePlatform(), failWithError: true);

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          appUpdateServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      final result = await container
          .read(appUpdateControllerProvider.notifier)
          .checkForUpdate(manual: false);
      expect(result.status, UpdateCheckStatus.error);
      expect(await db.settingsDao.get('lastUpdateCheckAt'), isNull);
    },
  );

  testWidgets(
    'AppUpdateDialog shows Open Settings when install permission is missing',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final platform = _FakeUpdatePlatform(canInstall: false);
      final service = buildService(platform);
      final release = AppReleaseInfo(
        tagName: 'v0.2.0+2',
        title: 'v0.2.0',
        releaseNotes: 'Bug fixes',
        version: AppVersion.tryParse('0.2.0+2')!,
        apkName: 'taka_tracker-v0.2.0+2-release.apk',
        apkDownloadUrl: 'https://example.com/app.apk',
        apkSizeBytes: apkSize,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showAppUpdateDialog(
                    context,
                    release: release,
                    installedVersion: AppVersion.tryParse('0.1.0+1'),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Now'));
      await tester.pumpAndSettle();

      expect(platform.installedPaths, isEmpty);
      expect(find.text('Open Settings'), findsOneWidget);
      expect(
        find.text(
          'Allow Taka Tracker to install updates in Android settings, then return here to continue.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Open Settings'));
      await tester.pump();
      expect(platform.openSettingsCalls, 1);
    },
  );

  testWidgets(
    'AppUpdateDialog marks release already installed and skips installer when APK build is not newer',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final platform = _FakeUpdatePlatform(
        apkMetadata: ApkMetadata(
          packageName: 'com.takatracker.app',
          version: AppVersion.tryParse('0.1.0+1')!,
        ),
      );
      final service = buildService(platform);
      final release = AppReleaseInfo(
        tagName: 'v0.2.0+1',
        title: 'v0.2.0',
        releaseNotes: 'Bug fixes',
        version: AppVersion.tryParse('0.2.0+1')!,
        apkName: 'taka_tracker-v0.2.0+1-release.apk',
        apkDownloadUrl: 'https://example.com/app.apk',
        apkSizeBytes: apkSize,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showAppUpdateDialog(
                    context,
                    release: release,
                    installedVersion: AppVersion.tryParse('0.1.0+1'),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update Now'));
      await tester.pumpAndSettle();

      expect(platform.installedPaths, isEmpty);
      expect(
        find.text('This build is already installed on your device.'),
        findsOneWidget,
      );
      expect(service.clearCachedApksCalls, 1);
      expect(await db.settingsDao.get('dismissedUpdateTag'), 'v0.2.0+1');
    },
  );

  testWidgets(
    'MoreScreen Check for Updates shows up-to-date SnackBar when already on latest release',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final service = buildService(
        _FakeUpdatePlatform(),
        tagName: 'v0.1.0+1',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            currentUserProvider.overrideWithValue(null),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(home: MoreScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Check for Updates'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();

      expect(
        find.text("You're on the latest version (v0.1.0+1)."),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MoreScreen Check for Updates opens update dialog and installs when newer release exists',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final platform = _FakeUpdatePlatform();
      final service = buildService(platform, tagName: 'v0.2.0+2');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            currentUserProvider.overrideWithValue(null),
            appUpdateServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(home: MoreScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Check for Updates'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Check for Updates'));
      await tester.pumpAndSettle();

      expect(find.text('Update Available'), findsOneWidget);
      await tester.tap(find.text('Update Now'));
      await tester.pumpAndSettle();

      expect(
        platform.installedPaths,
        ['/cache/updates/taka_tracker-v0.2.0+2-release.apk'],
      );
    },
  );
}
