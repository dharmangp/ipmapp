import '../../labour/models/labour.dart' show PayMode, PaymentStatus, dbDay;

export '../../labour/models/labour.dart' show PayMode, PaymentStatus, dbDay;

DateTime _date(Object? v) => DateTime.parse(v as String);
DateTime? _dateOrNull(Object? v) => v == null ? null : DateTime.parse(v as String);
DateTime _ts(Object? v) => DateTime.parse(v as String).toLocal();
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
int? _intOrNull(Object? v) => (v as num?)?.toInt();
double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
List<Map<String, dynamic>> _list(Object? v) => [for (final e in (v as List? ?? const [])) e as Map<String, dynamic>];

enum ExpenseStatus {
  submitted('submitted'),
  approved('approved'),
  rejected('rejected');

  const ExpenseStatus(this.db);
  final String db;
  static ExpenseStatus fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum PoStatus {
  open('open'),
  received('received'),
  cancelled('cancelled');

  const PoStatus(this.db);
  final String db;
  static PoStatus fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum InvoiceKind {
  taxInvoice('tax_invoice', 'INV'),
  proforma('proforma', 'PI'),
  creditNote('credit_note', 'CN');

  const InvoiceKind(this.db, this.prefix);
  final String db;
  final String prefix;
  static InvoiceKind fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum InvoiceStatus {
  draft('draft'),
  issued('issued'),
  cancelled('cancelled');

  const InvoiceStatus(this.db);
  final String db;
  static InvoiceStatus fromDb(String v) => values.firstWhere((e) => e.db == v);
}

enum PettyMoveKind {
  topup('topup'),
  returned('return');

  const PettyMoveKind(this.db);
  final String db;
}

/// The GST rates an invoice or bill line may carry.
const gstRates = <double>[0, 0.25, 3, 5, 12, 18, 28, 40];

class CostHead {
  const CostHead({required this.id, required this.name, this.systemKey, this.position = 0, this.active = true});

  factory CostHead.fromJson(Map<String, dynamic> j) => CostHead(
        id: j['id'] as String,
        name: j['name'] as String,
        systemKey: j['system_key'] as String?,
        position: _int(j['position']),
        active: j['active'] as bool? ?? true,
      );

  final String id;
  final String name;
  final String? systemKey;
  final int position;
  final bool active;
}

/// One row of `project_spend`.
class BudgetLine {
  const BudgetLine({
    required this.costHeadId,
    required this.name,
    this.systemKey,
    this.budgetPaise,
    required this.spentPaise,
    this.committedPaise = 0,
    this.over = false,
  });

  factory BudgetLine.fromJson(Map<String, dynamic> j) => BudgetLine(
        costHeadId: j['cost_head_id'] as String,
        name: j['name'] as String,
        systemKey: j['system_key'] as String?,
        budgetPaise: _intOrNull(j['budget_paise']),
        spentPaise: _int(j['spent_paise']),
        committedPaise: _int(j['committed_paise']),
        over: j['over'] as bool? ?? false,
      );

  final String costHeadId;
  final String name;
  final String? systemKey;
  final int? budgetPaise;
  final int spentPaise;
  final int committedPaise;
  final bool over;
}

class FirmProfile {
  const FirmProfile({
    required this.id,
    required this.name,
    this.legalName,
    this.address,
    this.phone,
    this.email,
    this.gstin,
    this.stateCode,
    this.logoPath,
    this.invoiceTerms,
    this.expenseCapPaise,
    this.bankName,
    this.bankAccount,
    this.bankIfsc,
    this.upiId,
  });

  factory FirmProfile.fromJson(Map<String, dynamic> j) => FirmProfile(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? '',
        legalName: j['legal_name'] as String?,
        address: j['address'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        gstin: j['gstin'] as String?,
        stateCode: j['state_code'] as String?,
        logoPath: j['logo_path'] as String?,
        invoiceTerms: j['invoice_terms'] as String?,
        expenseCapPaise: _intOrNull(j['expense_cap_paise']),
        bankName: j['bank_name'] as String?,
        bankAccount: j['bank_account'] as String?,
        bankIfsc: j['bank_ifsc'] as String?,
        upiId: j['upi_id'] as String?,
      );

  final String id;
  final String name;
  final String? legalName;
  final String? address;
  final String? phone;
  final String? email;
  final String? gstin;
  final String? stateCode;
  final String? logoPath;
  final String? invoiceTerms;
  final int? expenseCapPaise;
  final String? bankName;
  final String? bankAccount;
  final String? bankIfsc;
  final String? upiId;

  /// The name printed on invoices.
  String get displayName => legalName ?? name;
}

class VendorRow {
  const VendorRow({
    required this.id,
    required this.name,
    this.phone,
    this.gstin,
    this.stateCode,
    this.creditDays = 0,
    this.rating,
    this.active = true,
    this.outstandingPaise,
  });

  factory VendorRow.fromJson(Map<String, dynamic> j) => VendorRow(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        gstin: j['gstin'] as String?,
        stateCode: j['state_code'] as String?,
        creditDays: _int(j['credit_days']),
        rating: _intOrNull(j['rating']),
        active: j['active'] as bool? ?? true,
        outstandingPaise: _intOrNull(j['outstanding_paise']),
      );

  final String id;
  final String name;
  final String? phone;
  final String? gstin;
  final String? stateCode;
  final int creditDays;
  final int? rating;
  final bool active;
  final int? outstandingPaise;
}

/// The full vendor master as stored (a table read).
class VendorDetail {
  const VendorDetail({
    required this.id,
    required this.name,
    this.phone,
    this.gstin,
    this.contactName,
    this.email,
    this.address,
    this.stateCode,
    this.creditDays = 0,
    this.rating,
    this.active = true,
    this.notes,
  });

  factory VendorDetail.fromJson(Map<String, dynamic> j) => VendorDetail(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        gstin: j['gstin'] as String?,
        contactName: j['contact_name'] as String?,
        email: j['email'] as String?,
        address: j['address'] as String?,
        stateCode: j['state_code'] as String?,
        creditDays: _int(j['credit_days']),
        rating: _intOrNull(j['rating']),
        active: j['active'] as bool? ?? true,
        notes: j['notes'] as String?,
      );

  final String id;
  final String name;
  final String? phone;
  final String? gstin;
  final String? contactName;
  final String? email;
  final String? address;
  final String? stateCode;
  final int creditDays;
  final int? rating;
  final bool active;
  final String? notes;
}

class VendorBank {
  const VendorBank({this.bankName, this.accountNo, this.ifsc, this.upiId});

  factory VendorBank.fromJson(Map<String, dynamic> j) => VendorBank(
        bankName: j['bank_name'] as String?,
        accountNo: j['account_no'] as String?,
        ifsc: j['ifsc'] as String?,
        upiId: j['upi_id'] as String?,
      );

  final String? bankName;
  final String? accountNo;
  final String? ifsc;
  final String? upiId;

  Map<String, dynamic> toJson() => {'bank_name': bankName, 'account_no': accountNo, 'ifsc': ifsc, 'upi_id': upiId};
}

class Expense {
  const Expense({
    required this.id,
    required this.projectId,
    required this.projectName,
    required this.costHeadId,
    required this.costHeadName,
    required this.amountPaise,
    required this.spentOn,
    required this.description,
    this.vendorName,
    this.pettyCash = false,
    this.photoPaths = const [],
    required this.status,
    this.submittedByName,
    this.mine = false,
    this.rejectReason,
    this.overBudget = false,
    this.overCap = false,
  });

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String,
        projectId: j['project_id'] as String,
        projectName: j['project_name'] as String? ?? '',
        costHeadId: j['cost_head_id'] as String,
        costHeadName: j['cost_head_name'] as String? ?? '',
        amountPaise: _int(j['amount_paise']),
        spentOn: _date(j['spent_on']),
        description: j['description'] as String? ?? '',
        vendorName: j['vendor_name'] as String?,
        pettyCash: j['petty_cash'] as bool? ?? false,
        photoPaths: [for (final p in (j['photo_paths'] as List? ?? const [])) p as String],
        status: ExpenseStatus.fromDb(j['status'] as String),
        submittedByName: j['submitted_by_name'] as String?,
        mine: j['mine'] as bool? ?? false,
        rejectReason: j['reject_reason'] as String?,
        overBudget: j['over_budget'] as bool? ?? false,
        overCap: j['over_cap'] as bool? ?? false,
      );

  final String id;
  final String projectId;
  final String projectName;
  final String costHeadId;
  final String costHeadName;
  final int amountPaise;
  final DateTime spentOn;
  final String description;
  final String? vendorName;
  final bool pettyCash;
  final List<String> photoPaths;
  final ExpenseStatus status;
  final String? submittedByName;
  final bool mine;
  final String? rejectReason;
  final bool overBudget;
  final bool overCap;
}

class PoLine {
  const PoLine({
    required this.id,
    required this.itemName,
    this.unit,
    required this.qty,
    required this.ratePaise,
    this.receivedQty,
    this.varianceQty,
  });

  factory PoLine.fromJson(Map<String, dynamic> j) => PoLine(
        id: j['id'] as String,
        itemName: j['item_name'] as String? ?? '',
        unit: j['unit'] as String?,
        qty: _num(j['qty']),
        ratePaise: _int(j['rate_paise']),
        receivedQty: (j['received_qty'] as num?)?.toDouble(),
        varianceQty: (j['variance_qty'] as num?)?.toDouble(),
      );

  final String id;
  final String itemName;
  final String? unit;
  final double qty;
  final int ratePaise;
  final double? receivedQty;
  final double? varianceQty;
}

class PurchaseOrder {
  const PurchaseOrder({
    required this.id,
    required this.number,
    required this.status,
    required this.vendorId,
    required this.vendorName,
    this.locationName,
    this.projectId,
    this.requestNumber,
    this.totalPaise = 0,
    this.grnNumber,
    this.receivedOn,
    this.hasVariance = false,
    this.billed = false,
    this.lines = const [],
  });

  factory PurchaseOrder.fromJson(Map<String, dynamic> j) => PurchaseOrder(
        id: j['id'] as String,
        number: _int(j['number']),
        status: PoStatus.fromDb(j['status'] as String),
        vendorId: j['vendor_id'] as String,
        vendorName: j['vendor_name'] as String? ?? '',
        locationName: j['location_name'] as String?,
        projectId: j['project_id'] as String?,
        requestNumber: _intOrNull(j['request_number']),
        totalPaise: _int(j['total_paise']),
        grnNumber: _intOrNull(j['grn_number'] ?? (j['grn'] as Map<String, dynamic>?)?['number']),
        receivedOn: _dateOrNull(j['received_on'] ?? (j['grn'] as Map<String, dynamic>?)?['received_on']),
        hasVariance: j['has_variance'] as bool? ?? (j['grn'] as Map<String, dynamic>?)?['has_variance'] as bool? ?? false,
        billed: j['billed'] as bool? ?? false,
        lines: [for (final l in _list(j['lines'])) PoLine.fromJson(l)],
      );

  final String id;
  final int number;
  final PoStatus status;
  final String vendorId;
  final String vendorName;
  final String? locationName;
  final String? projectId;
  final int? requestNumber;
  final int totalPaise;
  final int? grnNumber;
  final DateTime? receivedOn;
  final bool hasVariance;
  final bool billed;
  final List<PoLine> lines;

  String get label => 'PO-${number.toString().padLeft(4, '0')}';
  String? get grnLabel => grnNumber == null ? null : 'GRN-${grnNumber.toString().padLeft(4, '0')}';
}

/// A bill line as entered (sent to `record_purchase_bill`).
class BillLineInput {
  const BillLineInput({this.poLineId, required this.description, required this.qty, required this.ratePaise, this.gstRate = 18});

  final String? poLineId;
  final String description;
  final double qty;
  final int ratePaise;
  final double gstRate;

  Map<String, dynamic> toJson() => {
        if (poLineId != null) 'po_line_id': poLineId,
        'description': description,
        'qty': qty,
        'rate_paise': ratePaise,
        'gst_rate': gstRate,
      };
}

class QueueRow {
  const QueueRow({
    required this.billId,
    required this.vendorId,
    required this.vendorName,
    required this.billNo,
    required this.billDate,
    required this.dueDate,
    this.daysOverdue = 0,
    required this.outstandingPaise,
    this.projectName,
  });

  factory QueueRow.fromJson(Map<String, dynamic> j) => QueueRow(
        billId: j['bill_id'] as String,
        vendorId: j['vendor_id'] as String,
        vendorName: j['vendor_name'] as String? ?? '',
        billNo: j['bill_no'] as String,
        billDate: _date(j['bill_date']),
        dueDate: _date(j['due_date']),
        daysOverdue: _int(j['days_overdue']),
        outstandingPaise: _int(j['outstanding_paise']),
        projectName: j['project_name'] as String?,
      );

  final String billId;
  final String vendorId;
  final String vendorName;
  final String billNo;
  final DateTime billDate;
  final DateTime dueDate;
  final int daysOverdue;
  final int outstandingPaise;
  final String? projectName;
}

class AgeingRow {
  const AgeingRow({
    required this.vendorId,
    required this.vendorName,
    this.notDue = 0,
    this.d1to30 = 0,
    this.d31to60 = 0,
    this.d61to90 = 0,
    this.d90plus = 0,
    this.advancePaise = 0,
    this.outstandingPaise = 0,
  });

  factory AgeingRow.fromJson(Map<String, dynamic> j) => AgeingRow(
        vendorId: j['vendor_id'] as String,
        vendorName: j['vendor_name'] as String? ?? '',
        notDue: _int(j['not_due']),
        d1to30: _int(j['d1_30']),
        d31to60: _int(j['d31_60']),
        d61to90: _int(j['d61_90']),
        d90plus: _int(j['d90_plus']),
        advancePaise: _int(j['advance_paise']),
        outstandingPaise: _int(j['outstanding_paise']),
      );

  final String vendorId;
  final String vendorName;
  final int notDue;
  final int d1to30;
  final int d31to60;
  final int d61to90;
  final int d90plus;
  final int advancePaise;
  final int outstandingPaise;
}

class VendorPayment {
  const VendorPayment({
    required this.id,
    required this.vendorId,
    required this.vendorName,
    required this.status,
    required this.amountPaise,
    this.projectName,
    this.note,
    this.paidOn,
    this.mode,
    this.reference,
    this.markedByMe = false,
    this.allocations = const [],
    this.unallocatedPaise = 0,
    required this.createdAt,
  });

  factory VendorPayment.fromJson(Map<String, dynamic> j) => VendorPayment(
        id: j['id'] as String,
        vendorId: j['vendor_id'] as String,
        vendorName: j['party_name'] as String? ?? '',
        status: PaymentStatus.fromDb(j['status'] as String),
        amountPaise: _int(j['amount_paise']),
        projectName: j['project_name'] as String?,
        note: j['note'] as String?,
        paidOn: _dateOrNull(j['paid_on']),
        mode: j['mode'] == null ? null : PayMode.fromDb(j['mode'] as String),
        reference: j['reference'] as String?,
        markedByMe: j['marked_by_me'] as bool? ?? false,
        allocations: [
          for (final a in _list(j['allocations'])) (billNo: a['bill_no'] as String, amountPaise: _int(a['amount_paise'])),
        ],
        unallocatedPaise: _int(j['unallocated_paise']),
        createdAt: _ts(j['created_at']),
      );

  final String id;
  final String vendorId;
  final String vendorName;
  final PaymentStatus status;
  final int amountPaise;
  final String? projectName;
  final String? note;
  final DateTime? paidOn;
  final PayMode? mode;
  final String? reference;
  final bool markedByMe;
  final List<({String billNo, int amountPaise})> allocations;
  final int unallocatedPaise;
  final DateTime createdAt;
}

class MissingGstBill {
  const MissingGstBill({required this.poId, required this.poNumber, required this.vendorName, this.requestNumber, this.deliveredAt});

  factory MissingGstBill.fromJson(Map<String, dynamic> j) => MissingGstBill(
        poId: j['po_id'] as String,
        poNumber: _int(j['po_number']),
        vendorName: j['vendor_name'] as String? ?? '',
        requestNumber: _intOrNull(j['request_number']),
        deliveredAt: j['delivered_at'] == null ? null : _ts(j['delivered_at']),
      );

  final String poId;
  final int poNumber;
  final String vendorName;
  final int? requestNumber;
  final DateTime? deliveredAt;
}

/// The firm block printed on an invoice.
class InvoiceFirm {
  const InvoiceFirm({
    required this.name,
    this.address,
    this.phone,
    this.email,
    this.gstin,
    this.stateCode,
    this.logoPath,
    this.invoiceTerms,
    this.bankName,
    this.bankAccount,
    this.bankIfsc,
    this.upiId,
  });

  factory InvoiceFirm.fromJson(Map<String, dynamic>? j) => InvoiceFirm(
        name: j?['name'] as String? ?? '',
        address: j?['address'] as String?,
        phone: j?['phone'] as String?,
        email: j?['email'] as String?,
        gstin: j?['gstin'] as String?,
        stateCode: j?['state_code'] as String?,
        logoPath: j?['logo_path'] as String?,
        invoiceTerms: j?['invoice_terms'] as String?,
        bankName: j?['bank_name'] as String?,
        bankAccount: j?['bank_account'] as String?,
        bankIfsc: j?['bank_ifsc'] as String?,
        upiId: j?['upi_id'] as String?,
      );

  final String name;
  final String? address;
  final String? phone;
  final String? email;
  final String? gstin;
  final String? stateCode;
  final String? logoPath;
  final String? invoiceTerms;
  final String? bankName;
  final String? bankAccount;
  final String? bankIfsc;
  final String? upiId;
}

class InvoiceLine {
  const InvoiceLine({
    required this.description,
    this.hsnSac,
    required this.qty,
    this.unit,
    required this.ratePaise,
    this.gstRate = 18,
    this.taxablePaise = 0,
    this.taxPaise = 0,
    this.variationId,
    this.milestoneId,
    this.boqLineId,
  });

  factory InvoiceLine.fromJson(Map<String, dynamic> j, [Map<String, dynamic>? refs]) => InvoiceLine(
        description: j['description'] as String? ?? '',
        hsnSac: j['hsn_sac'] as String?,
        qty: _num(j['qty']),
        unit: j['unit'] as String?,
        ratePaise: _int(j['rate_paise']),
        gstRate: _num(j['gst_rate']),
        taxablePaise: _int(j['taxable_paise']),
        taxPaise: _int(j['tax_paise']),
        variationId: refs?['variation_id'] as String?,
        milestoneId: refs?['milestone_id'] as String?,
        boqLineId: refs?['boq_line_id'] as String?,
      );

  final String description;
  final String? hsnSac;
  final double qty;
  final String? unit;
  final int ratePaise;
  final double gstRate;
  final int taxablePaise;
  final int taxPaise;
  final String? variationId;
  final String? milestoneId;

  /// The BOQ line a running-bill line bills (Stage 7B); kept through edits.
  final String? boqLineId;

  Map<String, dynamic> toJson() => {
        'description': description,
        'hsn_sac': hsnSac,
        'qty': qty,
        'unit': unit,
        'rate_paise': ratePaise,
        'gst_rate': gstRate,
        if (variationId != null) 'variation_id': variationId,
        if (milestoneId != null) 'milestone_id': milestoneId,
        if (boqLineId != null) 'boq_line_id': boqLineId,
      };

  InvoiceLine copyWith({String? description, String? hsnSac, double? qty, String? unit, int? ratePaise, double? gstRate}) =>
      InvoiceLine(
        description: description ?? this.description,
        hsnSac: hsnSac ?? this.hsnSac,
        qty: qty ?? this.qty,
        unit: unit ?? this.unit,
        ratePaise: ratePaise ?? this.ratePaise,
        gstRate: gstRate ?? this.gstRate,
        variationId: variationId,
        milestoneId: milestoneId,
        boqLineId: boqLineId,
      );
}

/// An invoice as `get_invoice` returns it, or the public view (no ids) from `public_invoice`.
class Invoice {
  const Invoice({
    this.id,
    required this.kind,
    required this.status,
    this.number,
    this.issueDate,
    this.dueDate,
    required this.clientName,
    this.clientGstin,
    this.clientAddress,
    required this.placeOfSupply,
    this.intraState = true,
    this.taxablePaise = 0,
    this.cgstPaise = 0,
    this.sgstPaise = 0,
    this.igstPaise = 0,
    this.roundOffPaise = 0,
    this.totalPaise = 0,
    this.balancePaise = 0,
    this.notes,
    this.originalNumber,
    this.originalInvoiceId,
    this.projectId,
    this.projectName,
    this.publicToken,
    this.cancelReason,
    this.firm = const InvoiceFirm(name: ''),
    this.lines = const [],
  });

  factory Invoice.fromJson(Map<String, dynamic> j) {
    final refs = _list(j['line_refs']);
    final lines = _list(j['lines']);
    return Invoice(
      id: j['id'] as String?,
      kind: InvoiceKind.fromDb(j['kind'] as String),
      status: InvoiceStatus.fromDb(j['status'] as String),
      number: j['number'] as String?,
      issueDate: _dateOrNull(j['issue_date']),
      dueDate: _dateOrNull(j['due_date']),
      clientName: j['client_name'] as String? ?? '',
      clientGstin: j['client_gstin'] as String?,
      clientAddress: j['client_address'] as String?,
      placeOfSupply: j['place_of_supply'] as String? ?? '',
      intraState: j['intra_state'] as bool? ?? true,
      taxablePaise: _int(j['taxable_paise']),
      cgstPaise: _int(j['cgst_paise']),
      sgstPaise: _int(j['sgst_paise']),
      igstPaise: _int(j['igst_paise']),
      roundOffPaise: _int(j['round_off_paise']),
      totalPaise: _int(j['total_paise']),
      balancePaise: _int(j['balance_paise']),
      notes: j['notes'] as String?,
      originalNumber: j['original_number'] as String?,
      originalInvoiceId: j['original_invoice_id'] as String?,
      projectId: j['project_id'] as String?,
      projectName: j['project_name'] as String?,
      publicToken: j['public_token'] as String?,
      cancelReason: j['cancel_reason'] as String?,
      firm: InvoiceFirm.fromJson(j['firm'] as Map<String, dynamic>?),
      lines: [for (var i = 0; i < lines.length; i++) InvoiceLine.fromJson(lines[i], i < refs.length ? refs[i] : null)],
    );
  }

  final String? id;
  final InvoiceKind kind;
  final InvoiceStatus status;
  final String? number;
  final DateTime? issueDate;
  final DateTime? dueDate;
  final String clientName;
  final String? clientGstin;
  final String? clientAddress;
  final String placeOfSupply;
  final bool intraState;
  final int taxablePaise;
  final int cgstPaise;
  final int sgstPaise;
  final int igstPaise;
  final int roundOffPaise;
  final int totalPaise;
  final int balancePaise;
  final String? notes;
  final String? originalNumber;
  final String? originalInvoiceId;
  final String? projectId;
  final String? projectName;
  final String? publicToken;
  final String? cancelReason;
  final InvoiceFirm firm;
  final List<InvoiceLine> lines;
}

class InvoiceRow {
  const InvoiceRow({
    required this.id,
    required this.kind,
    required this.status,
    this.number,
    this.issueDate,
    this.dueDate,
    required this.projectId,
    required this.projectName,
    required this.clientName,
    required this.totalPaise,
    this.balancePaise = 0,
  });

  factory InvoiceRow.fromJson(Map<String, dynamic> j) => InvoiceRow(
        id: j['id'] as String,
        kind: InvoiceKind.fromDb(j['kind'] as String),
        status: InvoiceStatus.fromDb(j['status'] as String),
        number: j['number'] as String?,
        issueDate: _dateOrNull(j['issue_date']),
        dueDate: _dateOrNull(j['due_date']),
        projectId: j['project_id'] as String,
        projectName: j['project_name'] as String? ?? '',
        clientName: j['client_name'] as String? ?? '',
        totalPaise: _int(j['total_paise']),
        balancePaise: _int(j['balance_paise']),
      );

  final String id;
  final InvoiceKind kind;
  final InvoiceStatus status;
  final String? number;
  final DateTime? issueDate;
  final DateTime? dueDate;
  final String projectId;
  final String projectName;
  final String clientName;
  final int totalPaise;
  final int balancePaise;
}

class Milestone {
  const Milestone({
    this.id,
    required this.name,
    required this.amountPaise,
    this.dueDate,
    this.invoiceId,
    this.invoiceNumber,
    this.paid = false,
  });

  factory Milestone.fromJson(Map<String, dynamic> j) => Milestone(
        id: j['id'] as String?,
        name: j['name'] as String? ?? '',
        amountPaise: _int(j['amount_paise']),
        dueDate: _dateOrNull(j['due_date']),
        invoiceId: j['invoice_id'] as String?,
        invoiceNumber: j['invoice_number'] as String?,
        paid: j['paid'] as bool? ?? false,
      );

  final String? id;
  final String name;
  final int amountPaise;
  final DateTime? dueDate;
  final String? invoiceId;
  final String? invoiceNumber;
  final bool paid;

  bool get invoiced => invoiceId != null;

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
        'amount_paise': amountPaise,
        if (dueDate != null) 'due_date': dbDay(dueDate!),
      };
}

class Receipt {
  const Receipt({
    required this.id,
    required this.number,
    required this.receivedOn,
    required this.amountPaise,
    required this.mode,
    this.reference,
    this.cancelled = false,
    this.allocations = const [],
    this.unallocatedPaise = 0,
  });

  factory Receipt.fromJson(Map<String, dynamic> j) => Receipt(
        id: j['id'] as String,
        number: j['number'] as String? ?? '',
        receivedOn: _date(j['received_on']),
        amountPaise: _int(j['amount_paise']),
        mode: PayMode.fromDb(j['mode'] as String),
        reference: j['reference'] as String?,
        cancelled: j['cancelled'] as bool? ?? false,
        allocations: [
          for (final a in _list(j['allocations']))
            (invoiceNumber: a['invoice_number'] as String? ?? '', amountPaise: _int(a['amount_paise'])),
        ],
        unallocatedPaise: _int(j['unallocated_paise']),
      );

  final String id;
  final String number;
  final DateTime receivedOn;
  final int amountPaise;
  final PayMode mode;
  final String? reference;
  final bool cancelled;
  final List<({String invoiceNumber, int amountPaise})> allocations;
  final int unallocatedPaise;
}

class ClientSummary {
  const ClientSummary({
    this.contractPaise = 0,
    this.invoicedPaise = 0,
    this.receivedPaise = 0,
    this.balanceDuePaise = 0,
    this.unallocatedPaise = 0,
    this.milestones = const [],
    this.receipts = const [],
  });

  factory ClientSummary.fromJson(Map<String, dynamic> j) => ClientSummary(
        contractPaise: _int(j['contract_paise']),
        invoicedPaise: _int(j['invoiced_paise']),
        receivedPaise: _int(j['received_paise']),
        balanceDuePaise: _int(j['balance_due_paise']),
        unallocatedPaise: _int(j['unallocated_paise']),
        milestones: [for (final m in _list(j['milestones'])) Milestone.fromJson(m)],
        receipts: [for (final r in _list(j['receipts'])) Receipt.fromJson(r)],
      );

  final int contractPaise;
  final int invoicedPaise;
  final int receivedPaise;
  final int balanceDuePaise;
  final int unallocatedPaise;
  final List<Milestone> milestones;
  final List<Receipt> receipts;
}

class LedgerRow {
  const LedgerRow({required this.onDate, this.ref, required this.description, this.debitPaise = 0, this.creditPaise = 0});

  factory LedgerRow.fromJson(Map<String, dynamic> j) => LedgerRow(
        onDate: _date(j['on_date']),
        ref: j['ref'] as String?,
        description: j['description'] as String? ?? '',
        debitPaise: _int(j['debit_paise']),
        creditPaise: _int(j['credit_paise']),
      );

  final DateTime onDate;
  final String? ref;
  final String description;
  final int debitPaise;
  final int creditPaise;
}

/// Running balance after each row, debit-positive.
List<int> runningBalance(List<LedgerRow> rows) {
  var b = 0;
  return [for (final r in rows) b += r.debitPaise - r.creditPaise];
}

class MoneyAlerts {
  const MoneyAlerts({
    this.expensesToApprove = 0,
    this.overBudget = 0,
    this.billsDue7d = 0,
    this.billsOverdue = 0,
    this.missingGstBills = 0,
    this.paymentsToConfirm = 0,
    this.invoicesOverdue = 0,
  });

  factory MoneyAlerts.fromJson(Map<String, dynamic> j) => MoneyAlerts(
        expensesToApprove: _int(j['expenses_to_approve']),
        overBudget: _int(j['over_budget']),
        billsDue7d: _int(j['bills_due_7d']),
        billsOverdue: _int(j['bills_overdue']),
        missingGstBills: _int(j['missing_gst_bills']),
        paymentsToConfirm: _int(j['payments_to_confirm']),
        invoicesOverdue: _int(j['invoices_overdue']),
      );

  final int expensesToApprove;
  final int overBudget;
  final int billsDue7d;
  final int billsOverdue;
  final int missingGstBills;
  final int paymentsToConfirm;
  final int invoicesOverdue;

  bool get isEmpty =>
      expensesToApprove + overBudget + billsDue7d + billsOverdue + missingGstBills + paymentsToConfirm + invoicesOverdue == 0;
}

/// Indian states and union territories by GST state code.
const indianStates = <String, String>{
  '01': 'Jammu and Kashmir', '02': 'Himachal Pradesh', '03': 'Punjab', '04': 'Chandigarh', '05': 'Uttarakhand',
  '06': 'Haryana', '07': 'Delhi', '08': 'Rajasthan', '09': 'Uttar Pradesh', '10': 'Bihar', '11': 'Sikkim',
  '12': 'Arunachal Pradesh', '13': 'Nagaland', '14': 'Manipur', '15': 'Mizoram', '16': 'Tripura', '17': 'Meghalaya',
  '18': 'Assam', '19': 'West Bengal', '20': 'Jharkhand', '21': 'Odisha', '22': 'Chhattisgarh', '23': 'Madhya Pradesh',
  '24': 'Gujarat', '26': 'Dadra and Nagar Haveli and Daman and Diu', '27': 'Maharashtra', '29': 'Karnataka', '30': 'Goa',
  '31': 'Lakshadweep', '32': 'Kerala', '33': 'Tamil Nadu', '34': 'Puducherry', '35': 'Andaman and Nicobar Islands',
  '36': 'Telangana', '37': 'Andhra Pradesh', '38': 'Ladakh',
};
