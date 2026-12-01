/// Mirrors the SQL in `invoice_totals` for the live preview; the database stays the source of truth.
/// Rounding is half away from zero, done in integers so a preview never differs from the saved invoice.
library;

class LineMaths {
  const LineMaths(this.taxable, this.tax, this.halfTax);

  final int taxable;
  final int tax;

  /// CGST (= SGST) of the line when intra-state.
  final int halfTax;
}

class InvoiceMaths {
  const InvoiceMaths({
    required this.lines,
    required this.taxable,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.roundOff,
    required this.total,
  });

  final List<LineMaths> lines;
  final int taxable;
  final int cgst;
  final int sgst;
  final int igst;
  final int roundOff;
  final int total;
}

/// a / b rounded half away from zero (b > 0).
int _divRound(int a, int b) {
  final q = (a.abs() * 2 + b) ~/ (2 * b);
  return a < 0 ? -q : q;
}

/// Taxable value of qty × rate, with qty to 3 decimals.
int lineTaxable(num qty, int ratePaise) => _divRound((qty * 1000).round() * ratePaise, 1000);

InvoiceMaths computeInvoice(List<({num qty, int ratePaise, num gstRate})> lines, {required bool intraState}) {
  final out = <LineMaths>[];
  var taxable = 0, half = 0, igst = 0;
  for (final l in lines) {
    final t = lineTaxable(l.qty, l.ratePaise);
    final r100 = (l.gstRate * 100).round();
    final h = _divRound(t * r100, 20000);
    final i = _divRound(t * r100, 10000);
    out.add(LineMaths(t, intraState ? 2 * h : i, h));
    taxable += t;
    half += h;
    igst += i;
  }
  final pre = taxable + (intraState ? 2 * half : igst);
  final total = _divRound(pre, 100) * 100;
  return InvoiceMaths(
    lines: out,
    taxable: taxable,
    cgst: intraState ? half : 0,
    sgst: intraState ? half : 0,
    igst: intraState ? 0 : igst,
    roundOff: total - pre,
    total: total,
  );
}
