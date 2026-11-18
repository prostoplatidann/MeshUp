import 'package:flutter/material.dart';
import '../../state/app_controller.dart';

Future<void> editSubjectNorm(
  BuildContext context,
  String subjectName,
  AppController ctrl,
) async {
  final currentOverride = ctrl.settings.attestationOverrideFor(subjectName);
  int? chosen = currentOverride;
  final applied = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          scrollable: true,
          title: Text('Норма аттестации · $subjectName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Укажите, сколько оценок нужно для аттестации по этому предмету '
                '(например: 2 при уроке раз в 2 недели, 3 при 1 ч/нед., 5 для профильного).',
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  ChoiceChip(
                    label: const Text('Авто'),
                    selected: chosen == null,
                    onSelected: (_) => setDlg(() => chosen = null),
                  ),
                  for (var n = 1; n <= 10; n++)
                    ChoiceChip(
                      label: Text('$n'),
                      selected: chosen == n,
                      onSelected: (_) => setDlg(() => chosen = n),
                    ),
                ],
              ),
              if (chosen == 2) ...[
                const SizedBox(height: 8),
                Text(
                  'Минимум 2 оценки, рекомендуемый запас — 3.',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Сохранить'),
            ),
          ],
        );
      },
    ),
  );
  if (applied == true) {
    await ctrl.setSubjectAttestationOverride(subjectName, chosen);
  }
}
