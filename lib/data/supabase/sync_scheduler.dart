import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../onesync/sync_merger.dart';

/// Coordinates automatic background synchronization via:
/// 1. Debounced pushes after local database writes ([scheduleDebouncedSync]).
/// 2. Connectivity-change flushes when transitioning from offline to online
///    with pending outbox items ([start]).
class SyncScheduler {
  SyncScheduler({
    required Future<SyncRoundResult> Function() onSync,
    required Future<int> Function() getPendingCount,
    required Future<bool> Function() isAutoSyncEnabled,
    Stream<List<ConnectivityResult>>? connectivityStream,
    Duration debounceDuration = const Duration(seconds: 5),
  })  : _onSync = onSync,
        _getPendingCount = getPendingCount,
        _isAutoSyncEnabled = isAutoSyncEnabled,
        _connectivityStream = connectivityStream,
        _debounceDuration = debounceDuration;

  final Future<SyncRoundResult> Function() _onSync;
  final Future<int> Function() _getPendingCount;
  final Future<bool> Function() _isAutoSyncEnabled;
  final Stream<List<ConnectivityResult>>? _connectivityStream;
  final Duration _debounceDuration;

  Timer? _debounceTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _wasOffline = false;
  bool _disposed = false;

  /// Starts listening for connectivity transitions to flush pending changes
  /// whenever the device returns online.
  void start() {
    if (_disposed || _connectivitySub != null) return;
    final stream = _connectivityStream ?? Connectivity().onConnectivityChanged;
    _connectivitySub = stream.listen((results) {
      final isOffline = results.every((r) => r == ConnectivityResult.none);
      final transitionedOnline = _wasOffline && !isOffline;
      _wasOffline = isOffline;
      if (transitionedOnline) {
        unawaited(_flushOnReconnect());
      }
    });
  }

  /// Resets the debounce timer and schedules a sync after [_debounceDuration].
  void scheduleDebouncedSync() {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDuration, () {
      unawaited(_runDebouncedSync());
    });
  }

  Future<void> _runDebouncedSync() async {
    if (_disposed) return;
    if (!await _isAutoSyncEnabled()) return;
    if (_disposed) return;
    await _onSync();
  }

  Future<void> _flushOnReconnect() async {
    if (_disposed) return;
    if (!await _isAutoSyncEnabled()) return;
    if (_disposed) return;
    if (await _getPendingCount() <= 0) return;
    if (_disposed) return;
    await _onSync();
  }

  /// Cancels any pending debounce timer and connectivity subscription.
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final sub = _connectivitySub;
    _connectivitySub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }
}
