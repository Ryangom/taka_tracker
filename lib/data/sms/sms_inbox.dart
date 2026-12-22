import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// One raw message read from the device inbox.
class RawSms {
  const RawSms({required this.sender, required this.body, required this.dateMs});
  final String sender;
  final String body;
  final int dateMs;
}

/// Abstraction over the Android SMS inbox so ingestion is testable and the
/// rest of the app never touches platform code.
///
/// PLATFORM NOTES & SECURITY
/// * Android only. `READ_SMS` is declared in the manifest for personal APK
///   builds (`RECEIVE_SMS` is intentionally omitted — no BroadcastReceiver is
///   registered). Google Play restricts SMS permissions to default SMS
///   handlers, so a Play Store build must remove `READ_SMS` and disable SMS
///   sync. iOS does not allow apps to read the SMS inbox at all.
/// * Native `SmsChannel` enforces an in-process hardcoded sender allowlist,
///   blocks OTP/PIN/verification messages before they cross into Dart, and
///   enforces the 30-day pre-install lookback floor.
abstract class SmsInbox {
  bool get isSupported;
  Future<bool> hasPermission();
  Future<bool> requestPermission();

  /// App first-install time, or `null` if unavailable.
  Future<DateTime?> firstInstallTime();

  /// Messages from [senderHints] (substring match) received after [sinceMs].
  Future<List<RawSms>> readSince(int sinceMs, List<String> senderHints);
}

class MethodChannelSmsInbox implements SmsInbox {
  static const _ch = MethodChannel('com.takatracker.app/sms');

  @override
  bool get isSupported => Platform.isAndroid;

  @override
  Future<bool> hasPermission() async =>
      isSupported && (await _ch.invokeMethod<bool>('hasPermission') ?? false);

  @override
  Future<bool> requestPermission() async =>
      isSupported &&
      (await _ch.invokeMethod<bool>('requestPermission') ?? false);

  @override
  Future<DateTime?> firstInstallTime() async {
    if (!isSupported) return null;
    final ms = await _ch.invokeMethod<int>('firstInstallTime');
    return ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  @override
  Future<List<RawSms>> readSince(int sinceMs, List<String> senderHints) async {
    if (!isSupported) return const [];
    final rows = await _ch.invokeListMethod<Map<Object?, Object?>>(
          'readSince',
          {'sinceMs': sinceMs, 'senders': senderHints},
        ) ??
        const [];
    return [
      for (final r in rows)
        RawSms(
          sender: (r['sender'] as String?) ?? '',
          body: (r['body'] as String?) ?? '',
          dateMs: (r['date'] as num?)?.toInt() ?? 0,
        ),
    ];
  }
}
