import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_logo.dart';

enum _AuthMode { signIn, register }

/// Simple account registration and sign-in screen backed by Supabase Auth.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  _AuthMode _mode = _AuthMode.signIn;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    final auth = ref.read(authServiceProvider);
    try {
      if (_mode == _AuthMode.signIn) {
        await auth.signIn(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
      } else {
        final outcome = await auth.signUp(
          fullName: _nameCtrl.text,
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
        if (!outcome.hasSession && mounted) {
          setState(() {
            _infoMessage =
                'Account created for ${outcome.email}. If instant login did '
                'not start, disable "Confirm email" in Supabase Auth → '
                'Sign In / Providers → Email.';
            _mode = _AuthMode.signIn;
          });
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Something went wrong: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => _ForgotPasswordDialog(
        initialEmail: _emailCtrl.text.trim(),
      ),
    );
    if (email == null || email.isEmpty || !mounted) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await ref.read(authServiceProvider).resetPasswordForEmail(email);
      if (mounted) {
        setState(() {
          _infoMessage =
              'Password reset link sent to $email. Check your inbox.';
        });
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not send reset email: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _continueOffline() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final db = ref.read(databaseProvider);
      await db.categoriesDao.seedDefaultsIfEmpty();
      await db.settingsDao.put('localOnlyMode', '1', queueOutbox: false);
      final onboardingDone = await db.settingsDao.get('onboardingCompleted');
      if (!mounted) return;
      final target = onboardingDone == '1' ? '/home' : '/onboarding';
      GoRouter.maybeOf(context)?.go(target);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not start offline mode: $e');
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
    final isRegister = _mode == _AuthMode.register;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: AppLogo(size: 80, showShadow: true),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n?.appTitle ?? 'Taka Tracker',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n?.authTagline ??
                        'Offline-first BDT finance synced to your Supabase account',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SegmentedButton<_AuthMode>(
                    segments: [
                      ButtonSegment(
                        value: _AuthMode.signIn,
                        label: Text(l10n?.signInToSync ?? 'Sign In'),
                        icon: const Icon(Icons.login_rounded),
                      ),
                      ButtonSegment(
                        value: _AuthMode.register,
                        label:
                            Text(l10n?.authCreateAccount ?? 'Create Account'),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: _submitting
                        ? null
                        : (selection) {
                            setState(() {
                              _mode = selection.first;
                              _errorMessage = null;
                              _infoMessage = null;
                            });
                          },
                  ),
                  const SizedBox(height: 20),
                  if (_errorMessage != null) ...[
                    _Banner(
                      message: _errorMessage!,
                      background: theme.colorScheme.errorContainer,
                      foreground: theme.colorScheme.onErrorContainer,
                      icon: Icons.error_outline_rounded,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_infoMessage != null) ...[
                    _Banner(
                      message: _infoMessage!,
                      background: theme.colorScheme.primaryContainer,
                      foreground: theme.colorScheme.onPrimaryContainer,
                      icon: Icons.info_outline_rounded,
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
                            if (isRegister) ...[
                              TextFormField(
                                controller: _nameCtrl,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText:
                                      l10n?.settingsFullName ?? 'Full Name',
                                  prefixIcon: const Icon(Icons.person_outline),
                                  hintText: l10n?.authFullNameHint ??
                                      'e.g. Tanvir Ahmed',
                                  helperText: l10n?.authFullNameHelper ??
                                      'Shown in your profile and settings',
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) {
                                    return 'Please enter your name.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: l10n?.authEmail ?? 'Email',
                                prefixIcon: const Icon(Icons.email_outlined),
                                hintText:
                                    l10n?.authEmailHint ?? 'name@example.com',
                                helperText: l10n?.authEmailHelper ??
                                    'Used for cloud sync sign-in and password '
                                        'recovery',
                              ),
                              validator: (v) {
                                final email = v?.trim() ?? '';
                                if (email.isEmpty || !email.contains('@')) {
                                  return 'Enter a valid email address.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
                              textInputAction: isRegister
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              onFieldSubmitted:
                                  isRegister ? null : (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: l10n?.authPassword ?? 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                helperText: isRegister
                                    ? (l10n?.authPasswordHelperRegister ??
                                        'At least 6 characters')
                                    : (l10n?.authPasswordHelperSignIn ??
                                        'Enter your account password'),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                              ),
                              validator: (v) {
                                if (v == null || v.length < 6) {
                                  return 'Password must be at least 6 characters.';
                                }
                                return null;
                              },
                            ),
                            if (isRegister) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _confirmCtrl,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _submit(),
                                decoration: InputDecoration(
                                  labelText: l10n?.authConfirmPassword ??
                                      'Confirm Password',
                                  prefixIcon:
                                      const Icon(Icons.verified_user_outlined),
                                  helperText: l10n?.authConfirmPasswordHelper ??
                                      'Re-enter your password to confirm',
                                ),
                                validator: (v) {
                                  if (v != _passwordCtrl.text) {
                                    return 'Passwords do not match.';
                                  }
                                  return null;
                                },
                              ),
                            ] else ...[
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _submitting
                                      ? null
                                      : _showForgotPasswordDialog,
                                  child: Text(
                                    l10n?.forgotPassword ?? 'Forgot password?',
                                  ),
                                ),
                              ),
                            ],
                            SizedBox(height: isRegister ? 20 : 12),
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
                                      isRegister
                                          ? (l10n?.authCreateAccount ??
                                              'Create Account')
                                          : (l10n?.signInToSync ?? 'Sign In'),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _submitting ? null : _continueOffline,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.cloud_off_rounded, size: 18),
                    label: Text(
                      l10n?.continueOffline ?? 'Continue Offline (Local Only)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n?.authOfflineCaption ??
                        'Data stays on this device only. You can sign in '
                            'anytime later to sync.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_emailCtrl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return AlertDialog(
      title: Text(l10n?.authResetPassword ?? 'Reset Password'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Enter your account email and we will send you a password reset '
              'link.',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n?.authEmail ?? 'Email',
                prefixIcon: const Icon(Icons.email_outlined),
              ),
              validator: (v) {
                final email = v?.trim() ?? '';
                if (email.isEmpty || !email.contains('@')) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n?.actionCancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(l10n?.authSendResetLink ?? 'Send Reset Link'),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.message,
    required this.background,
    required this.foreground,
    required this.icon,
  });

  final String message;
  final Color background;
  final Color foreground;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
