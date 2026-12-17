part of '../settings_screen.dart';

// ============================================================================
// 2. APPEARANCE & INTERFACE SETTINGS PAGE
// ============================================================================

class AppearanceSettingsPage extends StatelessWidget {
  final AppController ctrl;
  const AppearanceSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) => AppearanceEditor(
        ctrl: ctrl,
        visibility: _ProfileVisibility(ctrl),
        onBlocks: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => BlockStylingSettingsPage(ctrl: ctrl))),
        onStudio: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => StudioSettings(ctrl))),
      );
}
