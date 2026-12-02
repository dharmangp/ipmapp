import '../../../accounts/ui/project_money_tab.dart';
import '../../../approvals/ui/approvals_tab.dart';
import '../../../boq/ui/boq_tab.dart';
import '../../../ffe/ui/ffe_tab.dart';
import '../../../materials/ui/project_materials_tab.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/project.dart';
import 'comments_tab.dart';
import 'files_tab.dart';
import 'gallery_tab.dart';
import 'issues_tab.dart';
import 'project_settings_tab.dart';
import 'project_team_tab.dart';
import 'snags_tab.dart';
import 'variations_tab.dart';

/// Body for every project tab except the plan.
Widget projectTabBody(String tab, ProjectDetail project) => switch (tab) {
      'materials' => ProjectMaterialsTab(project: project),
      'ffe' => FfeTab(project: project),
      'approvals' => ApprovalsTab(project: project),
      'boq' => BoqTab(project: project),
      'snags' => SnagsTab(project: project),
      'issues' => IssuesTab(project: project),
      'variations' => VariationsTab(project: project),
      'money' => ProjectMoneyTab(project: project),
      'gallery' => GalleryTab(project: project),
      'files' => FilesTab(project: project),
      'comments' => CommentsTab(project: project),
      'team' => ProjectTeamTab(project: project),
      'settings' => ProjectSettingsTab(project: project),
      _ => const SizedBox.shrink(),
    };
