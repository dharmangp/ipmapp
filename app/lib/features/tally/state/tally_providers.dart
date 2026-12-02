import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tally_repository.dart';
import '../models/tally.dart';

TallyRepository _repo(Ref ref) => ref.watch(tallyRepositoryProvider);

/// (firmId, type, from, to, includeExported).
final tallyVouchersProvider = FutureProvider.family<TallyData, (String, TallyVoucherType, DateTime, DateTime, bool)>(
    (ref, k) => _repo(ref).tallyVouchers(k.$1, k.$2, k.$3, k.$4, k.$5));

final tallyLedgersProvider = FutureProvider.family<List<TallyLedger>, String>((ref, firmId) => _repo(ref).listTallyLedgers(firmId));

final tallyExportsProvider = FutureProvider.family<List<TallyExportLog>, String>((ref, firmId) => _repo(ref).listTallyExports(firmId));
