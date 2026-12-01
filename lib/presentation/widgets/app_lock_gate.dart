import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/security/app_lock_service.dart';
import '../../l10n/app_localizations.dart';
import 'app_logo.dart';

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
  bool _obscured = false;
  DateTime? _pausedAt;
  String _enteredPin = '';
  String? _errorMessage;
  bool _verifying = false;
  bool _canUseBiometrics = false;
  Duration _lockoutRemaining = Duration.zero;
  Timer? _lockoutTimer;

  bool get _isLockedOut => _lockoutRemaining > Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = widget.enabled;
    unawaited(ScreenSecurity.setSecure(widget.enabled));
    if (_locked) {
      unawaited(_loadBiometricAvailability());
      unawaited(_refreshLockout());
    }
  }

  @override
  void didUpdateWidget(covariant AppLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      unawaited(ScreenSecurity.setSecure(widget.enabled));
    }
    if (!widget.enabled &&
        (_locked || _obscured || _lockoutRemaining > Duration.zero)) {
      _cancelLockoutTimer();
      setState(() {
        _locked = false;
        _obscured = false;
        _enteredPin = '';
        _errorMessage = null;
        _pausedAt = null;
        _lockoutRemaining = Duration.zero;
      });
    } else if (widget.lockService != oldWidget.lockService && _locked) {
      unawaited(_loadBiometricAvailability());
      unawaited(_refreshLockout());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (widget.enabled && !_obscured) {
        setState(() {
          _obscured = true;
        });
      }
    } else if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      if (widget.enabled && !_obscured) {
        setState(() {
          _obscured = true;
        });
      }
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      var shouldLock = false;
      if (widget.enabled && pausedAt != null) {
        final elapsed = DateTime.now().difference(pausedAt);
        if (elapsed >= widget.backgroundGrace && !_locked) {
          shouldLock = true;
        }
      }
      if (_obscured || shouldLock) {
        setState(() {
          _obscured = false;
          if (shouldLock) {
            _locked = true;
            _enteredPin = '';
            _errorMessage = null;
          }
        });
        if (shouldLock) {
          unawaited(_loadBiometricAvailability());
          unawaited(_refreshLockout());
        }
      }
    }
  }

  @override
  void dispose() {
    _cancelLockoutTimer();
    if (widget.enabled) {
      unawaited(ScreenSecurity.setSecure(false));
    }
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

  Future<void> _refreshLockout() async {
    final remaining = await widget.lockService.remainingLockout();
    if (!mounted || !_locked) {
      return;
    }
    if (remaining > Duration.zero) {
      setState(() {
        _lockoutRemaining = remaining;
        _errorMessage = _formatLockoutMessage(remaining);
      });
      _startLockoutTimer();
    } else {
      _cancelLockoutTimer();
      if (_lockoutRemaining > Duration.zero) {
        setState(() {
          _lockoutRemaining = Duration.zero;
          _errorMessage = null;
        });
      }
    }
  }

  void _startLockoutTimer() {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_onLockoutTick());
    });
  }

  Future<void> _onLockoutTick() async {
    final remaining = await widget.lockService.remainingLockout();
    if (!mounted) {
      _cancelLockoutTimer();
      return;
    }
    if (remaining > Duration.zero && _locked) {
      setState(() {
        _lockoutRemaining = remaining;
        _errorMessage = _formatLockoutMessage(remaining);
      });
    } else {
      _cancelLockoutTimer();
      setState(() {
        _lockoutRemaining = Duration.zero;
        _errorMessage = null;
      });
    }
  }

  void _cancelLockoutTimer() {
    _lockoutTimer?.cancel();
    _lockoutTimer = null;
  }

  String _formatLockoutMessage(Duration remaining) {
    final secs = (remaining.inMilliseconds / 1000).ceil().clamp(1, 300);
    final l10n =
        mounted ? Localizations.of<AppLocalizations>(context, AppLocalizations) : null;
    return l10n?.appLockTooManyAttempts(secs) ??
        'Too many attempts. Try again in ${secs}s.';
  }

  Future<void> _onDigitPressed(String digit) async {
    if (_verifying || _isLockedOut || _enteredPin.length >= _pinLength) {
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
    if (_verifying || _isLockedOut || _enteredPin.isEmpty) {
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
      _cancelLockoutTimer();
      setState(() {
        _locked = false;
        _enteredPin = '';
        _errorMessage = null;
        _verifying = false;
        _lockoutRemaining = Duration.zero;
      });
      return;
    }

    final remaining = await widget.lockService.remainingLockout();
    if (!mounted) {
      return;
    }

    if (remaining > Duration.zero) {
      setState(() {
        _enteredPin = '';
        _verifying = false;
        _lockoutRemaining = remaining;
        _errorMessage = _formatLockoutMessage(remaining);
      });
      _startLockoutTimer();
    } else {
      final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
      setState(() {
        _enteredPin = '';
        _errorMessage = l10n?.appLockWrongPin ?? 'Incorrect PIN. Try again.';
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
      if (!_isLockedOut) {
        _errorMessage = null;
      }
    });

    final authenticated = await widget.lockService.authenticateWithBiometrics();
    if (!mounted) {
      return;
    }

    if (authenticated) {
      _cancelLockoutTimer();
      setState(() {
        _locked = false;
        _enteredPin = '';
        _errorMessage = null;
        _verifying = false;
        _lockoutRemaining = Duration.zero;
      });
    } else {
      setState(() {
        _verifying = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }
    if (!_locked) {
      if (_obscured) {
        return Scaffold(
          body: Container(
            key: const Key('app_lock_privacy_shield'),
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(gradient: AppGradients.hero),
            child: const Center(
              child: AppLogo(
                size: 76,
                showShadow: true,
                borderColor: Color(0x59FFFFFF),
              ),
            ),
          ),
        );
      }
      return widget.child;
    }

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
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
                    const AppLogo(
                      size: 76,
                      showShadow: true,
                      borderColor: Color(0x59FFFFFF),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n?.appLockTitle ?? 'Unlock Taka Tracker',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n?.appLockPrompt ?? 'Enter your 4-digit PIN',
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
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 22),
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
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
                tooltip:
                    l10n?.appLockBiometricTooltip ?? 'Unlock with biometrics',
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
              tooltip: l10n?.appLockDeleteDigit ?? 'Delete digit',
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
