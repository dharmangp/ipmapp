/// Build-time configuration, passed with `--dart-define`.
/// Only public values belong here: the Supabase URL and publishable key, and the Sentry DSN.
abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The Supabase publishable key (`sb_publishable_…`), which replaces the legacy anon key.
  static const String supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Empty disables error reporting (local development).
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');

  /// `local`, `staging` or `production`.
  static const String appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'local');
}
