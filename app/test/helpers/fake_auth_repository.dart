import 'dart:async';

import 'package:ipmapp/features/auth/data/auth_repository.dart';

/// Records calls instead of talking to Supabase.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.signedIn = false});

  final calls = <String, List<Object?>>{};
  Object? throwOnNext;
  bool signedIn;
  final _changes = StreamController<bool>.broadcast();

  /// Simulates a session starting or ending.
  void emitSignedIn(bool value) {
    signedIn = value;
    _changes.add(value);
  }

  Future<void> _record(String name, List<Object?> args) async {
    calls.putIfAbsent(name, () => []).add(args);
    final error = throwOnNext;
    if (error != null) {
      throwOnNext = null;
      throw error;
    }
  }

  int count(String name) => calls[name]?.length ?? 0;

  @override
  Stream<bool> signedInChanges() => _changes.stream;

  @override
  bool get isSignedIn => signedIn;

  @override
  Future<void> signUpWithEmail({
    required String fullName,
    required String firmName,
    required String email,
    required String phone,
    String? gstin,
    required String password,
  }) =>
      _record('signUpWithEmail', [fullName, firmName, email, phone, gstin, password]);

  @override
  Future<void> signInWithEmail(String email, String password) => _record('signInWithEmail', [email, password]);

  @override
  Future<void> sendPhoneOtp(String phoneE164) => _record('sendPhoneOtp', [phoneE164]);

  @override
  Future<void> verifyPhoneOtp(String phoneE164, String code) => _record('verifyPhoneOtp', [phoneE164, code]);

  @override
  Future<void> signInWithGoogle() => _record('signInWithGoogle', []);

  @override
  Future<void> signOut() => _record('signOut', []);

  @override
  Future<void> sendPasswordReset(String email) => _record('sendPasswordReset', [email]);
}
