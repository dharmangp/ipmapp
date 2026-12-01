import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';

/// Asks for a comment that can't be empty; pops the trimmed text.
class ReasonDialog extends StatefulWidget {
  const ReasonDialog({super.key, required this.title, required this.label, required this.confirm});

  final String title;
  final String label;
  final String confirm;

  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<ReasonDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('reason.input'),
        controller: _c,
        autofocus: true,
        minLines: 1,
        maxLines: 4,
        decoration: InputDecoration(labelText: widget.label),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.actionCancel)),
        FilledButton(
          key: const Key('reason.confirm'),
          onPressed: _c.text.trim().isEmpty ? null : () => Navigator.pop(context, _c.text.trim()),
          child: Text(widget.confirm),
        ),
      ],
    );
  }
}
