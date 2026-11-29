import 'package:material_ui/material_ui.dart';

import '../../models/project.dart';
import 'issues_tab.dart';
import 'snags_tab.dart';
import 'variations_tab.dart';

/// Body for every project tab except the plan.
Widget projectTabBody(String tab, ProjectDetail project) => switch (tab) {
      'snags' => SnagsTab(project: project),
      'issues' => IssuesTab(project: project),
      'variations' => VariationsTab(project: project),
      _ => const SizedBox.shrink(),
    };
