import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/money/money.dart';
import '../../../core/validation/email.dart';
import '../../../core/validation/phone.dart';
import '../../../core/widgets/date_field.dart';
import '../../../l10n/app_localizations.dart';
import '../models/project.dart';
import 'project_labels.dart';

/// Reads the device location once (asks for permission). Null when unavailable or refused.
Future<(double, double)?> currentLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    final p = await Geolocator.getCurrentPosition();
    return (p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
}

/// Project details form shared by "New project" and project settings. Field keys: `cp.<field>`.
class ProjectForm extends StatefulWidget {
  const ProjectForm({
    super.key,
    this.initialName = '',
    this.initial,
    required this.submitLabel,
    required this.onSubmit,
    this.extra,
  });

  final String initialName;
  final ProjectDetails? initial;
  final String submitLabel;

  /// Saves; throws on failure (shown under the form).
  final Future<void> Function(String name, ProjectDetails details) onSubmit;

  /// Extra fields shown above the submit button (e.g. the template picker).
  final Widget? extra;

  @override
  State<ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends State<ProjectForm> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _client = TextEditingController(text: widget.initial?.clientName ?? '');
  late final _phone = TextEditingController(text: widget.initial?.clientPhone ?? '');
  late final _email = TextEditingController(text: widget.initial?.clientEmail ?? '');
  late final _address = TextEditingController(text: widget.initial?.siteAddress ?? '');
  late final _geofence = TextEditingController(text: '${widget.initial?.geofenceM ?? 70}');
  late final _area = TextEditingController(text: widget.initial?.areaSqft?.toString() ?? '');
  late final _budget = TextEditingController(
      text: widget.initial?.budgetPaise == null ? '' : (widget.initial!.budgetPaise! / 100).toStringAsFixed(0));
  late ProjectType _type = widget.initial?.type ?? ProjectType.residential;
  late DateTime? _start = widget.initial?.startDate;
  late DateTime? _target = widget.initial?.targetDate;
  late double? _lat = widget.initial?.lat;
  late double? _lng = widget.initial?.lng;
  bool _busy = false;
  bool _locating = false;
  String? _error;

  List<TextEditingController> get _all => [_name, _client, _phone, _email, _address, _geofence, _area, _budget];

  @override
  void initState() {
    super.initState();
    for (final c in _all) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _datesBad => _start != null && _target != null && _target!.isBefore(_start!);
  bool get _phoneOk => _phone.text.trim().isEmpty || normalizeIndianPhone(_phone.text) != null;
  bool get _emailOk => _email.text.trim().isEmpty || isValidEmail(_email.text);
  bool get _budgetOk => _budget.text.trim().isEmpty || rupeesToPaise(_budget.text) != null;
  int? get _geofenceValue => int.tryParse(_geofence.text.trim());
  bool get _geofenceOk => _geofenceValue != null && _geofenceValue! >= 20 && _geofenceValue! <= 1000;
  double? get _areaValue => double.tryParse(_area.text.trim());
  bool get _areaOk => _area.text.trim().isEmpty || (_areaValue != null && _areaValue! > 0);

  bool get _valid {
    final n = _name.text.trim().length;
    return n >= 2 && n <= 120 && _start != null && !_datesBad && _phoneOk && _emailOk && _budgetOk && _geofenceOk && _areaOk;
  }

  String? _blank(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _locate() async {
    setState(() => _locating = true);
    final loc = await currentLocation();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (loc != null) {
        _lat = loc.$1;
        _lng = loc.$2;
      }
    });
    if (loc == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).locationUnavailable)));
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(
        _name.text.trim(),
        ProjectDetails(
          clientName: _blank(_client),
          clientPhone: _phone.text.trim().isEmpty ? null : normalizeIndianPhone(_phone.text),
          clientEmail: _blank(_email)?.toLowerCase(),
          siteAddress: _blank(_address),
          lat: _lat,
          lng: _lng,
          geofenceM: _geofenceValue!,
          type: _type,
          areaSqft: _areaValue,
          budgetPaise: _budget.text.trim().isEmpty ? null : rupeesToPaise(_budget.text),
          startDate: _start!,
          targetDate: _target,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = appErrorMessage(l10n, appErrorFrom(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget text(String key, TextEditingController c, String label,
            {TextInputType? keyboard, String? error, String? prefix, TextCapitalization caps = TextCapitalization.none}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: Key('cp.$key'),
            controller: c,
            keyboardType: keyboard,
            textCapitalization: caps,
            decoration: InputDecoration(labelText: label, errorText: error, prefixText: prefix),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        text('name', _name, l10n.projectName, caps: TextCapitalization.words),
        text('client', _client, l10n.projectClientName, caps: TextCapitalization.words),
        text('phone', _phone, l10n.projectClientMobile,
            keyboard: TextInputType.phone, prefix: '+91 ', error: _phoneOk ? null : l10n.errorInvalidPhone),
        text('email', _email, l10n.projectClientEmail,
            keyboard: TextInputType.emailAddress, error: _emailOk ? null : l10n.errorInvalidEmail),
        text('address', _address, l10n.projectSiteAddress),
        Row(children: [
          Expanded(
            child: Text(_lat == null
                ? l10n.projectLocationNotSet
                : l10n.projectLocationSet(_lat!.toStringAsFixed(4), _lng!.toStringAsFixed(4))),
          ),
          TextButton.icon(
            key: const Key('cp.locate'),
            onPressed: _locating ? null : _locate,
            icon: const Icon(Icons.my_location),
            label: Text(l10n.projectUseMyLocation),
          ),
        ]),
        const SizedBox(height: 8),
        text('geofence', _geofence, l10n.projectGeofence,
            keyboard: TextInputType.number, error: _geofenceOk ? null : l10n.projectGeofenceRange),
        Text(l10n.projectType, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(spacing: 8, children: [
          for (final t in ProjectType.values)
            ChoiceChip(
              key: Key('cp.type.${t.db}'),
              label: Text(projectTypeLabel(l10n, t)),
              selected: _type == t,
              onSelected: (_) => setState(() => _type = t),
            ),
        ]),
        const SizedBox(height: 12),
        text('area', _area, l10n.projectArea,
            keyboard: const TextInputType.numberWithOptions(decimal: true), error: _areaOk ? null : l10n.errorInvalidInput),
        text('budget', _budget, l10n.projectBudget,
            keyboard: const TextInputType.numberWithOptions(decimal: true), prefix: '₹ ',
            error: _budgetOk ? null : l10n.errorInvalidInput),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DateField(
            key: const Key('cp.start'),
            label: l10n.projectStartDate,
            value: _start,
            onChanged: (d) => setState(() => _start = d),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DateField(
            key: const Key('cp.target'),
            label: l10n.projectTargetDate,
            value: _target,
            errorText: _datesBad ? l10n.errorInvalidDates : null,
            onChanged: (d) => setState(() => _target = d),
          ),
        ),
        ?widget.extra,
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, key: const Key('cp.error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        FilledButton(
          key: const Key('cp.submit'),
          onPressed: _busy || !_valid ? null : _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}
