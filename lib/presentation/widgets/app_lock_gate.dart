import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/security/app_lock_service.dart';

/// Wraps the app and gates access behind a 4-digit PIN / biometric lock screen
/// when [enabled] is `true`.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.enabled,
    required this.lockService,
    required this.child,
    this.backgroundGrace = const Duration(seconds: 30),
  });

  final bool enabled;
  final AppLockService lockService;
  final Widget child;
  final Duration backgroundGrace;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  static const int _pinLength = 4;

  late bool _locked;
  DateTime? _pausedAt;
  String _enteredPin = '';
  String? _errorMessage;
  bool _verifying = false;
  bool _canUseBiometrics = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = widget.enabled;
    if (_locked) {
      unawaited(_loadBiometricAvailability());
    }
  }

  @override
  void didUpdateWidget(covariant AppLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _locked) {
      setState(() {
        _locked = false;
        _enteredPin = '';
        _errorMessage = null;
        _pausedAt = null;
      });
    } else if (widget.lockService != oldWidget.lockService && _locked) {
      unawaited(_loadBiometricAvailability());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (widget.enabled && pausedAt != null) {
        final elapsed = DateTime.now().difference(pausedAt);
        if (elapsed >= widget.backgroundGrace && !_locked) {
          setState(() {
            _locked = true;
            _enteredPin = '';
            _errorMessage = null;
          });
          unawaited(_loadBiometricAvailability());
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadBiometricAvailability() async {
    final available = await widget.lockService.canUseBiometrics();
    if (!mounted) {
      return;
    }
    setState(() {
      _canUseBiometrics = available;
    });
  }

  Future<void> _onDigitPressed(String digit) async {
    if (_verifying || _enteredPin.length >= _pinLength) {
      return;
    }

    final nextPin = '$_enteredPin$digit';
    setState(() {
      _enteredPin = nextPin;
      _errorMessage = null;
    });

    if (nextPin.length == _pinLength) {
      await _verifyPin(nextPin);
    }
  }

  void _onBackspacePressed() {
    if (_verifying || _enteredPin.isEmpty) {
      return;
    }
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _errorMessage = null;
    });
  }

  Future<void> _verifyPin(String pin) async {
    setState(() {
      _verifying = true;
    });

    final valid = await widget.lockService.verifyPin(pin);
    if (!mounted) {
      return;
    }

    if (valid) {
      setState(() {
        _locked = false;
        _enteredPin = '';
        _errorMessage = null;
        _verifying = false;
      });
    } else {
      setState(() {
        _enteredPin = '';
        _errorMessage = 'Incorrect PIN. Try again.';
        _verifying = false;
      });
    }
  }

  Future<void> _onBiometricPressed() async {
    if (_verifying || !_canUseBiometrics) {
      return;
    }

    setState(() {
      _verifying = true;
      _errorMessage = null;
    });

    final authenticated = await widget.lockService.authenticateWithBiometrics();
    if (!mounted) {
      return;
    }

    if (authenticated) {
      setState(() {
        _locked = false;
        _enteredPin = '';
        _errorMessage = null;
        _verifying = false;
      });
    } else {
      setState(() {
        _verifying = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !_locked) {
      return widget.child;
    }

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: AppGradients.hero),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '৳',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Unlock Taka Tracker',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Enter your 4-digit PIN',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _PinDots(
                      length: _pinLength,
                      filledCount: _enteredPin.length,
                      hasError: _errorMessage != null,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 22,
                      child: _errorMessage != null
                          ? Text(
                              _errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFFFD1CC),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _PinKeypad(
                      showBiometric: _canUseBiometrics,
                      onDigit: (digit) => unawaited(_onDigitPressed(digit)),
                      onBackspace: _onBackspacePressed,
                      onBiometric: () => unawaited(_onBiometricPressed()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinDots extends StatelessWidget {
  const _PinDots({
    required this.length,
    required this.filledCount,
    required this.hasError,
  });

  final int length;
  final int filledCount;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List<Widget>.generate(length, (index) {
        final filled = index < filledCount;
        final borderColor = hasError
            ? const Color(0xFFFFB4AB)
            : Colors.white.withValues(alpha: 0.75);
        final fillColor = filled ? AppColors.mint : Colors.transparent;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fillColor,
              border: Border.all(
                color: filled ? AppColors.mint : borderColor,
                width: 2,
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _PinKeypad extends StatelessWidget {
  const _PinKeypad({
    required this.showBiometric,
    required this.onDigit,
    required this.onBackspace,
    required this.onBiometric,
  });

  final bool showBiometric;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onBiometric;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildDigitRow(const ['1', '2', '3']),
        const SizedBox(height: 12),
        _buildDigitRow(const ['4', '5', '6']),
        const SizedBox(height: 12),
        _buildDigitRow(const ['7', '8', '9']),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            if (showBiometric)
              _KeypadActionButton(
                key: const Key('app_lock_biometric_button'),
                icon: Icons.fingerprint,
                tooltip: 'Unlock with biometrics',
                onPressed: onBiometric,
              )
            else
              const SizedBox(width: 68, height: 60),
            _KeypadDigitButton(
              digit: '0',
              onPressed: () => onDigit('0'),
            ),
            _KeypadActionButton(
              key: const Key('app_lock_backspace_button'),
              icon: Icons.backspace_outlined,
              tooltip: 'Delete digit',
              onPressed: onBackspace,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDigitRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map(
            (digit) => _KeypadDigitButton(
              digit: digit,
              onPressed: () => onDigit(digit),
            ),
          )
          .toList(),
    );
  }
}

class _KeypadDigitButton extends StatelessWidget {
  const _KeypadDigitButton({
    required this.digit,
    required this.onPressed,
  });

  final String digit;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 60,
      child: Material(
        color: Colors.white.withValues(alpha: 0.12),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          splashColor: AppColors.mint.withValues(alpha: 0.25),
          child: Center(
            child: Text(
              digit,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeypadActionButton extends StatelessWidget {
  const _KeypadActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 60,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 26),
      ),
    );
  }
}
