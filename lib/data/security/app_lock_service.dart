import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Key-value storage abstraction for persisting lock credentials securely.
abstract class PinStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Biometric authentication abstraction for device unlock.
abstract class BiometricClient {
  Future<bool> canCheckBiometrics();
  Future<bool> authenticate({required String reason});
}

class _SecurePinStorage implements PinStorage {
  const _SecurePinStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class _LocalAuthBiometricClient implements BiometricClient {
  _LocalAuthBiometricClient([LocalAuthentication? localAuth])
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> canCheckBiometrics() async {
    try {
      final isSupported = await _localAuth.isDeviceSupported();
      if (!isSupported) {
        return false;
      }
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!canCheck) {
        return false;
      }
      final enrolled = await _localAuth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Manages the local 4-digit PIN (salted SHA-256) and optional biometric unlock.
class AppLockService {
  AppLockService({PinStorage? storage, BiometricClient? biometrics})
      : _storage = storage ?? const _SecurePinStorage(),
        _biometrics = biometrics ?? _LocalAuthBiometricClient();

  static const String _keyPinHash = 'app_lock_pin_hash';
  static const String _keyPinSalt = 'app_lock_pin_salt';
  static const String _keyEnabled = 'app_lock_enabled';
  static const int _saltLengthBytes = 16;
  static final RegExp _pinPattern = RegExp(r'^\d{4}$');

  final PinStorage _storage;
  final BiometricClient _biometrics;

  Future<bool> isLockEnabled() async {
    final enabled = await _storage.read(_keyEnabled);
    if (enabled != '1') {
      return false;
    }
    return hasPin();
  }

  Future<bool> hasPin() async {
    final hash = await _storage.read(_keyPinHash);
    final salt = await _storage.read(_keyPinSalt);
    return hash != null && hash.isNotEmpty && salt != null && salt.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    if (!_pinPattern.hasMatch(pin)) {
      throw ArgumentError.value(
        pin,
        'pin',
        'PIN must be exactly 4 numeric digits.',
      );
    }

    final salt = _generateSalt();
    final hash = _hashPin(salt, pin);

    await _storage.write(_keyPinSalt, salt);
    await _storage.write(_keyPinHash, hash);
    await _storage.write(_keyEnabled, '1');
  }

  Future<bool> verifyPin(String pin) async {
    if (!_pinPattern.hasMatch(pin)) {
      return false;
    }

    final storedHash = await _storage.read(_keyPinHash);
    final storedSalt = await _storage.read(_keyPinSalt);
    if (storedHash == null ||
        storedHash.isEmpty ||
        storedSalt == null ||
        storedSalt.isEmpty) {
      return false;
    }

    final candidateHash = _hashPin(storedSalt, pin);
    return _constantTimeEquals(candidateHash, storedHash);
  }

  Future<void> disableLock() async {
    await _storage.delete(_keyPinHash);
    await _storage.delete(_keyPinSalt);
    await _storage.write(_keyEnabled, '0');
  }

  Future<bool> canUseBiometrics() async {
    try {
      return await _biometrics.canCheckBiometrics();
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics({
    String reason = 'Unlock Taka Tracker',
  }) async {
    if (!await canUseBiometrics()) {
      return false;
    }
    try {
      return await _biometrics.authenticate(reason: reason);
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  String _generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(
      _saltLengthBytes,
      (_) => random.nextInt(256),
    );
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _hashPin(String salt, String pin) {
    final payload = utf8.encode('$salt:$pin');
    return sha256.convert(payload).toString();
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
