import '../models/firm.dart';

/// Everything routing needs to know about who is signed in and which firm they are working in.
class SessionSnapshot {
  const SessionSnapshot({
    required this.loading,
    required this.signedIn,
    required this.isPlatformAdmin,
    required this.firms,
    required this.activeFirmId,
    this.loadError,
  });

  factory SessionSnapshot.loading() => const SessionSnapshot(
      loading: true, signedIn: false, isPlatformAdmin: false, firms: [], activeFirmId: null);

  factory SessionSnapshot.signedOut() => const SessionSnapshot(
      loading: false, signedIn: false, isPlatformAdmin: false, firms: [], activeFirmId: null);

  final bool loading;
  final bool signedIn;
  final bool isPlatformAdmin;
  final List<FirmSummary> firms;
  final String? activeFirmId;

  /// Set when loading the session failed (e.g. no network). The splash screen offers a retry.
  final String? loadError;

  List<String> get firmIds => [for (final f in firms) f.id];

  FirmSummary? get activeFirm {
    for (final f in firms) {
      if (f.id == activeFirmId) return f;
    }
    return null;
  }

  SessionSnapshot copyWith({
    bool? loading,
    bool? signedIn,
    bool? isPlatformAdmin,
    List<FirmSummary>? firms,
    String? activeFirmId,
    bool clearActiveFirm = false,
    String? loadError,
    bool clearLoadError = false,
  }) =>
      SessionSnapshot(
        loading: loading ?? this.loading,
        signedIn: signedIn ?? this.signedIn,
        isPlatformAdmin: isPlatformAdmin ?? this.isPlatformAdmin,
        firms: firms ?? this.firms,
        activeFirmId: clearActiveFirm ? null : (activeFirmId ?? this.activeFirmId),
        loadError: clearLoadError ? null : (loadError ?? this.loadError),
      );
}
