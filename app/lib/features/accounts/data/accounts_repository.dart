import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../firm/data/firm_repository.dart' show guarded;
import '../../firm/state/session_controller.dart';
import '../../projects/data/projects_repository.dart' show projectFilesBucket;
import '../models/accounts.dart';

/// Public bucket for the firm logo (shown on shared invoices).
const firmPublicBucket = 'firm-public';

/// `{firm}/expenses/{expense}/{index}.jpg`: uploaded before the expense is recorded; a retry reuses the path.
String expensePhotoPath(String firmId, String expenseId, int index) => '$firmId/expenses/$expenseId/$index.jpg';

/// `{firm}/bills/{bill}/{index}.jpg`.
String billPhotoPath(String firmId, String billId, int index) => '$firmId/bills/$billId/$index.jpg';

/// One method per money RPC, named as the RPC in lower camel case, plus a few table reads and uploads.
abstract interface class AccountsRepository {
  // Setup
  Future<FirmProfile> getFirmProfile(String firmId);
  Future<void> updateFirmProfile(String firmId, Map<String, dynamic> profile);
  Future<List<CostHead>> listCostHeads(String firmId);
  Future<String> upsertCostHead(String firmId, Map<String, dynamic> head);
  Future<void> setProjectBudgets(String projectId, Map<String, int> amounts);
  Future<List<VendorRow>> listVendors(String firmId);
  Future<VendorDetail> getVendor(String vendorId);
  Future<String> upsertVendor(String firmId, Map<String, dynamic> vendor);
  Future<VendorBank?> getVendorBank(String vendorId);
  Future<void> setVendorBank(String vendorId, VendorBank bank);
  Future<List<({String name, String path})>> vendorFiles(String vendorId);

  /// Uploads to `{firm}/vendors/{vendor}/{uuid}.{ext}` and records it.
  Future<void> addVendorDocument(String firmId, String vendorId, String name, Uint8List bytes, String? mime);

  // Expenses and petty cash
  Future<String> recordExpense(Map<String, dynamic> expense);
  Future<void> updateExpense(Map<String, dynamic> expense);
  Future<void> decideExpense(String expenseId, bool approve, String? reason);
  Future<String> addPettyCash(String firmId, String userId, PettyMoveKind kind, int amountPaise, DateTime on, String? note);
  Future<int> pettyCashBalance(String firmId, String userId);
  Future<List<Expense>> listExpenses(String firmId, String filter);

  // Purchases
  Future<List<PurchaseOrder>> listPurchaseOrders(String firmId, String filter);
  Future<PurchaseOrder> getPurchaseOrder(String poId);
  Future<String> recordPurchaseBill(Map<String, dynamic> bill);
  Future<void> cancelPurchaseBill(String billId, String reason);
  Future<String> createVendorPayment(String vendorId, int amountPaise, Map<String, int> allocations, String? projectId, String? note);
  Future<List<VendorPayment>> listVendorPayments(String firmId, String filter);
  Future<void> allocateVendorAdvance(String paymentId, Map<String, int> allocations);
  Future<void> markPaymentPaid(String paymentId, DateTime paidOn, PayMode mode, String? reference);
  Future<void> confirmPayment(String paymentId);
  Future<void> rejectPayment(String paymentId, String reason);
  Future<List<QueueRow>> vendorPaymentQueue(String firmId);
  Future<List<AgeingRow>> vendorAgeing(String firmId);
  Future<String> settleVendor(String vendorId, DateTime upTo, bool writeOff, String? reason);
  Future<List<MissingGstBill>> missingGstBills(String firmId);

  // Spend
  Future<List<BudgetLine>> projectSpend(String projectId);
  Future<MoneyAlerts> moneyAlerts(String firmId);

  // Invoices and client billing
  Future<String> saveInvoiceDraft(Map<String, dynamic> invoice);
  Future<void> deleteInvoiceDraft(String invoiceId);
  Future<String> issueInvoice(String invoiceId, DateTime issueDate);
  Future<void> cancelInvoice(String invoiceId, String reason);
  Future<String> resetInvoiceLink(String invoiceId);
  Future<Invoice> getInvoice(String invoiceId);
  Future<List<InvoiceRow>> listInvoices(String firmId, String? projectId, String filter);
  Future<Invoice?> publicInvoice(String token);
  Future<List<({String id, String title, int amountPaise})>> approvedVariations(String projectId);
  Future<void> setBillingMilestones(String projectId, List<Milestone> milestones);
  Future<String> recordReceipt(Map<String, dynamic> receipt);
  Future<void> cancelReceipt(String receiptId, String reason);
  Future<void> allocateReceipt(String receiptId, Map<String, int> allocations);
  Future<ClientSummary> clientSummary(String projectId);

  // Ledgers
  Future<List<LedgerRow>> ledger(String firmId, String kind, String id, DateTime from, DateTime to);

  // Files
  Future<String> uploadExpensePhoto(String firmId, String expenseId, int index, Uint8List bytes);
  Future<String> uploadBillPhoto(String firmId, String billId, int index, Uint8List bytes);
  Future<String> uploadLogo(String firmId, Uint8List bytes);
  String logoUrl(String path);

  /// The logo's bytes for PDFs, or null when there is none or it can't be read.
  Future<Uint8List?> downloadLogo(String? path);
}

final accountsRepositoryProvider = Provider<AccountsRepository>((ref) {
  ref.watch(signedInScopeProvider);
  return SupabaseAccountsRepository(ref.watch(supabaseClientProvider));
});

class SupabaseAccountsRepository implements AccountsRepository {
  SupabaseAccountsRepository(this._client);

  final SupabaseClient _client;

  Future<T> _rpc<T>(String fn, [Map<String, dynamic>? params]) =>
      guarded(() async => await _client.rpc(fn, params: params) as T);

  Future<List<T>> _rows<T>(String fn, Map<String, dynamic> params, T Function(Map<String, dynamic>) parse) =>
      guarded(() async {
        final rows = await _client.rpc(fn, params: params) as List;
        return [for (final r in rows.cast<Map<String, dynamic>>()) parse(r)];
      });

  Future<String> _upload(String bucket, String path, Uint8List bytes, String contentType, {bool upsert = false}) =>
      guarded(() async {
        try {
          await _client.storage
              .from(bucket)
              .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: upsert));
        } on StorageException catch (e) {
          // A retry after a lost response: the object is already there.
          if (upsert || (e.statusCode != '409' && !e.message.toLowerCase().contains('exists'))) rethrow;
        }
        return path;
      });

  @override
  Future<FirmProfile> getFirmProfile(String firmId) => guarded(() async =>
      FirmProfile.fromJson(await _client.rpc('get_firm_profile', params: {'p_firm': firmId}) as Map<String, dynamic>));

  @override
  Future<void> updateFirmProfile(String firmId, Map<String, dynamic> profile) =>
      _rpc('update_firm_profile', {'p_firm': firmId, 'p': profile});

  @override
  Future<List<CostHead>> listCostHeads(String firmId) => guarded(() async {
        final rows = await _client.from('cost_heads').select().eq('firm_id', firmId).order('position', ascending: true);
        return [for (final r in rows) CostHead.fromJson(r)];
      });

  @override
  Future<String> upsertCostHead(String firmId, Map<String, dynamic> head) =>
      _rpc('upsert_cost_head', {'p_firm': firmId, 'p': head});

  @override
  Future<void> setProjectBudgets(String projectId, Map<String, int> amounts) =>
      _rpc('set_project_budgets', {'p_project': projectId, 'p_rows': amounts});

  @override
  Future<List<VendorRow>> listVendors(String firmId) => _rows('list_vendors', {'p_firm': firmId}, VendorRow.fromJson);

  @override
  Future<VendorDetail> getVendor(String vendorId) => guarded(() async =>
      VendorDetail.fromJson(await _client.from('vendors').select().eq('id', vendorId).single()));

  @override
  Future<String> upsertVendor(String firmId, Map<String, dynamic> vendor) =>
      _rpc('upsert_vendor', {'p_firm_id': firmId, 'p_vendor': vendor});

  @override
  Future<VendorBank?> getVendorBank(String vendorId) => guarded(() async {
        final r = await _client.from('vendor_bank_details').select().eq('vendor_id', vendorId).maybeSingle();
        return r == null ? null : VendorBank.fromJson(r);
      });

  @override
  Future<void> setVendorBank(String vendorId, VendorBank bank) =>
      _rpc('set_vendor_bank', {'p_vendor': vendorId, 'p': bank.toJson()});

  @override
  Future<List<({String name, String path})>> vendorFiles(String vendorId) => guarded(() async {
        final rows = await _client.from('vendor_files').select('name, path').eq('vendor_id', vendorId).order('created_at', ascending: true);
        return [for (final r in rows) (name: r['name'] as String, path: r['path'] as String)];
      });

  @override
  Future<void> addVendorDocument(String firmId, String vendorId, String name, Uint8List bytes, String? mime) => guarded(() async {
        final dot = name.lastIndexOf('.');
        final ext = dot < 0 ? 'bin' : name.substring(dot + 1).toLowerCase();
        final path = '$firmId/vendors/$vendorId/${const Uuid().v4()}.$ext';
        await _upload(projectFilesBucket, path, bytes, mime ?? 'application/octet-stream');
        await _client.rpc('add_vendor_file', params: {'p_vendor': vendorId, 'p_path': path, 'p_name': name, 'p_mime': mime});
      });

  @override
  Future<String> recordExpense(Map<String, dynamic> expense) => _rpc('record_expense', {'p': expense});

  @override
  Future<void> updateExpense(Map<String, dynamic> expense) => _rpc('update_expense', {'p': expense});

  @override
  Future<void> decideExpense(String expenseId, bool approve, String? reason) =>
      _rpc('decide_expense', {'p_expense': expenseId, 'p_approve': approve, 'p_reason': reason});

  @override
  Future<String> addPettyCash(String firmId, String userId, PettyMoveKind kind, int amountPaise, DateTime on, String? note) =>
      _rpc('add_petty_cash', {
        'p_firm': firmId, 'p_user': userId, 'p_kind': kind.db, 'p_amount': amountPaise, 'p_on': dbDay(on), 'p_note': note,
      });

  @override
  Future<int> pettyCashBalance(String firmId, String userId) =>
      guarded(() async => ((await _client.rpc('petty_cash_balance', params: {'p_firm': firmId, 'p_user': userId})) as num).toInt());

  @override
  Future<List<Expense>> listExpenses(String firmId, String filter) =>
      _rows('list_expenses', {'p_firm': firmId, 'p_filter': filter}, Expense.fromJson);

  @override
  Future<List<PurchaseOrder>> listPurchaseOrders(String firmId, String filter) =>
      _rows('list_purchase_orders', {'p_firm': firmId, 'p_filter': filter}, PurchaseOrder.fromJson);

  @override
  Future<PurchaseOrder> getPurchaseOrder(String poId) => guarded(() async =>
      PurchaseOrder.fromJson(await _client.rpc('get_purchase_order', params: {'p_po': poId}) as Map<String, dynamic>));

  @override
  Future<String> recordPurchaseBill(Map<String, dynamic> bill) => _rpc('record_purchase_bill', {'p': bill});

  @override
  Future<void> cancelPurchaseBill(String billId, String reason) =>
      _rpc('cancel_purchase_bill', {'p_bill': billId, 'p_reason': reason});

  @override
  Future<String> createVendorPayment(String vendorId, int amountPaise, Map<String, int> allocations, String? projectId,
          String? note) =>
      _rpc('create_vendor_payment', {
        'p_vendor': vendorId, 'p_amount': amountPaise, 'p_allocations': allocations, 'p_project': projectId, 'p_note': note,
      });

  @override
  Future<List<VendorPayment>> listVendorPayments(String firmId, String filter) =>
      _rows('list_vendor_payments', {'p_firm': firmId, 'p_filter': filter}, VendorPayment.fromJson);

  @override
  Future<void> markPaymentPaid(String paymentId, DateTime paidOn, PayMode mode, String? reference) => _rpc('mark_payment_paid',
      {'p_payment': paymentId, 'p_paid_on': dbDay(paidOn), 'p_mode': mode.db, 'p_reference': reference});

  @override
  Future<void> confirmPayment(String paymentId) => _rpc('confirm_payment', {'p_payment': paymentId});

  @override
  Future<void> rejectPayment(String paymentId, String reason) =>
      _rpc('reject_payment', {'p_payment': paymentId, 'p_reason': reason});

  @override
  Future<List<QueueRow>> vendorPaymentQueue(String firmId) =>
      _rows('vendor_payment_queue', {'p_firm': firmId}, QueueRow.fromJson);

  @override
  Future<List<AgeingRow>> vendorAgeing(String firmId) => _rows('vendor_ageing', {'p_firm': firmId}, AgeingRow.fromJson);

  @override
  Future<String> settleVendor(String vendorId, DateTime upTo, bool writeOff, String? reason) => _rpc('settle_vendor',
      {'p_vendor': vendorId, 'p_up_to': dbDay(upTo), 'p_write_off': writeOff, 'p_reason': reason});

  @override
  Future<List<MissingGstBill>> missingGstBills(String firmId) =>
      _rows('missing_gst_bills', {'p_firm': firmId}, MissingGstBill.fromJson);

  @override
  Future<List<BudgetLine>> projectSpend(String projectId) =>
      _rows('project_spend', {'p_project': projectId}, BudgetLine.fromJson);

  @override
  Future<MoneyAlerts> moneyAlerts(String firmId) => guarded(() async =>
      MoneyAlerts.fromJson(await _client.rpc('money_alerts', params: {'p_firm': firmId}) as Map<String, dynamic>));

  @override
  Future<String> saveInvoiceDraft(Map<String, dynamic> invoice) => _rpc('save_invoice_draft', {'p': invoice});

  @override
  Future<void> deleteInvoiceDraft(String invoiceId) => _rpc('delete_invoice_draft', {'p_invoice': invoiceId});

  @override
  Future<String> issueInvoice(String invoiceId, DateTime issueDate) =>
      _rpc('issue_invoice', {'p_invoice': invoiceId, 'p_issue_date': dbDay(issueDate)});

  @override
  Future<void> cancelInvoice(String invoiceId, String reason) =>
      _rpc('cancel_invoice', {'p_invoice': invoiceId, 'p_reason': reason});

  @override
  Future<String> resetInvoiceLink(String invoiceId) => _rpc('reset_invoice_link', {'p_invoice': invoiceId});

  @override
  Future<Invoice> getInvoice(String invoiceId) => guarded(() async =>
      Invoice.fromJson(await _client.rpc('get_invoice', params: {'p_invoice': invoiceId}) as Map<String, dynamic>));

  @override
  Future<List<InvoiceRow>> listInvoices(String firmId, String? projectId, String filter) =>
      _rows('list_invoices', {'p_firm': firmId, 'p_project': projectId, 'p_filter': filter}, InvoiceRow.fromJson);

  @override
  Future<Invoice?> publicInvoice(String token) => guarded(() async {
        final j = await _client.rpc('public_invoice', params: {'p_token': token});
        return j == null ? null : Invoice.fromJson(j as Map<String, dynamic>);
      });

  @override
  Future<List<({String id, String title, int amountPaise})>> approvedVariations(String projectId) => guarded(() async {
        final rows = await _client
            .from('variations')
            .select('id, title, amount_paise')
            .eq('project_id', projectId)
            .eq('status', 'approved')
            .order('created_at', ascending: true);
        return [
          for (final r in rows) (id: r['id'] as String, title: r['title'] as String, amountPaise: (r['amount_paise'] as num).toInt()),
        ];
      });

  @override
  Future<void> setBillingMilestones(String projectId, List<Milestone> milestones) =>
      _rpc('set_billing_milestones', {'p_project': projectId, 'p_rows': [for (final m in milestones) m.toJson()]});

  @override
  Future<String> recordReceipt(Map<String, dynamic> receipt) => _rpc('record_receipt', {'p': receipt});

  @override
  Future<void> allocateVendorAdvance(String paymentId, Map<String, int> allocations) =>
      _rpc('allocate_vendor_advance', {'p_payment': paymentId, 'p_allocations': allocations});

  @override
  Future<void> allocateReceipt(String receiptId, Map<String, int> allocations) =>
      _rpc('allocate_receipt', {'p_receipt': receiptId, 'p_allocations': allocations});

  @override
  Future<void> cancelReceipt(String receiptId, String reason) =>
      _rpc('cancel_receipt', {'p_receipt': receiptId, 'p_reason': reason});

  @override
  Future<ClientSummary> clientSummary(String projectId) => guarded(() async =>
      ClientSummary.fromJson(await _client.rpc('client_summary', params: {'p_project': projectId}) as Map<String, dynamic>));

  @override
  Future<List<LedgerRow>> ledger(String firmId, String kind, String id, DateTime from, DateTime to) => _rows('ledger',
      {'p_firm': firmId, 'p_kind': kind, 'p_id': id, 'p_from': dbDay(from), 'p_to': dbDay(to)}, LedgerRow.fromJson);

  @override
  Future<String> uploadExpensePhoto(String firmId, String expenseId, int index, Uint8List bytes) =>
      _upload(projectFilesBucket, expensePhotoPath(firmId, expenseId, index), bytes, 'image/jpeg');

  @override
  Future<String> uploadBillPhoto(String firmId, String billId, int index, Uint8List bytes) =>
      _upload(projectFilesBucket, billPhotoPath(firmId, billId, index), bytes, 'image/jpeg');

  @override
  Future<String> uploadLogo(String firmId, Uint8List bytes) =>
      _upload(firmPublicBucket, '$firmId/logo.png', bytes, 'image/png', upsert: true);

  @override
  String logoUrl(String path) => _client.storage.from(firmPublicBucket).getPublicUrl(path);

  @override
  Future<Uint8List?> downloadLogo(String? path) async {
    if (path == null) return null;
    try {
      return await _client.storage.from(firmPublicBucket).download(path);
    } catch (_) {
      return null;
    }
  }
}
