import 'package:supabase_flutter/supabase_flutter.dart';

/// Result of an account registration attempt.
class SignUpOutcome {
  const SignUpOutcome({
    required this.hasSession,
    required this.email,
  });

  /// True when the user is signed in immediately after registration.
  final bool hasSession;
  final String email;
}

/// Thin wrapper around Supabase Auth for email/password registration,
/// sign-in, sign-out, and in-app password changes.
class AuthService {
  const AuthService(this._client);

  final SupabaseClient _client;

  User? get currentUser => _client.auth.currentUser;
  Session? get currentSession => _client.auth.currentSession;
  Stream<AuthState> get onAuthStateChange => _client.auth.onAuthStateChange;

  Future<SignUpOutcome> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();
    final trimmedName = fullName.trim();
    final res = await _client.auth.signUp(
      email: trimmedEmail,
      password: password,
      data: <String, dynamic>{
        'full_name': trimmedName,
      },
    );
    final identities = res.user?.identities;
    if (res.session == null && identities != null && identities.isEmpty) {
      throw const AuthException(
        'An account with this email already exists. Please sign in instead.',
      );
    }
    return SignUpOutcome(
      hasSession: res.session != null,
      email: trimmedEmail,
    );
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Sends a password reset email via Supabase Auth.
  Future<void> resetPasswordForEmail(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim());
  }

  /// Changes the signed-in user's password after verifying [currentPassword].
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    bool signOutOtherDevices = false,
  }) async {
    final email = _client.auth.currentUser?.email;
    if (email == null || email.isEmpty) {
      throw const AuthException('No signed-in email found for this account.');
    }

    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } on AuthException {
      throw const AuthException('Current password is incorrect.');
    }

    await _client.auth.updateUser(
      UserAttributes(password: newPassword),
    );

    if (signOutOtherDevices) {
      await _client.auth.signOut(scope: SignOutScope.others);
    }
  }

  /// Updates the signed-in user's display name in Supabase Auth metadata
  /// and upserts the corresponding `public.profiles` row.
  Future<void> updateDisplayName(String fullName) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Not signed in.');
    }
    final trimmed = fullName.trim();
    await _client.auth.updateUser(
      UserAttributes(
        data: <String, dynamic>{'full_name': trimmed},
      ),
    );
    await _client.from('profiles').upsert(
      <String, dynamic>{
        'id': user.id,
        'full_name': trimmed,
        'email': user.email ?? '',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'id',
    );
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
