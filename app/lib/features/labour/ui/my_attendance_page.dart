import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_error.dart';
import '../../../core/money/money.dart';
import '../../../l10n/app_localizations.dart';
import '../../materials/ui/materials_helpers.dart';
import '../../projects/logic/pickers.dart';
import '../../projects/state/projects_providers.dart';
import '../logic/geo.dart';
import '../logic/punch_queue.dart';
import '../models/labour.dart';
import '../state/labour_providers.dart';
import 'labour_labels.dart';

/// The signed-in worker's or contractor's own attendance: punch in/out, this month's days and money.
class MyAttendancePage extends ConsumerStatefulWidget {
  const MyAttendancePage({super.key});

  @override
  ConsumerState<MyAttendancePage> createState() => _MyAttendancePageState();
}

class _MyAttendancePageState extends ConsumerState<MyAttendancePage> {
  final _month = DateTime(DateTime.now().year, DateTime.now().month);
  Timer? _retry;
  AppLifecycleListener? _lifecycle;
  List<PendingPunch> _failed = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    _retry = Timer.periodic(const Duration(seconds: 30), (_) => _sync());
    _lifecycle = AppLifecycleListener(onResume: _sync);
  }

  @override
  void dispose() {
    _retry?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// Sends what's waiting; refreshes the month only when something reached the server.
  Future<void> _sync() async {
    final queue = ref.read(punchQueueProvider);
    final sent = await queue.pendingCount() > 0 ? await queue.flush() : 0;
    final failed = await queue.failed();
    if (!mounted) return;
    setState(() => _failed = failed);
    if (sent > 0) ref.invalidate(myAttendanceProvider);
  }

  /// The server's open punch, updated with punches still waiting on this device.
  OpenPunch? _openPunch(String firmId, MyAttendance m) {
    var open = m.openPunch;
    for (final p in ref.watch(queuedPunchesProvider).value ?? const <PendingPunch>[]) {
      if (p.firmId != firmId) continue;
      if (p.json['kind'] == PunchKind.punchIn.db) {
        open = OpenPunch(
            id: p.id,
            at: DateTime.tryParse('${p.json['at']}')?.toLocal() ?? p.queuedAt,
            projectId: '${p.json['project_id']}');
      } else {
        open = null;
      }
    }
    return open;
  }

  Future<void> _punch(String firmId, LabourProfile profile, PunchKind kind, OpenPunch? open) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PunchSheet(firmId: firmId, kind: kind, isContractor: profile.isContractor, openProjectId: open?.projectId),
    );
    if (done == true) unawaited(_sync());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firmId = activeFirmId(ref);
    if (firmId == null) return const SizedBox.shrink();
    final profile = ref.watch(myLabourProfileProvider(firmId));
    final pending = ref.watch(pendingPunchesProvider).value ?? 0;
    final time = DateFormat('h:mm a', Localizations.localeOf(context).toLanguageTag());
    final day = DateFormat('d MMM', Localizations.localeOf(context).toLanguageTag());

    return Scaffold(
      appBar: AppBar(title: Text(l10n.myAttendanceTitle)),
      body: asyncBody(context, profile, (p) {
        if (p == null) return Padding(padding: const EdgeInsets.all(24), child: Text(l10n.myNotLinked));
        final mine = ref.watch(myAttendanceProvider((firmId, _month)));
        return asyncBody(context, mine, (m) {
          final open = _openPunch(firmId, m);
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (pending > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  key: const Key('punch.pending'),
                  avatar: const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: Text(l10n.punchPending(pending)),
                ),
              ),
            for (final f in _failed)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: ListTile(
                  title: Text(l10n.punchFailed(appErrorMessage(l10n, f.error!))),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () async {
                      await ref.read(punchQueueProvider).dismissFailed(f.id);
                      await _sync();
                    },
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (open != null) Text(l10n.punchedInSince(time.format(open.at))),
            const SizedBox(height: 8),
            SizedBox(
              height: 64,
              child: open == null
                  ? FilledButton.icon(
                      key: const Key('punch.in'),
                      onPressed: () => _punch(firmId, p, PunchKind.punchIn, null),
                      icon: const Icon(Icons.login),
                      label: Text(l10n.punchIn, style: const TextStyle(fontSize: 20)),
                    )
                  : FilledButton.tonalIcon(
                      key: const Key('punch.out'),
                      onPressed: () => _punch(firmId, p, PunchKind.punchOut, open),
                      icon: const Icon(Icons.logout),
                      label: Text(l10n.punchOut, style: const TextStyle(fontSize: 20)),
                    ),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, children: [
              _Money(label: l10n.myEarned, paise: m.earnedPaise),
              _Money(label: l10n.myPaid, paise: m.paidPaise),
              _Money(label: l10n.myInProcess, paise: m.inProcessPaise),
              if (m.advancePaise > 0) _Money(label: l10n.myAdvance, paise: m.advancePaise),
            ]),
            const SizedBox(height: 16),
            Text(DateFormat('MMMM y', Localizations.localeOf(context).toLanguageTag()).format(_month),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final d in m.days)
                Chip(
                  label: Text('${day.format(d.date)} · ${dayTypeLabel(l10n, d.dayType)}'),
                  backgroundColor: d.dayType == AttendanceDayType.absent || d.dayType == AttendanceDayType.missedPunchOut
                      ? Theme.of(context).colorScheme.errorContainer
                      : null,
                ),
            ]),
          ]);
        }, onRetry: () => ref.invalidate(myAttendanceProvider));
      }, onRetry: () => ref.invalidate(myLabourProfileProvider(firmId))),
    );
  }
}

class _Money extends StatelessWidget {
  const _Money({required this.label, required this.paise});

  final String label;
  final int paise;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              Text(formatInr(paise), style: Theme.of(context).textTheme.titleMedium),
            ]),
          ),
        ),
      );
}

/// One punch: site, photo (selfie in, work photo out), location with the geofence countdown, headcount for
/// contractors. Queues the punch and tries to send it. Pops true when queued.
class PunchSheet extends ConsumerStatefulWidget {
  const PunchSheet({super.key, required this.firmId, required this.kind, required this.isContractor, this.openProjectId});

  final String firmId;
  final PunchKind kind;
  final bool isContractor;
  final String? openProjectId;

  @override
  ConsumerState<PunchSheet> createState() => _PunchSheetState();
}

class _PunchSheetState extends ConsumerState<PunchSheet> {
  static const _countdownFrom = 10;
  String? _projectId;
  final _photos = <PickedFile>[];
  final _headcount = TextEditingController();
  bool _locating = true;
  (double, double)? _fix;
  int? _distance;
  int _geofence = 70;
  int _countdown = 0;
  Timer? _timer;
  bool _busy = false;

  bool get _isIn => widget.kind == PunchKind.punchIn;
  bool get _offSite => _distance != null && _distance! > _geofence;

  @override
  void initState() {
    super.initState();
    _projectId = widget.openProjectId;
    _locate();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _headcount.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    final fix = await ref.read(locationSourceProvider).current();
    if (!mounted) return;
    setState(() {
      _fix = fix;
      _locating = false;
    });
    await _evaluate();
  }

  Future<void> _evaluate() async {
    final id = _projectId;
    if (id == null || _fix == null) return;
    try {
      final site = await ref.read(projectSiteProvider(id).future);
      if (!mounted || id != _projectId) return;
      final d = site.$1 == null ? null : distanceMetres(_fix!.$1, _fix!.$2, site.$1!, site.$2!).round();
      setState(() {
        _distance = d;
        _geofence = site.$3;
      });
      _timer?.cancel();
      if (_isIn && _offSite) {
        setState(() => _countdown = _countdownFrom);
        _timer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted) return t.cancel();
          setState(() => _countdown--);
          if (_countdown <= 0) t.cancel();
        });
      }
    } catch (_) {
      // Without the site's position the punch still goes through; the server measures the distance.
    }
  }

  int? get _headcountValue => int.tryParse(_headcount.text.trim());

  bool get _ready =>
      !_busy &&
      !_locating &&
      _projectId != null &&
      _photos.isNotEmpty &&
      !(_isIn && _offSite && _countdown > 0) &&
      !(_isIn && widget.isContractor && (_headcountValue ?? 0) < 1);

  Future<void> _confirm() async {
    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final id = const Uuid().v4();
    final queue = ref.read(punchQueueProvider);
    try {
      await queue.enqueue(PendingPunch(
      id: id,
      firmId: widget.firmId,
      json: {
        'id': id,
        'firm_id': widget.firmId,
        'project_id': _projectId,
        'kind': widget.kind.db,
        'at': DateTime.now().toUtc().toIso8601String(),
        'lat': _fix?.$1,
        'lng': _fix?.$2,
        if (_isIn && widget.isContractor) 'headcount': _headcountValue,
      },
      photos: [for (final p in _photos) p.bytes],
      queuedAt: DateTime.now(),
      ));
    } on PunchQueueFull {
      messenger.showSnackBar(SnackBar(content: Text(l10n.punchQueueFull)));
      if (mounted) setState(() => _busy = false);
      return;
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.punchNotSaved)));
      if (mounted) setState(() => _busy = false);
      return;
    }
    // Saved on the device; the page sends it in the background.
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final projects = [
      for (final p in ref.watch(projectsListProvider(widget.firmId)).value ?? const []) if (p.status.usesSlot) p,
    ];
    if (_projectId == null && projects.length == 1) {
      _projectId = projects.single.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _evaluate());
    }
    final label = _isIn
        ? (_offSite ? (_countdown > 0 ? l10n.punchAnywayIn(_countdown) : l10n.punchAnyway) : l10n.punchIn)
        : l10n.punchOut;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_isIn ? l10n.punchIn : l10n.punchOut, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: const Key('punch.project'),
          isExpanded: true,
          initialValue: projects.any((p) => p.id == _projectId) ? _projectId : null,
          decoration: InputDecoration(labelText: l10n.punchProject),
          items: [for (final p in projects) DropdownMenuItem(value: p.id, child: Text(p.name))],
          onChanged: widget.kind == PunchKind.punchOut
              ? null
              : (v) {
                  setState(() => _projectId = v);
                  _evaluate();
                },
        ),
        const SizedBox(height: 8),
        if (_locating)
          Text(l10n.punchLocating)
        else if (_fix == null)
          Text(l10n.punchNoFix)
        else if (_offSite)
          Text(l10n.punchOffSite(_distance!), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 8),
        Row(children: [
          OutlinedButton.icon(
            key: const Key('punch.photo'),
            onPressed: () async {
              final picked = await ref.read(pickersProvider).photos(camera: true, max: 1, maxWidth: 640, quality: 60);
              if (mounted && picked.isNotEmpty) setState(() => _photos..clear()..add(picked.first));
            },
            icon: Icon(_isIn ? Icons.face_outlined : Icons.photo_camera_outlined),
            label: Text(_isIn ? l10n.punchSelfie : l10n.punchWorkPhoto),
          ),
          const SizedBox(width: 8),
          if (_photos.isNotEmpty) const Icon(Icons.check_circle, color: Colors.green),
        ]),
        if (_isIn && widget.isContractor) ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('punch.headcount'),
            controller: _headcount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.punchHeadcount),
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(key: const Key('punch.confirm'), onPressed: _ready ? _confirm : null, child: Text(label)),
      ]),
    );
  }
}
