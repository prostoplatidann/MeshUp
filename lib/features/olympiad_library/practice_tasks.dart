import 'package:flutter/material.dart';
import '../../core/models/practice_grade.dart';
import '../../ui/widgets/practice_grade_picker.dart';
import 'library_controller.dart';
import 'library_models.dart';
import 'publication_tile.dart';

class PracticeTasks extends StatelessWidget {
  final LibraryController library;
  final int grade;
  final int? profile;
  final ValueChanged<int> onGrade;
  const PracticeTasks(this.library,
      {super.key,
      required this.grade,
      required this.profile,
      required this.onGrade});
  @override
  Widget build(BuildContext context) {
    final tasks = <Uri, ({Publication item, String title})>{};
    for (final source in library.sources.values) {
      for (final item in [
        ...source.references,
        for (final page in library.pages(source))
          ...?library.snapshot(source, page)?.entries
      ]) {
        if (item.practice && item.kind == PublicationKind.material)
          tasks.putIfAbsent(item.url, () => (item: item, title: source.title));
      }
    }
    final visible = tasks.values
        .where((r) => PracticeGrade.matches(grade, r.item.grades))
        .toList();
    final cs = Theme.of(context).colorScheme;
    return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: 1 + visible.length,
        itemBuilder: (context, i) {
          if (i == 0)
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PracticeGradePicker(
                      selected: grade, profile: profile, onChanged: onGrade),
                  Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: Text(
                          'Задания и решения из подборки и открытых архивов. Класс берётся из описания самого материала.',
                          style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: cs.onSurfaceVariant))),
                  if (visible.isEmpty)
                    Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 20),
                        decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: cs.outlineVariant
                                    .withValues(alpha: 0.55))),
                        child: Row(children: [
                          Icon(Icons.inbox_rounded,
                              size: 20, color: cs.onSurfaceVariant),
                          const SizedBox(width: 10),
                          const Expanded(
                              child: Text(
                                  'Для выбранного класса заданий пока нет.',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      height: 1.35))),
                        ]))
                ]);
          final row = visible[i - 1];
          return PublicationTile(row.item, library.publicClient,
              key: ValueKey(row.item.url),
              origin:
                  '${row.title} · ${row.item.grades.isEmpty ? 'класс не указан' : 'класс: ${row.item.grades.join(', ')}'}');
        });
  }
}
