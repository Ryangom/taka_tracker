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
import 'package:taka_tracker/presentation/screens/more/settings_screen.dart';
import 'package:taka_tracker/presentation/widgets/app_update_dialog.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._apkSize);

  final int _apkSize;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode({
        'tag_name': 'v0.2.0+2',
        'name': 'Taka Tracker v0.2.0',
        'body': 'Improved reports and bug fixes.',
        'draft': false,
        'prerelease': false,
        'assets': [
          {
            'name': 'taka_tracker-v0.2.0+2-release.apk',
            'browser_download_url':
                'https://github.com/Ryangom/taka_tracker/releases/download/v0.2.0+2/taka_tracker-v0.2.0+2-release.apk',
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
  final List<String> installedPaths = [];

  @override
  bool get isAndroid => true;

  @override
  Future<AppVersion?> getInstalledVersion() async =>
      AppVersion.tryParse('0.1.0+1');

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openUnknownAppSourcesSettings() async => true;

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
  }) {
    final dio = Dio()..httpClientAdapter = _FakeHttpClientAdapter(apkSize);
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
}
