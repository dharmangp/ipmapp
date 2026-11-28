import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/owner_console_repository.dart';

final ownerFirmsProvider =
    FutureProvider<List<OwnerFirm>>((ref) => ref.watch(ownerConsoleRepositoryProvider).listFirms());

final ownerPlansProvider =
    FutureProvider<List<PlanOption>>((ref) => ref.watch(ownerConsoleRepositoryProvider).listPlans());

final platformSettingsProvider =
    FutureProvider<Map<String, Object?>>((ref) => ref.watch(ownerConsoleRepositoryProvider).getSettings());
