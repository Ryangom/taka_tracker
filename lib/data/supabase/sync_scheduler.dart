import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../onesync/sync_merger.dart';

/// Coordinates automatic background synchronization via:
/// 1. Debounced pushes after local database writes ([scheduleDebouncedSync]).
/// 2. Connectivity-change flushes when transitioning from offline to online
///    with pending outbox items ([start]).
/// 3. Bounded exponential backoff retries after failed sync rounds.
class SyncScheduler {
  SyncScheduler({
    required Future<SyncRoundResult> Function() onSync,
    required Future<int> Function() getPendingCount,
    required Future<bool> Function() isAutoSyncEnabled,
    Stream<List<ConnectivityResult>>? connectivityStream,
    Duration debounceDuration = const Duration(seconds: 5),
    List<Duration> retryDelays = const <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 45),
      Duration(seconds: 120),
    ],
  })  : _onSync = onSync,
        _getPendingCount = getPendingCount,
        _isAutoSyncEnabled = isAutoSyncEnabled,
        _connectivityStream = connectivityStream,
        _debounceDuration = debounceDuration,
        _retryDelays = List<Duration>.unmodifiable(retryDelays);

  final Future<SyncRoundResult> Function() _onSync;
  final Future<int> Function() _getPendingCount;
  final Future<bool> Function() _isAutoSyncEnabled;
  final Stream<List<ConnectivityResult>>? _connectivityStream;
  final Duration _debounceDuration;
  final List<Duration> _retryDelays;

  Timer? _debounceTimer;
  Timer? _retryTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _wasOffline = false;
  bool _disposed = false;
  int _retryAttempt = 0;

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
    _cancelRetry(resetAttempt: true);
    await _executeSync();
  }

  Future<void> _flushOnReconnect() async {
    if (_disposed) return;
    if (!await _isAutoSyncEnabled()) return;
    if (_disposed) return;
    if (await _getPendingCount() <= 0) return;
    if (_disposed) return;
    _cancelRetry(resetAttempt: true);
    await _executeSync();
  }

  /// Shared sync execution: inspects the round result (and exceptions) to
  /// schedule bounded backoff retries, or to clear them after success.
  Future<void> _executeSync() async {
    if (_disposed) return;
    final SyncRoundResult result;
    try {
      result = await _onSync();
    } catch (_) {
      _scheduleRetry();
      return;
    }
    if (_disposed) return;
    if (result.ok) {
      _cancelRetry(resetAttempt: true);
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_disposed || _retryAttempt >= _retryDelays.length) return;
    final delay = _retryDelays[_retryAttempt++];
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      unawaited(_runRetry());
    });
  }

  Future<void> _runRetry() async {
    if (_disposed) return;
    if (!await _isAutoSyncEnabled()) return;
    if (_disposed) return;
    await _executeSync();
  }

  void _cancelRetry({bool resetAttempt = false}) {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (resetAttempt) _retryAttempt = 0;
  }

  /// Cancels pending debounce/retry timers and the connectivity subscription.
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    final sub = _connectivitySub;
    _connectivitySub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }
}
