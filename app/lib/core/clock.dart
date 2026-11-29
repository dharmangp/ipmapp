import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Now", injectable so tests can fix the date (overdue flags, banners).
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);
