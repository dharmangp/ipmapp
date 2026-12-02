import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ai_repository.dart';
import '../models/ai.dart';

/// This month's AI requests for a firm against its plan's limit.
final aiUsageProvider = FutureProvider.family<AiUsage, String>((ref, firmId) => ref.watch(aiRepositoryProvider).aiUsageMonth(firmId));
