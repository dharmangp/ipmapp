import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/supabase/supabase_providers.dart';

/// Deep link the desktop and mobile apps receive after a browser sign-in.
const authRedirectUri = 'app.ipmapp://login-callback';

abstract interface class AuthRepository {
  /// Emits true when a session starts and false when it ends.
  Stream<bool> signedInChanges();

  bool get isSignedIn;

  /// Creates the account. The firm is created on first sign-in from `firm_name` / `gstin` metadata.
  Future<void> signUpWithEmail({
    required String fullName,
    required String firmName,
    required String email,
    required String phone,
    String? gstin,
    required String password,
  });

  Future<void> signInWithEmail(String email, String password);

  Future<void> sendPhoneOtp(String phoneE164);

  Future<void> verifyPhoneOtp(String phoneE164, String code);

  Future<void> signInWithGoogle();

  Future<void> signOut();

  Future<void> sendPasswordReset(String email);
}

final authRepositoryProvider =
    Provider<AuthRepository>((ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider)));

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  /// Web returns to the current origin; native apps return through the deep link.
  String get _redirect => kIsWeb ? Uri.base.origin : authRedirectUri;

  @override
  Stream<bool> signedInChanges() => _auth.onAuthStateChange.map((s) => s.session != null).distinct();

  @override
  bool get isSignedIn => _auth.currentSession != null;

  @override
  Future<void> signUpWithEmail({
    required String fullName,
    required String firmName,
    required String email,
    required String phone,
    String? gstin,
    required String password,
  }) async {
    await _auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: _redirect,
      data: {
        'full_name': fullName,
        'phone': phone,
        'firm_name': firmName,
        if (gstin != null && gstin.isNotEmpty) 'gstin': gstin,
      },
    );
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _auth.signInWithPassword(email: email, password: password);

  @override
  Future<void> sendPhoneOtp(String phoneE164) => _auth.signInWithOtp(phone: phoneE164);

  @override
  Future<void> verifyPhoneOtp(String phoneE164, String code) =>
      _auth.verifyOTP(phone: phoneE164, token: code, type: OtpType.sms);

  @override
  Future<void> signInWithGoogle() async {
    final nativeGoogle = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
    if (!nativeGoogle) {
      // Web, Windows and macOS: browser sign-in, returning to the app through the redirect.
      await _auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _redirect,
        authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
      return;
    }
    final google = GoogleSignIn.instance;
    await google.initialize(
      serverClientId: Env.googleWebClientId.isEmpty ? null : Env.googleWebClientId,
      clientId: Env.googleIosClientId.isEmpty ? null : Env.googleIosClientId,
    );
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException('Google did not return an ID token.');
    }
    await _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken);
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> sendPasswordReset(String email) => _auth.resetPasswordForEmail(email, redirectTo: _redirect);
}
