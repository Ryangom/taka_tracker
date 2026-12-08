import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taka_tracker/data/update/app_update_service.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requestCount++;
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _FakeAppUpdatePlatform implements AppUpdatePlatform {
  _FakeAppUpdatePlatform({
    this.isAndroid = true,
    this.installedVersion,
    required this.cacheDir,
    this.apkMetadata,
  });

  @override
  final bool isAndroid;

  final AppVersion? installedVersion;
  final Directory cacheDir;
  final ApkMetadata? apkMetadata;
  final List<String> installedPaths = [];

  @override
  Future<AppVersion?> getInstalledVersion() async => installedVersion;

  @override
  Future<ApkMetadata?> getApkMetadata(String filePath) async => apkMetadata;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openUnknownAppSourcesSettings() async => true;

  @override
  Future<void> installApk(String filePath) async {
    installedPaths.add(filePath);
  }

  @override
  Future<Directory> getUpdatesCacheDirectory() async {
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('AppVersion', () {
    test('parses semver tags and compares major/minor/patch and buildNumber',
        () {
      final v101 = AppVersion.tryParse('0.1.0+1')!;
      final v200 = AppVersion.tryParse('v0.2.0')!;
      final v102 = AppVersion.tryParse('v0.1.0+2')!;
      final v100NoBuild = AppVersion.tryParse('v0.1.0')!;
      final v009 = AppVersion.tryParse('v0.0.9+9')!;

      expect(v200.isNewerThan(v101), isTrue);
      expect(v102.isNewerThan(v101), isTrue);
      expect(v100NoBuild.isNewerThan(v101), isFalse);
      expect(v009.isNewerThan(v101), isFalse);
      expect(v101.isNewerThan(v101), isFalse);

      expect(
        AppVersion.extractBuildNumberFromAssetName(
          'taka_tracker-v0.1.0+2-release.apk',
        ),
        2,
      );
      expect(
        AppVersion.tryParse(
          'v0.1.0',
          fallbackBuildNumber: AppVersion.extractBuildNumberFromAssetName(
            'taka_tracker-v0.1.0+2-release.apk',
          ),
        )!
            .isNewerThan(v101),
        isTrue,
      );

      // Same or lower buildNumber (versionCode) is never a newer Android upgrade.
      final installed0102 = AppVersion.tryParse('0.1.0+2')!;
      expect(AppVersion.tryParse('v0.1.1+2')!.isNewerThan(installed0102), isFalse);
      expect(AppVersion.tryParse('v0.2.0+1')!.isNewerThan(installed0102), isFalse);
      expect(AppVersion.tryParse('v0.1.1+3')!.isNewerThan(installed0102), isTrue);
      expect(AppVersion.tryParse('v0.1.0+3')!.isNewerThan(installed0102), isTrue);
    });
  });

  group('AppUpdateService.checkForUpdate', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('taka_update_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('prefers -release.apk over -debug.apk and reports updateAvailable',
        () async {
      final adapter = _FakeHttpClientAdapter((_) async {
        return _jsonResponse({
          'tag_name': 'v0.2.0+2',
          'name': 'Taka Tracker v0.2.0',
          'body': '- Added charts\n- Fixed EMI rounding',
          'draft': false,
          'prerelease': false,
          'published_at': '2026-12-01T10:00:00Z',
          'html_url':
              'https://github.com/Ryangom/taka_tracker/releases/tag/v0.2.0+2',
          'assets': [
            {
              'name': 'taka_tracker-v0.2.0+2-debug.apk',
              'browser_download_url':
                  'https://github.com/Ryangom/taka_tracker/releases/download/v0.2.0+2/taka_tracker-v0.2.0+2-debug.apk',
              'size': 500,
            },
            {
              'name': 'taka_tracker-v0.2.0+2-release.apk',
              'browser_download_url':
                  'https://github.com/Ryangom/taka_tracker/releases/download/v0.2.0+2/taka_tracker-v0.2.0+2-release.apk',
              'size': 1234,
            },
          ],
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final platform = _FakeAppUpdatePlatform(
        installedVersion: AppVersion.tryParse('0.1.0+1'),
        cacheDir: tempDir,
      );
      final service = AppUpdateService(dio: dio, platform: platform);

      final result = await service.checkForUpdate();
      expect(result.status, UpdateCheckStatus.updateAvailable);
      expect(result.release, isNotNull);
      expect(result.release!.apkName, 'taka_tracker-v0.2.0+2-release.apk');
      expect(result.release!.apkSizeBytes, 1234);
      expect(result.release!.releaseNotes, contains('Added charts'));
    });

    test('returns upToDate for same/older release, 404, draft, or missing apk',
        () async {
      final platform = _FakeAppUpdatePlatform(
        installedVersion: AppVersion.tryParse('0.2.0+2'),
        cacheDir: tempDir,
      );

      // Same version
      var dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => _jsonResponse({
            'tag_name': 'v0.2.0+2',
            'draft': false,
            'prerelease': false,
            'assets': [
              {
                'name': 'taka_tracker-v0.2.0+2-release.apk',
                'browser_download_url': 'https://example.com/app.apk',
                'size': 100,
              },
            ],
          }),
        );
      expect(
        (await AppUpdateService(dio: dio, platform: platform).checkForUpdate())
            .status,
        UpdateCheckStatus.upToDate,
      );

      // 404 (no published releases yet)
      dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => _jsonResponse({'message': 'Not Found'}, statusCode: 404),
        );
      expect(
        (await AppUpdateService(dio: dio, platform: platform).checkForUpdate())
            .status,
        UpdateCheckStatus.upToDate,
      );

      // Draft release
      dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => _jsonResponse({
            'tag_name': 'v9.9.9',
            'draft': true,
            'prerelease': false,
            'assets': [
              {
                'name': 'taka_tracker-v9.9.9-release.apk',
                'browser_download_url': 'https://example.com/app.apk',
                'size': 100,
              },
            ],
          }),
        );
      expect(
        (await AppUpdateService(dio: dio, platform: platform).checkForUpdate())
            .status,
        UpdateCheckStatus.upToDate,
      );

      // Missing APK asset
      dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => _jsonResponse({
            'tag_name': 'v9.9.9',
            'draft': false,
            'prerelease': false,
            'assets': [
              {
                'name': 'notes.txt',
                'browser_download_url': 'https://example.com/notes.txt',
                'size': 20,
              },
            ],
          }),
        );
      expect(
        (await AppUpdateService(dio: dio, platform: platform).checkForUpdate())
            .status,
        UpdateCheckStatus.upToDate,
      );
    });

    test('returns friendly error on 403 rate limit', () async {
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async =>
              _jsonResponse({'message': 'rate limit'}, statusCode: 403),
        );
      final platform = _FakeAppUpdatePlatform(
        installedVersion: AppVersion.tryParse('0.1.0+1'),
        cacheDir: tempDir,
      );

      final result =
          await AppUpdateService(dio: dio, platform: platform).checkForUpdate();
      expect(result.status, UpdateCheckStatus.error);
      expect(result.errorMessage, contains('rate limit'));
    });

    test('returns unsupported off Android without hitting network', () async {
      final adapter = _FakeHttpClientAdapter(
        (_) async => throw StateError('Should not make network request'),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final platform = _FakeAppUpdatePlatform(
        isAndroid: false,
        cacheDir: tempDir,
      );

      final result =
          await AppUpdateService(dio: dio, platform: platform).checkForUpdate();
      expect(result.status, UpdateCheckStatus.unsupported);
      expect(adapter.requestCount, 0);
    });

    test('downloadApk writes via .tmp rename and reuses matching cached file',
        () async {
      final payload = Uint8List.fromList(List<int>.generate(64, (i) => i));
      final adapter = _FakeHttpClientAdapter(
        (_) async => ResponseBody.fromBytes(
          payload,
          200,
          headers: {
            Headers.contentLengthHeader: ['${payload.length}'],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final platform = _FakeAppUpdatePlatform(
        installedVersion: AppVersion.tryParse('0.1.0+1'),
        cacheDir: tempDir,
      );
      final service = AppUpdateService(dio: dio, platform: platform);

      // Put a stale APK in updates dir first to verify cleanup.
      final staleFile = File(p.join(tempDir.path, 'old.apk'));
      await staleFile.writeAsBytes([1, 2, 3]);

      final release = AppReleaseInfo(
        tagName: 'v0.2.0+2',
        title: 'v0.2.0',
        releaseNotes: 'Notes',
        version: AppVersion.tryParse('0.2.0+2')!,
        apkName: 'taka_tracker-v0.2.0+2-release.apk',
        apkDownloadUrl:
            'https://github.com/Ryangom/taka_tracker/releases/download/v0.2.0+2/taka_tracker-v0.2.0+2-release.apk',
        apkSizeBytes: payload.length,
      );

      final progressEvents = <(int, int)>[];
      final path1 = await service.downloadApk(
        release,
        onProgress: (r, t) => progressEvents.add((r, t)),
      );

      expect(adapter.requestCount, 1);
      expect(await staleFile.exists(), isFalse);
      expect(await File('$path1.tmp').exists(), isFalse);
      expect(await File(path1).readAsBytes(), payload);
      expect(progressEvents, isNotEmpty);

      // Second call with matching file size reuses cached APK with 0 HTTP calls.
      final path2 = await service.downloadApk(release);
      expect(path2, path1);
      expect(adapter.requestCount, 1);
    });

    test('verifyDownloadedApk detects alreadyInstalled, wrongPackage, and ok',
        () async {
      final installed = AppVersion.tryParse('0.1.0+2')!;

      final alreadyInstalledService = AppUpdateService(
        platform: _FakeAppUpdatePlatform(
          installedVersion: installed,
          cacheDir: tempDir,
          apkMetadata: ApkMetadata(
            packageName: 'com.takatracker.app',
            version: AppVersion.tryParse('0.1.1+2')!,
          ),
        ),
      );
      expect(
        await alreadyInstalledService.verifyDownloadedApk('/tmp/a.apk', installed),
        ApkVerificationStatus.alreadyInstalled,
      );

      final wrongPkgService = AppUpdateService(
        platform: _FakeAppUpdatePlatform(
          installedVersion: installed,
          cacheDir: tempDir,
          apkMetadata: ApkMetadata(
            packageName: 'com.other.app',
            version: AppVersion.tryParse('0.1.2+3')!,
          ),
        ),
      );
      expect(
        await wrongPkgService.verifyDownloadedApk('/tmp/b.apk', installed),
        ApkVerificationStatus.wrongPackage,
      );

      final okService = AppUpdateService(
        platform: _FakeAppUpdatePlatform(
          installedVersion: installed,
          cacheDir: tempDir,
          apkMetadata: ApkMetadata(
            packageName: 'com.takatracker.app',
            version: AppVersion.tryParse('0.1.2+3')!,
          ),
        ),
      );
      expect(
        await okService.verifyDownloadedApk('/tmp/c.apk', installed),
        ApkVerificationStatus.ok,
      );
    });

    test('checkForUpdate cleans up stale cached APKs when upToDate', () async {
      final staleApk = File(p.join(tempDir.path, 'old_release.apk'));
      await staleApk.writeAsBytes([1, 2, 3, 4]);
      final staleTmp = File(p.join(tempDir.path, 'partial.apk.tmp'));
      await staleTmp.writeAsBytes([5, 6]);

      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter(
          (_) async => _jsonResponse({
            'tag_name': 'v0.1.0+2',
            'draft': false,
            'prerelease': false,
            'assets': [
              {
                'name': 'taka_tracker-v0.1.0+2-release.apk',
                'browser_download_url': 'https://example.com/app.apk',
                'size': 100,
              },
            ],
          }),
        );
      final platform = _FakeAppUpdatePlatform(
        installedVersion: AppVersion.tryParse('0.1.0+2'),
        cacheDir: tempDir,
      );

      final result =
          await AppUpdateService(dio: dio, platform: platform).checkForUpdate();
      expect(result.status, UpdateCheckStatus.upToDate);
      expect(await staleApk.exists(), isFalse);
      expect(await staleTmp.exists(), isFalse);
    });

    test('downloadApk scopes generic asset names by tagName', () async {
      final payload = Uint8List.fromList(List<int>.generate(32, (i) => i));
      final adapter = _FakeHttpClientAdapter(
        (_) async => ResponseBody.fromBytes(
          payload,
          200,
          headers: {
            Headers.contentLengthHeader: ['${payload.length}'],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final platform = _FakeAppUpdatePlatform(
        installedVersion: AppVersion.tryParse('0.1.0+1'),
        cacheDir: tempDir,
      );
      final service = AppUpdateService(dio: dio, platform: platform);

      final release = AppReleaseInfo(
        tagName: 'v0.1.2+3',
        title: 'v0.1.2+3',
        releaseNotes: 'Notes',
        version: AppVersion.tryParse('0.1.2+3')!,
        apkName: 'app-release.apk',
        apkDownloadUrl: 'https://example.com/app-release.apk',
        apkSizeBytes: payload.length,
      );

      final path = await service.downloadApk(release);
      expect(p.basename(path), 'v0.1.2+3_app-release.apk');
    });

    test(
        'cleanupObsoleteCachedApks deletes .tmp and alreadyInstalled/wrongPackage APKs while keeping valid newer APK',
        () async {
      final installed = AppVersion.tryParse('0.1.0+2')!;
      final tmpFile = File(p.join(tempDir.path, 'partial.apk.tmp'));
      final oldApk = File(p.join(tempDir.path, 'old.apk'));
      final otherApk = File(p.join(tempDir.path, 'other.apk'));
      final newerApk = File(p.join(tempDir.path, 'newer.apk'));
      await tmpFile.writeAsBytes([1]);
      await oldApk.writeAsBytes([2]);
      await otherApk.writeAsBytes([3]);
      await newerApk.writeAsBytes([4]);

      final platform = _CleanupFakePlatform(
        installedVersion: installed,
        cacheDir: tempDir,
        metadataByPath: {
          oldApk.path: ApkMetadata(
            packageName: 'com.takatracker.app',
            version: AppVersion.tryParse('0.1.0+2')!,
          ),
          otherApk.path: ApkMetadata(
            packageName: 'com.other.app',
            version: AppVersion.tryParse('0.2.0+3')!,
          ),
          newerApk.path: ApkMetadata(
            packageName: 'com.takatracker.app',
            version: AppVersion.tryParse('0.2.0+3')!,
          ),
        },
      );

      final service = AppUpdateService(platform: platform);
      await service.cleanupObsoleteCachedApks();

      expect(await tmpFile.exists(), isFalse);
      expect(await oldApk.exists(), isFalse);
      expect(await otherApk.exists(), isFalse);
      expect(await newerApk.exists(), isTrue);
    });
  });
}

class _CleanupFakePlatform extends _FakeAppUpdatePlatform {
  _CleanupFakePlatform({
    required super.installedVersion,
    required super.cacheDir,
    required this.metadataByPath,
  });

  final Map<String, ApkMetadata> metadataByPath;

  @override
  Future<ApkMetadata?> getApkMetadata(String filePath) async =>
      metadataByPath[filePath];
}
