import '../widgets/mesh_color_picker.dart';
import 'shortcut_placement_editor.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart' show ShareResultStatus;
import '../../core/services/ios_settings_files.dart';
import '../../core/services/platform_features.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/pinned_material.dart';
import '../../core/services/native_bridge.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/subject_norm_editor.dart';
import '../widgets/pinned_materials_widgets.dart';
import '../studio/studio_pick.dart';
import 'school_screen.dart';
import 'native_sections.dart';
import 'frame_rules_editor.dart';

part 'settings/blocks.dart';
part 'settings/attestation.dart';
part 'settings/pinned.dart';
part 'settings/extras.dart';
part 'settings/backup.dart';

class _SectionCap extends StatelessWidget {
  final String text;

  const _SectionCap(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: StudioChromeText.auto(
        context,
        'settings',
        text,
        groupLabel: 'Заголовки разделов настроек',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
