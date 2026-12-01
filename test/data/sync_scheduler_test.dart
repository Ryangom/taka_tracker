import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/onesync/sync_merger.dart';
import 'package:taka_tracker/data/supabase/sync_scheduler.dart';

const _okResult = SyncRoundResult(
  rowsPushed: 1,
  rowsPulled: 0,
  conflicts: 0,
  ok: true,
  message: 'ok',
);

const _failResult = SyncRoundResult(
  rowsPushed: 0,
  rowsPulled: 0,
  conflicts: 0,
  ok: false,
  message: 'failed',
);

const _fastRetryDelays = <Duration>[
  Duration(milliseconds: 20),
  Duration(milliseconds: 30),
  Duration(milliseconds: 40),
];

void main() {
  test('5 rapid scheduleDebouncedSync calls trigger onSync exactly once',
      () async {
    var syncCalls = 0;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        return _okResult;
      },
      getPendingCount: () async => 5,
      isAutoSyncEnabled: () async => true,
      debounceDuration: const Duration(milliseconds: 60),
    );
    addTearDown(scheduler.dispose);

    for (var i = 0; i < 5; i++) {
      scheduler.scheduleDebouncedSync();
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    // Should not have fired yet while still being debounced.
    expect(syncCalls, 0);

    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(syncCalls, 1);
  });

  test(
    'offline to online transition triggers onSync only when pendingCount > 0',
    () async {
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(controller.close);

      var syncCalls = 0;
      var pending = 3;
      final scheduler = SyncScheduler(
        onSync: () async {
          syncCalls++;
          return _okResult;
        },
        getPendingCount: () async => pending,
        isAutoSyncEnabled: () async => true,
        connectivityStream: controller.stream,
        debounceDuration: const Duration(milliseconds: 50),
      );
      addTearDown(scheduler.dispose);
      scheduler.start();

      // Transition offline -> online with pending > 0 triggers sync.
      controller.add(const [ConnectivityResult.none]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(syncCalls, 0);

      controller.add(const [ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(syncCalls, 1);

      // Transition offline -> online with pending == 0 does NOT trigger sync.
      pending = 0;
      controller.add(const [ConnectivityResult.none]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.add(const [ConnectivityResult.mobile]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(syncCalls, 1);
    },
  );

  test(
    'isAutoSyncEnabled == false suppresses both debounced sync and reconnect flush',
    () async {
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(controller.close);

      var syncCalls = 0;
      final scheduler = SyncScheduler(
        onSync: () async {
          syncCalls++;
          return _okResult;
        },
        getPendingCount: () async => 10,
        isAutoSyncEnabled: () async => false,
        connectivityStream: controller.stream,
        debounceDuration: const Duration(milliseconds: 40),
      );
      addTearDown(scheduler.dispose);
      scheduler.start();

      scheduler.scheduleDebouncedSync();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(syncCalls, 0);

      controller.add(const [ConnectivityResult.none]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.add(const [ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(syncCalls, 0);
    },
  );

  test('failed sync retries with bounded backoff then stops', () async {
    var syncCalls = 0;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        return _failResult;
      },
      getPendingCount: () async => 1,
      isAutoSyncEnabled: () async => true,
      debounceDuration: const Duration(milliseconds: 10),
      retryDelays: _fastRetryDelays,
    );
    addTearDown(scheduler.dispose);

    scheduler.scheduleDebouncedSync();
    // Initial attempt + one retry per configured delay.
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(syncCalls, 1 + _fastRetryDelays.length);
  });

  test('throwing sync is retried with bounded backoff then stops', () async {
    var syncCalls = 0;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        throw StateError('network down');
      },
      getPendingCount: () async => 1,
      isAutoSyncEnabled: () async => true,
      debounceDuration: const Duration(milliseconds: 10),
      retryDelays: _fastRetryDelays,
    );
    addTearDown(scheduler.dispose);

    scheduler.scheduleDebouncedSync();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(syncCalls, 1 + _fastRetryDelays.length);
  });

  test('retry counter resets after a succeeding sync', () async {
    var syncCalls = 0;
    var shouldFail = true;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        return shouldFail ? _failResult : _okResult;
      },
      getPendingCount: () async => 1,
      isAutoSyncEnabled: () async => true,
      debounceDuration: const Duration(milliseconds: 10),
      retryDelays: _fastRetryDelays,
    );
    addTearDown(scheduler.dispose);

    scheduler.scheduleDebouncedSync();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(syncCalls, greaterThanOrEqualTo(2));

    // Succeed on the next attempt; this resets the retry counter.
    shouldFail = false;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final callsAfterSuccess = syncCalls;

    // A later failing round must again get the full budget of retries.
    shouldFail = true;
    scheduler.scheduleDebouncedSync();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(syncCalls - callsAfterSuccess, 1 + _fastRetryDelays.length);
  });

  test('a fresh debounced trigger after an exhausted outage gets a full retry budget',
      () async {
    var syncCalls = 0;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        return _failResult;
      },
      getPendingCount: () async => 1,
      isAutoSyncEnabled: () async => true,
      debounceDuration: const Duration(milliseconds: 10),
      retryDelays: _fastRetryDelays,
    );
    addTearDown(scheduler.dispose);

    // First outage exhausts the entire retry budget.
    scheduler.scheduleDebouncedSync();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final afterFirstOutage = syncCalls;
    expect(afterFirstOutage, 1 + _fastRetryDelays.length);

    // Wait past any stray timers, then confirm no more calls fire.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(syncCalls, afterFirstOutage);

    // A fresh local write must start a new full retry budget.
    scheduler.scheduleDebouncedSync();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(syncCalls - afterFirstOutage, 1 + _fastRetryDelays.length);
  });

  test('a reconnect flush after an exhausted outage gets a full retry budget',
      () async {
    final controller = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(controller.close);

    var syncCalls = 0;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        return _failResult;
      },
      getPendingCount: () async => 1,
      isAutoSyncEnabled: () async => true,
      connectivityStream: controller.stream,
      debounceDuration: const Duration(milliseconds: 10),
      retryDelays: _fastRetryDelays,
    );
    addTearDown(scheduler.dispose);
    scheduler.start();

    controller.add(const [ConnectivityResult.none]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    controller.add(const [ConnectivityResult.wifi]);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final afterFirstOutage = syncCalls;
    expect(afterFirstOutage, 1 + _fastRetryDelays.length);

    // Confirm the exhausted budget does not keep retrying.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(syncCalls, afterFirstOutage);

    // A fresh reconnect must start a new full retry budget.
    controller.add(const [ConnectivityResult.none]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    controller.add(const [ConnectivityResult.wifi]);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(syncCalls - afterFirstOutage, 1 + _fastRetryDelays.length);
  });

  test('dispose cancels pending retry timers so onSync stops firing', () async {
    var syncCalls = 0;
    final scheduler = SyncScheduler(
      onSync: () async {
        syncCalls++;
        return _failResult;
      },
      getPendingCount: () async => 1,
      isAutoSyncEnabled: () async => true,
      debounceDuration: const Duration(milliseconds: 10),
      retryDelays: const <Duration>[
        Duration(milliseconds: 50),
        Duration(milliseconds: 50),
      ],
    );

    scheduler.scheduleDebouncedSync();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(syncCalls, 1);

    scheduler.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(syncCalls, 1);
  });
}
