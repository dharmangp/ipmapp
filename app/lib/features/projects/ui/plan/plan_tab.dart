import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/project.dart';
import 'checklist_view.dart';

/// The plan tab: checklist now; the Gantt view and edit mode are added in later tasks.
class PlanTab extends ConsumerWidget {
  const PlanTab({super.key, required this.project, this.onOpenSnags});

  final ProjectDetail project;
  final VoidCallback? onOpenSnags;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChecklistView(project: project, onOpenSnags: onOpenSnags);
}
