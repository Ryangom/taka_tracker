import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taka_tracker/data/security/app_lock_service.dart';
import 'package:taka_tracker/presentation/widgets/app_lock_gate.dart';
import 'package:taka_tracker/presentation/widgets/app_logo.dart';

class _InMemoryPinStorage implements PinStorage {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }
}

class _FakeBiometricClient implements BiometricClient {
  _FakeBiometricClient({
    this.available = false,
    this.authResult = false,
    this.throwPlatformException = false,
  });

  final bool available;
  final bool authResult;
  final bool throwPlatformException;
  int authenticateCallCount = 0;

  @override
  Future<bool> canCheckBiometrics() async {
    if (throwPlatformException) {
      throw PlatformException(code: 'NotAvailable');
    }
    return available;
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    authenticateCallCount++;
    if (throwPlatformException) {
      throw PlatformException(code: 'AuthFailed');
    }
    return authResult;
  }
}

void main() {
  group('AppLockService', () {
    late _InMemoryPinStorage storage;
    late _FakeBiometricClient biometrics;
    late AppLockService service;

    setUp(() {
      storage = _InMemoryPinStorage();
      biometrics = _FakeBiometricClient();
      service = AppLockService(storage: storage, biometrics: biometrics);
    });

    test('setPin enables lock, verifies matching PIN, rejects wrong PIN, and never stores plaintext', () async {
      expect(await service.isLockEnabled(), isFalse);
      expect(await service.hasPin(), isFalse);

      await service.setPin('1234');

      expect(await service.isLockEnabled(), isTrue);
      expect(await service.hasPin(), isTrue);
      expect(await service.verifyPin('1234'), isTrue);
      expect(await service.verifyPin('9999'), isFalse);

      // Verify stored hash/salt never contain the plaintext PIN.
      expect(storage.data.values.any((value) => value == '1234'), isFalse);
      final firstHash = storage.data['app_lock_pin_hash'];
      expect(firstHash, isNotNull);
      expect(firstHash, isNot('1234'));

      // Re-setting the same PIN should generate a fresh random salt & hash.
      await service.setPin('1234');
      final secondHash = storage.data['app_lock_pin_hash'];
      expect(secondHash, isNot(firstHash));
      expect(await service.verifyPin('1234'), isTrue);
    });

    test('setPin throws ArgumentError for invalid PIN formats', () async {
      await expectLater(service.setPin('12'), throwsArgumentError);
      await expectLater(service.setPin('abcd'), throwsArgumentError);
      await expectLater(service.setPin('12345'), throwsArgumentError);
      await expectLater(service.setPin(''), throwsArgumentError);
      expect(await service.isLockEnabled(), isFalse);
    });

    test('disableLock disables lock and clears stored PIN credentials', () async {
      await service.setPin('1234');
      expect(await service.isLockEnabled(), isTrue);

      await service.disableLock();

      expect(await service.isLockEnabled(), isFalse);
      expect(await service.hasPin(), isFalse);
      expect(await service.verifyPin('1234'), isFalse);
      expect(storage.data['app_lock_enabled'], '0');
      expect(storage.data.containsKey('app_lock_pin_hash'), isFalse);
      expect(storage.data.containsKey('app_lock_pin_salt'), isFalse);
    });

    test('biometric unavailable gracefully returns false without throwing', () async {
      expect(await service.canUseBiometrics(), isFalse);
      expect(await service.authenticateWithBiometrics(), isFalse);
      expect(biometrics.authenticateCallCount, 0);

      final failingService = AppLockService(
        storage: storage,
        biometrics: _FakeBiometricClient(
          available: true,
          throwPlatformException: true,
        ),
      );
      expect(await failingService.canUseBiometrics(), isFalse);
      expect(await failingService.authenticateWithBiometrics(), isFalse);
    });

    test('biometric available returns authentication result', () async {
      final bioService = AppLockService(
        storage: storage,
        biometrics: _FakeBiometricClient(available: true, authResult: true),
      );
      expect(await bioService.canUseBiometrics(), isTrue);
      expect(await bioService.authenticateWithBiometrics(), isTrue);
    });

    test('4 wrong PINs allow 5th correct PIN to unlock without lockout', () async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final timedService = AppLockService(
        storage: storage,
        biometrics: biometrics,
        clock: () => now,
      );
      await timedService.setPin('1234');

      for (var i = 0; i < 4; i++) {
        expect(await timedService.verifyPin('9999'), isFalse);
        expect(await timedService.remainingLockout(), Duration.zero);
      }

      expect(await timedService.verifyPin('1234'), isTrue);
      expect(await timedService.remainingLockout(), Duration.zero);
      expect(storage.data.containsKey('app_lock_failed_attempts'), isFalse);
    });

    test('5 wrong PINs trigger 30s lockout and block even correct PIN until clock advances', () async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final timedService = AppLockService(
        storage: storage,
        biometrics: biometrics,
        clock: () => now,
      );
      await timedService.setPin('1234');

      for (var i = 0; i < 5; i++) {
        expect(await timedService.verifyPin('9999'), isFalse);
      }

      expect(await timedService.remainingLockout(), const Duration(seconds: 30));
      // Correct PIN is rejected during active lockout.
      expect(await timedService.verifyPin('1234'), isFalse);

      // Still locked out at 29 seconds.
      now = now.add(const Duration(seconds: 29));
      expect(await timedService.remainingLockout(), const Duration(seconds: 1));
      expect(await timedService.verifyPin('1234'), isFalse);

      // Advancing past 30s allows correct PIN and resets attempt counter.
      now = now.add(const Duration(seconds: 2));
      expect(await timedService.remainingLockout(), Duration.zero);
      expect(await timedService.verifyPin('1234'), isTrue);
      expect(storage.data.containsKey('app_lock_failed_attempts'), isFalse);
      expect(storage.data.containsKey('app_lock_locked_until_ms'), isFalse);

      // Counter was reset, so 4 new failures do not trigger lockout again.
      for (var i = 0; i < 4; i++) {
        expect(await timedService.verifyPin('0000'), isFalse);
        expect(await timedService.remainingLockout(), Duration.zero);
      }
    });

    test('consecutive failures escalate lockout to 60s, 120s, and 300s max', () async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final timedService = AppLockService(
        storage: storage,
        biometrics: biometrics,
        clock: () => now,
      );
      await timedService.setPin('1234');

      // 5th -> 30s
      for (var i = 0; i < 5; i++) {
        expect(await timedService.verifyPin('9999'), isFalse);
      }
      expect(await timedService.remainingLockout(), const Duration(seconds: 30));

      // 6th -> 60s
      now = now.add(const Duration(seconds: 30));
      expect(await timedService.verifyPin('9999'), isFalse);
      expect(await timedService.remainingLockout(), const Duration(seconds: 60));

      // 7th -> 120s
      now = now.add(const Duration(seconds: 60));
      expect(await timedService.verifyPin('9999'), isFalse);
      expect(await timedService.remainingLockout(), const Duration(seconds: 120));

      // 8th -> 300s
      now = now.add(const Duration(seconds: 120));
      expect(await timedService.verifyPin('9999'), isFalse);
      expect(await timedService.remainingLockout(), const Duration(seconds: 300));

      // 9th -> capped at 300s
      now = now.add(const Duration(seconds: 300));
      expect(await timedService.verifyPin('9999'), isFalse);
      expect(await timedService.remainingLockout(), const Duration(seconds: 300));
    });

    test('successful biometrics, setPin, and disableLock clear lockout state', () async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final bioService = AppLockService(
        storage: storage,
        biometrics: _FakeBiometricClient(available: true, authResult: true),
        clock: () => now,
      );
      await bioService.setPin('1234');

      for (var i = 0; i < 5; i++) {
        await bioService.verifyPin('9999');
      }
      expect(await bioService.remainingLockout(), const Duration(seconds: 30));

      expect(await bioService.authenticateWithBiometrics(), isTrue);
      expect(await bioService.remainingLockout(), Duration.zero);
      expect(storage.data.containsKey('app_lock_failed_attempts'), isFalse);

      for (var i = 0; i < 5; i++) {
        await bioService.verifyPin('9999');
      }
      expect(await bioService.remainingLockout(), const Duration(seconds: 30));
      await bioService.setPin('5678');
      expect(await bioService.remainingLockout(), Duration.zero);
      expect(storage.data.containsKey('app_lock_failed_attempts'), isFalse);

      for (var i = 0; i < 5; i++) {
        await bioService.verifyPin('9999');
      }
      expect(await bioService.remainingLockout(), const Duration(seconds: 30));
      await bioService.disableLock();
      expect(await bioService.remainingLockout(), Duration.zero);
      expect(storage.data.containsKey('app_lock_failed_attempts'), isFalse);
    });
  });

  group('AppLockGate', () {
    late _InMemoryPinStorage storage;
    late _FakeBiometricClient biometrics;
    late AppLockService service;

    setUp(() async {
      storage = _InMemoryPinStorage();
      biometrics = _FakeBiometricClient(available: false);
      service = AppLockService(storage: storage, biometrics: biometrics);
      await service.setPin('1234');
    });

    Future<void> tapDigits(WidgetTester tester, String digits) async {
      for (final char in digits.split('')) {
        await tester.tap(find.text(char));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('hides child when enabled, shows error on wrong PIN, unlocks on right PIN', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            enabled: true,
            lockService: service,
            child: const Scaffold(body: Text('Protected Vault')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Protected Vault'), findsNothing);
      expect(find.text('Unlock Taka Tracker'), findsOneWidget);
      expect(find.byType(AppLogo), findsOneWidget);

      // Enter wrong PIN 9999.
      await tapDigits(tester, '9999');
      expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);
      expect(find.text('Protected Vault'), findsNothing);

      // Enter correct PIN 1234.
      await tapDigits(tester, '1234');
      expect(find.text('Protected Vault'), findsOneWidget);
      expect(find.text('Unlock Taka Tracker'), findsNothing);
    });

    testWidgets('reveals child immediately when enabled is false', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            enabled: false,
            lockService: service,
            child: const Scaffold(body: Text('Protected Vault')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Protected Vault'), findsOneWidget);
      expect(find.text('Unlock Taka Tracker'), findsNothing);
    });

    testWidgets('unlocks immediately when enabled transitions from true to false', (tester) async {
      var enabled = true;
      late StateSetter updateParent;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              updateParent = setState;
              return AppLockGate(
                enabled: enabled,
                lockService: service,
                child: const Scaffold(body: Text('Protected Vault')),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Protected Vault'), findsNothing);

      updateParent(() {
        enabled = false;
      });
      await tester.pumpAndSettle();
      expect(find.text('Protected Vault'), findsOneWidget);
    });

    testWidgets('shows biometric button when available and unlocks on success', (tester) async {
      final bioService = AppLockService(
        storage: storage,
        biometrics: _FakeBiometricClient(available: true, authResult: true),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            enabled: true,
            lockService: bioService,
            child: const Scaffold(body: Text('Protected Vault')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bioButton = find.byKey(const Key('app_lock_biometric_button'));
      expect(bioButton, findsOneWidget);

      await tester.tap(bioButton);
      await tester.pumpAndSettle();

      expect(find.text('Protected Vault'), findsOneWidget);
    });

    testWidgets('re-locks after pausing and resuming past backgroundGrace', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            enabled: true,
            lockService: service,
            backgroundGrace: Duration.zero,
            child: const Scaffold(body: Text('Protected Vault')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tapDigits(tester, '1234');
      expect(find.text('Protected Vault'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Protected Vault'), findsNothing);
      expect(find.text('Unlock Taka Tracker'), findsOneWidget);
    });

    testWidgets('shows lockout countdown, ignores keypad taps during lockout, and unlocks after expiry', (tester) async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final timedStorage = _InMemoryPinStorage();
      final timedService = AppLockService(
        storage: timedStorage,
        biometrics: biometrics,
        clock: () => now,
      );
      await timedService.setPin('1234');

      Future<void> tapDigitsNoSettle(String digits) async {
        for (final char in digits.split('')) {
          await tester.tap(find.text(char));
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 200));
      }

      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            enabled: true,
            lockService: timedService,
            child: const Scaffold(body: Text('Protected Vault')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 5 wrong PIN attempts trigger 30s lockout.
      for (var i = 0; i < 5; i++) {
        await tapDigitsNoSettle('9999');
      }

      expect(find.text('Too many attempts. Try again in 30s.'), findsOneWidget);
      expect(find.text('Protected Vault'), findsNothing);

      // Tapping correct PIN while locked out is ignored and does not unlock.
      await tapDigitsNoSettle('1234');
      expect(find.text('Protected Vault'), findsNothing);
      expect(find.text('Too many attempts. Try again in 30s.'), findsOneWidget);

      // Advance clock past 30s and let periodic timer tick clear lockout.
      now = now.add(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('Too many attempts. Try again in 30s.'), findsNothing);

      // Now correct PIN unlocks cleanly.
      await tapDigits(tester, '1234');
      expect(find.text('Protected Vault'), findsOneWidget);
    });

    testWidgets('hides child behind privacy shield on inactive and reveals on resumed within grace period', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppLockGate(
            enabled: true,
            lockService: service,
            backgroundGrace: const Duration(seconds: 30),
            child: const Scaffold(body: Text('Protected Vault')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tapDigits(tester, '1234');
      expect(find.text('Protected Vault'), findsOneWidget);
      expect(find.byKey(const Key('app_lock_privacy_shield')), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();

      expect(find.byKey(const Key('app_lock_privacy_shield')), findsOneWidget);
      expect(find.text('Protected Vault'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('app_lock_privacy_shield')), findsNothing);
      expect(find.text('Protected Vault'), findsOneWidget);
    });
  });
}
