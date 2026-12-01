import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/update/app_update_service.dart';
import '../../l10n/app_localizations.dart';
import '../providers.dart';
import 'app_icons.dart';

/// Shows an in-app update prompt with release notes, download progress bar,
/// and 1-tap APK installation.
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppReleaseInfo release,
  required AppVersion? installedVersion,
  bool allowSkip = false,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AppUpdateDialog(
      release: release,
      installedVersion: installedVersion,
      allowSkip: allowSkip,
    ),
  );
}

enum _UpdateDialogStage {
  idle,
  downloading,
  readyToInstall,
  error,
}

class AppUpdateDialog extends ConsumerStatefulWidget {
  const AppUpdateDialog({
    super.key,
    required this.release,
    required this.installedVersion,
    this.allowSkip = false,
  });

  final AppReleaseInfo release;
  final AppVersion? installedVersion;
  final bool allowSkip;

  @override
  ConsumerState<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<AppUpdateDialog> {
  _UpdateDialogStage _stage = _UpdateDialogStage.idle;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedPath;
  String? _errorMessage;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  Future<void> _startDownloadAndInstall() async {
    final cancelToken = CancelToken();
    setState(() {
      _stage = _UpdateDialogStage.downloading;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkSizeBytes;
      _errorMessage = null;
      _cancelToken = cancelToken;
    });

    final service = ref.read(appUpdateServiceProvider);
    try {
      final filePath = await service.downloadApk(
        widget.release,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) {
              _totalBytes = total;
            }
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloadedPath = filePath;
        _stage = _UpdateDialogStage.readyToInstall;
        _cancelToken = null;
      });
      await _triggerInstall(filePath);
    } on DioException catch (e) {
      if (!mounted) return;
      if (CancelToken.isCancel(e)) {
        setState(() {
          _stage = _UpdateDialogStage.idle;
          _cancelToken = null;
        });
        return;
      }
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = e.message ?? 'Download failed.';
        _cancelToken = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = '$e';
        _cancelToken = null;
      });
    }
  }

  Future<void> _triggerInstall(String filePath) async {
    final service = ref.read(appUpdateServiceProvider);
    try {
      await service.installApk(filePath);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _UpdateDialogStage.error;
        _errorMessage = 'Could not open installer: $e';
      });
    }
  }

  void _cancelDownload() {
    _cancelToken?.cancel('Cancelled by user');
    _cancelToken = null;
    if (mounted) {
      setState(() {
        _stage = _UpdateDialogStage.idle;
      });
    }
  }

  Future<void> _skipVersion() async {
    await ref
        .read(appUpdateControllerProvider.notifier)
        .dismissVersion(widget.release.tagName);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) {
      return '${mb.toStringAsFixed(1)} MB';
    }
    final kb = bytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final isDownloading = _stage == _UpdateDialogStage.downloading;

    final installedLabel = widget.installedVersion?.displayLabel;
    final targetLabel = widget.release.version.displayLabel;
    final versionLine = installedLabel != null
        ? '$installedLabel → $targetLabel'
        : targetLabel;
    final sizeText = _formatBytes(widget.release.apkSizeBytes);
    final notesText = widget.release.releaseNotes.trim().isNotEmpty
        ? widget.release.releaseNotes.trim()
        : (l10n?.updateNoReleaseNotes ??
            'Bug fixes and performance improvements.');

    final totalForProgress =
        _totalBytes > 0 ? _totalBytes : widget.release.apkSizeBytes;
    final progress = (totalForProgress > 0 && _receivedBytes >= 0)
        ? (_receivedBytes / totalForProgress).clamp(0.0, 1.0)
        : null;
    final pctText = progress != null ? '${(progress * 100).round()}%' : '';

    return PopScope(
      canPop: !isDownloading,
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
        contentPadding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
        title: Row(
          children: [
            const TintedIconBadge(
              icon: Icons.system_update_rounded,
              color: AppColors.teal,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n?.updateDialogTitle ?? 'Update Available',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      versionLine,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (sizeText.isNotEmpty)
                    Text(
                      sizeText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                l10n?.updateWhatsNew ?? "What's new",
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      notesText,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ),
                ),
              ),
              if (_stage == _UpdateDialogStage.downloading) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n?.updateDownloading ?? 'Downloading update…',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (pctText.isNotEmpty)
                      Text(
                        pctText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: progress),
                if (totalForProgress > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${_formatBytes(_receivedBytes)} / ${_formatBytes(totalForProgress)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ] else if (_stage == _UpdateDialogStage.readyToInstall) ...[
                const SizedBox(height: 14),
                Text(
                  l10n?.updateReadyToInstall ??
                      "Download complete. Tap Install if the prompt didn't open.",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n?.updateInstallPermissionHint ??
                      'If prompted, allow Taka Tracker to install apps from this source.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else if (_stage == _UpdateDialogStage.error) ...[
                const SizedBox(height: 14),
                Text(
                  _errorMessage ?? 'Update failed.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: _buildActions(context, l10n),
      ),
    );
  }

  List<Widget> _buildActions(BuildContext context, AppLocalizations? l10n) {
    final cancelLabel = l10n?.actionCancel ?? 'Cancel';
    switch (_stage) {
      case _UpdateDialogStage.idle:
        return [
          if (widget.allowSkip)
            TextButton(
              onPressed: () => unawaited(_skipVersion()),
              child: Text(l10n?.updateButtonSkip ?? 'Skip this version'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n?.updateButtonLater ?? 'Later'),
          ),
          FilledButton.icon(
            onPressed: () => unawaited(_startDownloadAndInstall()),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(l10n?.updateButtonNow ?? 'Update Now'),
          ),
        ];
      case _UpdateDialogStage.downloading:
        return [
          TextButton(
            onPressed: _cancelDownload,
            child: Text(cancelLabel),
          ),
        ];
      case _UpdateDialogStage.readyToInstall:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n?.actionClose ?? 'Close'),
          ),
          FilledButton.icon(
            onPressed: _downloadedPath == null
                ? null
                : () => unawaited(_triggerInstall(_downloadedPath!)),
            icon: const Icon(Icons.install_mobile_rounded, size: 18),
            label: Text(l10n?.updateButtonInstall ?? 'Install'),
          ),
        ];
      case _UpdateDialogStage.error:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n?.actionClose ?? 'Close'),
          ),
          FilledButton.icon(
            onPressed: () => unawaited(_startDownloadAndInstall()),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(l10n?.updateButtonRetry ?? 'Retry'),
          ),
        ];
    }
  }
}
