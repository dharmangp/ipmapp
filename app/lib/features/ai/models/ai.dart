/// This month's AI requests for the firm against its plan's limit.
class AiUsage {
  const AiUsage({required this.used, required this.limit});

  factory AiUsage.fromJson(Map<String, dynamic> j) => AiUsage(used: (j['used'] as num).toInt(), limit: (j['limit'] as num?)?.toInt() ?? 0);

  final int used;
  final int limit;

  bool get reached => used >= limit;
}

/// A template activity as the AI project setup draft lists it.
class AiActivity {
  const AiActivity({required this.code, required this.name, required this.phaseNo, required this.phaseName, required this.optional, required this.defaultDays});

  factory AiActivity.fromJson(Map<String, dynamic> j) => AiActivity(
        code: j['code'] as String,
        name: j['name'] as String,
        phaseNo: (j['phase_no'] as num).toInt(),
        phaseName: j['phase_name'] as String,
        optional: j['optional'] as bool? ?? false,
        defaultDays: (j['default_days'] as num).toInt(),
      );

  final String code;
  final String name;
  final int phaseNo;
  final String phaseName;
  final bool optional;
  final int defaultDays;
}

/// The `project_setup` draft: what to skip, change and add in the template, and a budget split.
class AiProposal {
  AiProposal.fromJson(Map<String, dynamic> j)
      : templateId = j['template_id'] as String?,
        skipCodes = {for (final c in (j['skip_codes'] as List? ?? const [])) c as String},
        days = {for (final e in (j['days'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()},
        added = [for (final a in (j['add'] as List? ?? const [])) Map<String, dynamic>.from(a as Map)],
        budget = {
          for (final b in (j['budget'] as List? ?? const []))
            (b as Map)['cost_head_id'] as String: ((b['amount_paise'] as num).toInt())
        },
        notes = j['notes'] as String? ?? '',
        activities = [for (final a in (j['activities'] as List? ?? const [])) AiActivity.fromJson(Map<String, dynamic>.from(a as Map))],
        costHeads = {for (final h in (j['cost_heads'] as List? ?? const [])) (h as Map)['id'] as String: h['name'] as String};

  final String? templateId;
  final Set<String> skipCodes;
  final Map<String, int> days;
  final List<Map<String, dynamic>> added;

  /// cost_head_id → paise.
  final Map<String, int> budget;
  final String notes;
  final List<AiActivity> activities;

  /// id → name.
  final Map<String, String> costHeads;
}
