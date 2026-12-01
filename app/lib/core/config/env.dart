/// Build-time configuration, passed with `--dart-define`.
/// Only public values belong here: the Supabase URL and publishable key, and the Sentry DSN.
abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');

  /// The Supabase publishable key (`sb_publishable_…`), which replaces the legacy anon key.
  static const String supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Empty disables error reporting (local development).
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');

  /// Google OAuth client ids for native sign-in on Android and iOS (empty: Google button falls back to the browser flow).
  static const String googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const String googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  /// Where the web app is served, for shared invoice links (empty: the current web origin).
  static const String publicWebUrl = String.fromEnvironment('PUBLIC_WEB_URL');

  /// `local`, `staging` or `production`.
  static const String appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'local');
}
