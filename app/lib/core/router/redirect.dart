import '../../features/firm/state/session_snapshot.dart';

const publicRoutes = {'/sign-in', '/sign-up', '/otp', '/check-email', '/forgot-password'};

/// Where the router should send the user, or null to stay. Pure, so it is tested directly.
String? resolveRedirect(SessionSnapshot s, String location) {
  // 0. A shared invoice link opens for anyone, signed in or not.
  if (location.startsWith('/i/')) return null;

  // 1. Still loading, or loading failed (splash offers retry).
  if (s.loading || (s.signedIn && s.loadError != null)) {
    return location == '/splash' ? null : '/splash';
  }

  final isPublic = publicRoutes.contains(location);

  // 2. Signed out.
  if (!s.signedIn) return isPublic ? null : '/sign-in';

  // 3. Signed in on a public route or the splash.
  if (isPublic || location == '/splash') return '/';

  // 4. Owner console is for platform admins only.
  final isOwnerRoute = location == '/owner' || location.startsWith('/owner/');
  if (isOwnerRoute && !s.isPlatformAdmin) return '/';

  // 5. No firm yet.
  if (s.firms.isEmpty) {
    if (s.isPlatformAdmin && isOwnerRoute) return null;
    return location == '/onboarding/create-firm' ? null : '/onboarding/create-firm';
  }

  // 6. No valid active firm (never chosen, or no longer a member).
  final activeOk = s.activeFirmId != null && s.firmIds.contains(s.activeFirmId);
  if (!activeOk && location != '/select-firm') return '/select-firm';

  // 7. Stay.
  return null;
}
