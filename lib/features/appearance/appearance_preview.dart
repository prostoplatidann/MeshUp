import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';

class AppearancePreview extends StatelessWidget {
  final AppSettings settings;
  const AppearancePreview({super.key, required this.settings});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
        color: MeshTheme.blockFillFor(settings),
        shape: MeshTheme.blockShape(settings),
        child: Padding(
            padding: EdgeInsets.all(settings.compactCards ? 10 : 17),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Пример · 09:30–10:15',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              const SizedBox(height: 6),
              const Text('Русский язык',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              SizedBox(height: settings.compactCards ? 4 : 12),
              Text('Упражнение 42',
                  style: TextStyle(
                      color: cs.primary, fontWeight: FontWeight.w600)),
            ])));
  }
}
