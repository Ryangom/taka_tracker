import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Semantic version with optional Android build number (`versionCode`).
@immutable
class AppVersion {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
    required this.raw,
  });

  final int major;
  final int minor;
  final int patch;
  final int? buildNumber;
  final String raw;

  /// Parses tags/versions like `v0.1.0+1`, `0.2.0`, `V1.0.0-beta+3`.
  static AppVersion? tryParse(String input, {int? fallbackBuildNumber}) {
    var trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1).trim();
    }
    if (trimmed.isEmpty) return null;

    int? build;
    final plusIdx = trimmed.indexOf('+');
    var corePart = trimmed;
    if (plusIdx != -1) {
      final buildStr = trimmed.substring(plusIdx + 1).trim();
      build = int.tryParse(buildStr);
      corePart = trimmed.substring(0, plusIdx);
    }

    final dashIdx = corePart.indexOf('-');
    if (dashIdx != -1) {
      corePart = corePart.substring(0, dashIdx);
    }

    final segments = corePart.split('.');
    if (segments.isEmpty || segments.length > 3) return null;

    final major = int.tryParse(segments[0]);
    final minor = segments.length >= 2 ? int.tryParse(segments[1]) : 0;
    final patch = segments.length >= 3 ? int.tryParse(segments[2]) : 0;
    if (major == null || minor == null || patch == null) return null;
    if (major < 0 || minor < 0 || patch < 0) return null;

    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: build ?? fallbackBuildNumber,
      raw: input.trim(),
    );
  }

  /// Extracts a trailing build number from APK filenames like
  /// `taka_tracker-v0.1.0+2-release.apk`.
  static int? extractBuildNumberFromAssetName(String assetName) {
    final match = RegExp(r'\+(\d+)').firstMatch(assetName);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Returns `true` when `this` represents a strictly newer build than [installed].
  bool isNewerThan(AppVersion installed) {
    // On Android, a build with the same or lower versionCode is never a newer
    // installable upgrade — prevents infinite prompts when a tag's semver
    // differs from an already-installed buildNumber (e.g. v0.1.1+2 vs 0.1.0+2).
    if (buildNumber != null &&
        installed.buildNumber != null &&
        buildNumber! <= installed.buildNumber!) {
      return false;
    }
    if (major != installed.major) return major > installed.major;
    if (minor != installed.minor) return minor > installed.minor;
    if (patch != installed.patch) return patch > installed.patch;
    if (buildNumber != null && installed.buildNumber != null) {
      return buildNumber! > installed.buildNumber!;
    }
    return false;
  }

  String get displayLabel {
    final base = 'v$major.$minor.$patch';
    return buildNumber != null ? '$base+$buildNumber' : base;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppVersion &&
          runtimeType == other.runtimeType &&
          major == other.major &&
          minor == other.minor &&
          patch == other.patch &&
          buildNumber == other.buildNumber;

  @override
  int get hashCode => Object.hash(major, minor, patch, buildNumber);

  @override
  String toString() => displayLabel;
}

/// Metadata for a published GitHub Release containing an Android APK.
@immutable
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.title,
    required this.releaseNotes,
    required this.version,
    required this.apkName,
    required this.apkDownloadUrl,
    required this.apkSizeBytes,
    this.publishedAt,
    this.htmlUrl,
  });

  final String tagName;
  final String title;
  final String releaseNotes;
  final AppVersion version;
  final String apkName;
  final String apkDownloadUrl;
  final int apkSizeBytes;
  final DateTime? publishedAt;
  final String? htmlUrl;
}

enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  unsupported,
  error,
}

@immutable
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    this.installedVersion,
    this.release,
    this.errorMessage,
  });

  final UpdateCheckStatus status;
  final AppVersion? installedVersion;
  final AppReleaseInfo? release;
  final String? errorMessage;
}

/// Parsed metadata extracted from an Android APK archive on disk.
@immutable
class ApkMetadata {
  const ApkMetadata({
    required this.packageName,
    required this.version,
  });

  final String packageName;
  final AppVersion version;
}

enum ApkVerificationStatus {
  ok,
  alreadyInstalled,
  wrongPackage,
}

/// Platform abstraction for reading version info, managing APK cache, and
/// triggering Android's native package installer.
abstract class AppUpdatePlatform {
  bool get isAndroid;

  Future<AppVersion?> getInstalledVersion();

  Future<ApkMetadata?> getApkMetadata(String filePath) async => null;

  Future<bool> canRequestPackageInstalls();

  Future<bool> openUnknownAppSourcesSettings();

  Future<void> installApk(String filePath);

  Future<Directory> getUpdatesCacheDirectory();
}

class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  static const MethodChannel _channel =
      MethodChannel('com.takatracker.app/app_updater');

  @override
  bool get isAndroid => !kIsWeb && Platform.isAndroid;

  @override
  Future<AppVersion?> getInstalledVersion() async {
    if (!isAndroid) return null;
    try {
      final result =
          await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      if (result == null) return null;
      final versionName = (result['versionName'] as String?)?.trim();
      final rawCode = result['versionCode'];
      final versionCode = rawCode is int
          ? rawCode
          : (rawCode is num ? rawCode.toInt() : null);
      if (versionName == null || versionName.isEmpty) return null;
      return AppVersion.tryParse(
        versionName,
        fallbackBuildNumber: versionCode,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<ApkMetadata?> getApkMetadata(String filePath) async {
    if (!isAndroid) return null;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getApkVersion',
        {'filePath': filePath},
      );
      if (result == null) return null;
      final packageName = (result['packageName'] as String?)?.trim();
      final versionName = (result['versionName'] as String?)?.trim();
      final rawCode = result['versionCode'];
      final versionCode = rawCode is int
          ? rawCode
          : (rawCode is num ? rawCode.toInt() : null);
      if (packageName == null ||
          packageName.isEmpty ||
          versionName == null ||
          versionName.isEmpty) {
        return null;
      }
      final version = AppVersion.tryParse(
        versionName,
        fallbackBuildNumber: versionCode,
      );
      if (version == null) return null;
      return ApkMetadata(packageName: packageName, version: version);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!isAndroid) return false;
    try {
      final res =
          await _channel.invokeMethod<bool>('canRequestPackageInstalls');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    if (!isAndroid) return false;
    try {
      final res =
          await _channel.invokeMethod<bool>('openUnknownAppSourcesSettings');
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> installApk(String filePath) async {
    await _channel.invokeMethod<bool>('installApk', {'filePath': filePath});
  }

  @override
  Future<Directory> getUpdatesCacheDirectory() async {
    final tempDir = await getTemporaryDirectory();
    final updatesDir = Directory(p.join(tempDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    return updatesDir;
  }
}

/// Checks GitHub Releases for newer APKs, downloads them with progress, and
/// launches the Android installer prompt.
class AppUpdateService {
  AppUpdateService({
    Dio? dio,
    AppUpdatePlatform? platform,
    this.repoOwner = 'Ryangom',
    this.repoName = 'taka_tracker',
    this.expectedPackageName = 'com.takatracker.app',
    this.autoCheckCooldown = const Duration(hours: 6),
    DateTime Function()? nowProvider,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
              ),
            ),
        _platform = platform ?? MethodChannelAppUpdatePlatform(),
        _now = nowProvider ?? DateTime.now;

  final Dio _dio;
  final AppUpdatePlatform _platform;
  final String repoOwner;
  final String repoName;
  final String expectedPackageName;
  final Duration autoCheckCooldown;
  final DateTime Function() _now;

  static const _githubHeaders = <String, String>{
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
    'User-Agent': 'TakaTracker-App',
    'Cache-Control': 'no-cache',
  };

  bool get isSupported => _platform.isAndroid;

  DateTime now() => _now();

  Future<AppVersion?> getInstalledVersion() => _platform.getInstalledVersion();

  Future<bool> canRequestPackageInstalls() =>
      _platform.canRequestPackageInstalls();

  Future<bool> openUnknownAppSourcesSettings() =>
      _platform.openUnknownAppSourcesSettings();

  Future<void> installApk(String filePath) => _platform.installApk(filePath);

  /// Verifies that the APK at [filePath] matches [expectedPackageName] and is
  /// strictly newer than [installed].
  Future<ApkVerificationStatus> verifyDownloadedApk(
    String filePath,
    AppVersion? installed,
  ) async {
    final meta = await _platform.getApkMetadata(filePath);
    if (meta == null) return ApkVerificationStatus.ok;
    if (meta.packageName != expectedPackageName) {
      return ApkVerificationStatus.wrongPackage;
    }
    if (installed != null && !meta.version.isNewerThan(installed)) {
      return ApkVerificationStatus.alreadyInstalled;
    }
    return ApkVerificationStatus.ok;
  }

  /// Deletes stale `.tmp` files and `.apk` files that are already installed
  /// or belong to another package, while keeping intact pending upgrade APKs.
  Future<void> cleanupObsoleteCachedApks() async {
    if (!isSupported) return;
    try {
      final updatesDir = await _platform.getUpdatesCacheDirectory();
      if (!await updatesDir.exists()) return;
      final installed = await _platform.getInstalledVersion();
      await for (final entity in updatesDir.list()) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        if (lower.endsWith('.tmp')) {
          try {
            await entity.delete();
          } catch (_) {
            // Best-effort cleanup.
          }
          continue;
        }
        if (lower.endsWith('.apk')) {
          final status = await verifyDownloadedApk(entity.path, installed);
          if (status == ApkVerificationStatus.alreadyInstalled ||
              status == ApkVerificationStatus.wrongPackage) {
            try {
              await entity.delete();
            } catch (_) {
              // Best-effort cleanup.
            }
          }
        }
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  /// Best-effort deletion of cached `.apk` and `.tmp` files in the updates
  /// cache directory.
  Future<void> clearCachedApks() async {
    try {
      final updatesDir = await _platform.getUpdatesCacheDirectory();
      await _deleteApkFilesIn(updatesDir);
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  Future<void> _deleteApkFilesIn(Directory updatesDir) async {
    if (!await updatesDir.exists()) return;
    await for (final entity in updatesDir.list()) {
      final lower = entity.path.toLowerCase();
      if (entity is File &&
          (lower.endsWith('.apk') || lower.endsWith('.tmp'))) {
        try {
          await entity.delete();
        } catch (_) {
          // Best-effort cleanup.
        }
      }
    }
  }

  /// Queries GitHub Releases `latest` endpoint and compares with installed app.
  Future<UpdateCheckResult> checkForUpdate() async {
    if (!isSupported) {
      return const UpdateCheckResult(status: UpdateCheckStatus.unsupported);
    }

    final installed = await _platform.getInstalledVersion();
    if (installed == null) {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.error,
        errorMessage: 'Could not read installed app version.',
      );
    }

    final url = 'https://api.github.com/repos/$repoOwner/$repoName/releases/latest';
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        url,
        options: Options(headers: _githubHeaders),
      );

      final data = response.data;
      if (data == null) {
        await clearCachedApks();
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          installedVersion: installed,
        );
      }

      final release = parseReleaseJson(data);
      if (release == null || !release.version.isNewerThan(installed)) {
        await clearCachedApks();
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          installedVersion: installed,
        );
      }

      return UpdateCheckResult(
        status: UpdateCheckStatus.updateAvailable,
        installedVersion: installed,
        release: release,
      );
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode == 404) {
        await clearCachedApks();
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          installedVersion: installed,
        );
      }
      if (statusCode == 403) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          installedVersion: installed,
          errorMessage: 'GitHub rate limit reached. Try again later.',
        );
      }
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedVersion: installed,
        errorMessage: 'Could not check for updates. Please check your connection.',
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        installedVersion: installed,
        errorMessage: 'Could not check for updates: $e',
      );
    }
  }

  /// Parses a GitHub release JSON payload into [AppReleaseInfo], selecting the
  /// best release `.apk` asset.
  @visibleForTesting
  AppReleaseInfo? parseReleaseJson(Map<String, dynamic> json) {
    if (json['draft'] == true || json['prerelease'] == true) {
      return null;
    }

    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) return null;

    final rawAssets = json['assets'];
    if (rawAssets is! List) return null;

    Map<String, dynamic>? preferredAsset;
    Map<String, dynamic>? fallbackApkAsset;

    for (final item in rawAssets) {
      if (item is! Map<String, dynamic>) continue;
      final name = (item['name'] as String?)?.trim() ?? '';
      final url = (item['browser_download_url'] as String?)?.trim() ?? '';
      final lowerName = name.toLowerCase();
      final uri = Uri.tryParse(url);
      if (!lowerName.endsWith('.apk') || uri == null || uri.scheme != 'https') {
        continue;
      }

      fallbackApkAsset ??= item;
      if (lowerName.contains('release') && !lowerName.contains('debug')) {
        preferredAsset ??= item;
      }
    }

    final chosen = preferredAsset ?? fallbackApkAsset;
    if (chosen == null) return null;

    final apkName = (chosen['name'] as String).trim();
    final apkUrl = (chosen['browser_download_url'] as String).trim();
    final sizeRaw = chosen['size'];
    final apkSize =
        sizeRaw is int ? sizeRaw : (sizeRaw is num ? sizeRaw.toInt() : 0);

    final version = AppVersion.tryParse(
      tagName,
      fallbackBuildNumber: AppVersion.extractBuildNumberFromAssetName(apkName),
    );
    if (version == null) return null;

    final titleRaw = (json['name'] as String?)?.trim();
    final bodyRaw = (json['body'] as String?)?.trim();
    final publishedRaw = (json['published_at'] as String?)?.trim();

    return AppReleaseInfo(
      tagName: tagName,
      title: (titleRaw != null && titleRaw.isNotEmpty) ? titleRaw : tagName,
      releaseNotes: bodyRaw ?? '',
      version: version,
      apkName: apkName,
      apkDownloadUrl: apkUrl,
      apkSizeBytes: apkSize,
      publishedAt:
          publishedRaw != null ? DateTime.tryParse(publishedRaw)?.toUtc() : null,
      htmlUrl: (json['html_url'] as String?)?.trim(),
    );
  }

  /// Downloads [release] to the app cache directory (or reuses an intact cached
  /// copy of identical filename and byte length) and returns the file path.
  Future<String> downloadApk(
    AppReleaseInfo release, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final uri = Uri.tryParse(release.apkDownloadUrl);
    if (uri == null || uri.scheme != 'https') {
      throw ArgumentError.value(
        release.apkDownloadUrl,
        'apkDownloadUrl',
        'Download URL must use HTTPS.',
      );
    }

    final updatesDir = await _platform.getUpdatesCacheDirectory();
    final rawCacheName = release.apkName.contains(release.tagName)
        ? release.apkName
        : '${release.tagName}_${release.apkName}';
    final safeName = _sanitizeFileName(rawCacheName);
    final finalPath = p.join(updatesDir.path, safeName);
    final finalFile = File(finalPath);

    if (await finalFile.exists()) {
      final existingLength = await finalFile.length();
      if (release.apkSizeBytes > 0 && existingLength == release.apkSizeBytes) {
        onProgress?.call(existingLength, existingLength);
        return finalPath;
      }
    }

    // Remove stale APKs / partial downloads before fetching the new one.
    await _deleteApkFilesIn(updatesDir);

    final tmpPath = '$finalPath.tmp';
    final tmpFile = File(tmpPath);
    try {
      await _dio.download(
        release.apkDownloadUrl,
        tmpPath,
        onReceiveProgress: onProgress,
        cancelToken: cancelToken,
        options: Options(
          headers: const {'User-Agent': 'TakaTracker-App'},
          receiveTimeout: const Duration(minutes: 10),
        ),
      );

      if (!await tmpFile.exists()) {
        throw const FileSystemException('Downloaded APK file is missing.');
      }
      final length = await tmpFile.length();
      if (length <= 0 ||
          (release.apkSizeBytes > 0 && length != release.apkSizeBytes)) {
        throw FileSystemException(
          'Downloaded APK is incomplete ($length / ${release.apkSizeBytes} bytes).',
          tmpPath,
        );
      }

      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(finalPath);
      return finalPath;
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {
          // Ignore cleanup errors.
        }
      }
      rethrow;
    }
  }

  static String _sanitizeFileName(String name) {
    final base = p.basename(name).replaceAll(RegExp(r'[^a-zA-Z0-9._+-]'), '_');
    if (base.isEmpty) return 'taka_tracker_update.apk';
    return base.toLowerCase().endsWith('.apk') ? base : '$base.apk';
  }
}
