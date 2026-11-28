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
}
