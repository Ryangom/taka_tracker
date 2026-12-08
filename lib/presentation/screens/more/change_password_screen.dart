import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';

/// In-app Change Password screen with current-password verification,
/// live password strength meter, and optional sign-out of other devices.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _signOutOtherDevices = false;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  _PasswordStrength _evaluateStrength(String password) {
    if (password.isEmpty) return _PasswordStrength.empty;
    var score = 0;
    if (password.length >= 6) score++;
    if (password.length >= 10) score++;
    if (RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'[0-9]').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;

    if (score <= 2) return _PasswordStrength.weak;
    if (score == 3) return _PasswordStrength.fair;
    if (score == 4) return _PasswordStrength.good;
    return _PasswordStrength.strong;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authServiceProvider).changePassword(
            currentPassword: _currentCtrl.text,
            newPassword: _newCtrl.text,
            signOutOtherDevices: _signOutOtherDevices,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _signOutOtherDevices
                ? 'Password updated and other devices signed out.'
                : 'Password updated successfully.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not update password: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    String? email;
    try {
      email = ref.watch(currentUserProvider)?.email;
    } catch (_) {
      email = null;
    }

    final strength = _evaluateStrength(_newCtrl.text);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.moreChangePassword ?? 'Change Password'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (email != null) ...[
                    Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(
                            Icons.shield_outlined,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        title: Text(
                          l10n?.changePasswordAccountSecurity ??
                              'Account Security',
                        ),
                        subtitle: Text(email),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: theme.colorScheme.onErrorContainer,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _currentCtrl,
                              obscureText: _obscureCurrent,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: l10n?.changePasswordCurrent ??
                                    'Current Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                helperText: l10n?.changePasswordCurrentHelper ??
                                    'Verifies your identity before updating',
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureCurrent
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureCurrent = !_obscureCurrent,
                                  ),
                                ),
                              ),
                              validator: (v) {
                                if (v == null || v.isEmpty) {
                                  return 'Enter your current password.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _newCtrl,
                              obscureText: _obscureNew,
                              textInputAction: TextInputAction.next,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText:
                                    l10n?.changePasswordNew ?? 'New Password',
                                prefixIcon: const Icon(Icons.vpn_key_outlined),
                                helperText: l10n?.changePasswordNewHelper ??
                                    'Min 6 characters — mix uppercase, numbers '
                                        '& symbols for Strong',
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureNew
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureNew = !_obscureNew,
                                  ),
                                ),
                              ),
                              validator: (v) {
                                if (v == null || v.length < 6) {
                                  return 'New password must be at least 6 characters.';
                                }
                                if (v == _currentCtrl.text) {
                                  return 'New password must be different from current password.';
                                }
                                return null;
                              },
                            ),
                            if (strength != _PasswordStrength.empty) ...[
                              const SizedBox(height: 8),
                              _StrengthMeter(strength: strength),
                            ],
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _confirmCtrl,
                              obscureText: _obscureConfirm,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: l10n?.changePasswordConfirm ??
                                    'Confirm New Password',
                                prefixIcon:
                                    const Icon(Icons.verified_user_outlined),
                                helperText: l10n?.changePasswordConfirmHelper ??
                                    'Re-enter your new password to match',
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureConfirm
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureConfirm = !_obscureConfirm,
                                  ),
                                ),
                              ),
                              validator: (v) {
                                if (v != _newCtrl.text) {
                                  return 'Passwords do not match.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                l10n?.changePasswordSignOutOthers ??
                                    'Sign out other devices',
                              ),
                              subtitle: Text(
                                l10n?.changePasswordSignOutOthersSubtitle ??
                                    'Revoke active sessions on your other phones',
                              ),
                              value: _signOutOtherDevices,
                              onChanged: _submitting
                                  ? null
                                  : (value) => setState(
                                        () => _signOutOtherDevices = value,
                                      ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _submitting ? null : _submit,
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: _submitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      l10n?.changePasswordUpdate ??
                                          'Update Password',
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _PasswordStrength {
  empty,
  weak,
  fair,
  good,
  strong;

  double get value {
    switch (this) {
      case _PasswordStrength.empty:
        return 0;
      case _PasswordStrength.weak:
        return 0.25;
      case _PasswordStrength.fair:
        return 0.5;
      case _PasswordStrength.good:
        return 0.75;
      case _PasswordStrength.strong:
        return 1.0;
    }
  }

  String get label {
    switch (this) {
      case _PasswordStrength.empty:
        return '';
      case _PasswordStrength.weak:
        return 'Weak';
      case _PasswordStrength.fair:
        return 'Fair';
      case _PasswordStrength.good:
        return 'Good';
      case _PasswordStrength.strong:
        return 'Strong';
    }
  }

  Color get color {
    switch (this) {
      case _PasswordStrength.empty:
        return Colors.transparent;
      case _PasswordStrength.weak:
        return AppColors.red;
      case _PasswordStrength.fair:
        return AppColors.amber;
      case _PasswordStrength.good:
        return AppColors.teal;
      case _PasswordStrength.strong:
        return AppColors.green;
    }
  }
}

class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.strength});

  final _PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: strength.value,
              minHeight: 6,
              color: strength.color,
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          strength.label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: strength.color,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}
