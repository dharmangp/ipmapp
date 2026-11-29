import 'package:material_ui/material_ui.dart';

import '../../features/projects/models/activity.dart';

/// A date entry that accepts typed `yyyy-mm-dd` or a calendar pick. Reports null while invalid.
class DateField extends StatefulWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.errorText,
    this.firstDate,
    this.lastDate,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String? errorText;
  final DateTime? firstDate;
  final DateTime? lastDate;

  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  late final _controller = TextEditingController(text: widget.value == null ? '' : dbDate(widget.value!));

  @override
  void didUpdateWidget(DateField old) {
    super.didUpdateWidget(old);
    final text = widget.value == null ? null : dbDate(widget.value!);
    if (text != null && text != _controller.text) _controller.text = text;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static final _pattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  void _onText(String s) {
    final t = s.trim();
    if (!_pattern.hasMatch(t)) {
      widget.onChanged(null);
      return;
    }
    final d = DateTime.tryParse(t);
    widget.onChanged(d == null || dbDate(d) != t ? null : dateOnly(d));
  }

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.value ?? DateTime.now(),
      firstDate: widget.firstDate ?? DateTime(2020),
      lastDate: widget.lastDate ?? DateTime(2100),
    );
    if (picked != null) {
      _controller.text = dbDate(picked);
      widget.onChanged(dateOnly(picked));
    }
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _controller,
        keyboardType: TextInputType.datetime,
        onChanged: _onText,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'yyyy-mm-dd',
          errorText: widget.errorText,
          suffixIcon: IconButton(icon: const Icon(Icons.calendar_month_outlined), onPressed: _pick),
        ),
      );
}
