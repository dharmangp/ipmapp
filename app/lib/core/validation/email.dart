final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// A practical email check (same shape the server accepts for invitations).
bool isValidEmail(String s) => _email.hasMatch(s.trim());
