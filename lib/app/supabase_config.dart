/// Supabase client configuration.
///
/// Uses the public project URL and publishable key (safe for client apps when
/// Row Level Security is enabled on all tables). Can be overridden at build
/// time via `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://rtxrqbjldixgdpwlhuiq.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_kwA8AqU3e3gi9QdDMpUHZQ_M-ImQ7z_',
  );
}
