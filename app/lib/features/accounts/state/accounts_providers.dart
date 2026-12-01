import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/state/session_controller.dart';
import '../data/accounts_repository.dart';
import '../models/accounts.dart';

AccountsRepository _repo(Ref ref) => ref.watch(accountsRepositoryProvider);

final firmProfileProvider = FutureProvider.family<FirmProfile, String>((ref, firmId) => _repo(ref).getFirmProfile(firmId));

final costHeadsProvider = FutureProvider.family<List<CostHead>, String>((ref, firmId) => _repo(ref).listCostHeads(firmId));

final vendorsProvider = FutureProvider.family<List<VendorRow>, String>((ref, firmId) => _repo(ref).listVendors(firmId));

/// (firmId, filter): mine | to_approve | all.
final expensesProvider =
    FutureProvider.family<List<Expense>, (String, String)>((ref, k) => _repo(ref).listExpenses(k.$1, k.$2));

/// (firmId, userId).
final pettyBalanceProvider =
    FutureProvider.family<int, (String, String)>((ref, k) => _repo(ref).pettyCashBalance(k.$1, k.$2));

/// (firmId, filter): open | received | unbilled | all.
final purchaseOrdersProvider =
    FutureProvider.family<List<PurchaseOrder>, (String, String)>((ref, k) => _repo(ref).listPurchaseOrders(k.$1, k.$2));

final purchaseOrderProvider = FutureProvider.family<PurchaseOrder, String>((ref, id) => _repo(ref).getPurchaseOrder(id));

final billQueueProvider = FutureProvider.family<List<QueueRow>, String>((ref, firmId) => _repo(ref).vendorPaymentQueue(firmId));

final missingGstBillsProvider =
    FutureProvider.family<List<MissingGstBill>, String>((ref, firmId) => _repo(ref).missingGstBills(firmId));

final vendorAgeingProvider = FutureProvider.family<List<AgeingRow>, String>((ref, firmId) => _repo(ref).vendorAgeing(firmId));

/// (firmId, filter): all | to_pay | to_confirm.
final vendorPaymentsProvider =
    FutureProvider.family<List<VendorPayment>, (String, String)>((ref, k) => _repo(ref).listVendorPayments(k.$1, k.$2));

final projectSpendProvider = FutureProvider.family<List<BudgetLine>, String>((ref, projectId) => _repo(ref).projectSpend(projectId));

/// (firmId, projectId or null, filter): draft | issued | unpaid | all.
final invoicesProvider = FutureProvider.family<List<InvoiceRow>, (String, String?, String)>(
    (ref, k) => _repo(ref).listInvoices(k.$1, k.$2, k.$3));

final invoiceProvider = FutureProvider.family<Invoice, String>((ref, id) => _repo(ref).getInvoice(id));

final clientSummaryProvider =
    FutureProvider.family<ClientSummary, String>((ref, projectId) => _repo(ref).clientSummary(projectId));

/// (firmId, kind, id, from, to).
final ledgerProvider = FutureProvider.family<List<LedgerRow>, (String, String, String, DateTime, DateTime)>(
    (ref, k) => _repo(ref).ledger(k.$1, k.$2, k.$3, k.$4, k.$5));

final moneyAlertsProvider = FutureProvider.family<MoneyAlerts, String>((ref, firmId) => _repo(ref).moneyAlerts(firmId));

/// Re-reads every money list after a write.
void refreshMoney(WidgetRef ref) {
  ref.invalidate(firmProfileProvider);
  ref.invalidate(costHeadsProvider);
  ref.invalidate(vendorsProvider);
  ref.invalidate(expensesProvider);
  ref.invalidate(pettyBalanceProvider);
  ref.invalidate(purchaseOrdersProvider);
  ref.invalidate(purchaseOrderProvider);
  ref.invalidate(billQueueProvider);
  ref.invalidate(missingGstBillsProvider);
  ref.invalidate(vendorAgeingProvider);
  ref.invalidate(vendorPaymentsProvider);
  ref.invalidate(projectSpendProvider);
  ref.invalidate(invoicesProvider);
  ref.invalidate(invoiceProvider);
  ref.invalidate(clientSummaryProvider);
  ref.invalidate(ledgerProvider);
  ref.invalidate(moneyAlertsProvider);
}

/// The signed-in user's id, or null (no session, or in tests without Supabase).
final currentUserIdProvider = Provider<String?>((ref) {
  ref.watch(signedInScopeProvider);
  try {
    return ref.watch(supabaseClientProvider).auth.currentUser?.id;
  } catch (_) {
    return null;
  }
});
