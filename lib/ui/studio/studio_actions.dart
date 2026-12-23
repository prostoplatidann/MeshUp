import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import 'tab_destinations.dart';

class StudioAction {
  final String id, label;
  final VoidCallback run;
  final int priority;
  const StudioAction(this.id, this.label, this.run, {this.priority = 80});
}

class BlockHit {
  final String role, label;
  final VoidCallback? open;
  const BlockHit(this.role, this.label, this.open);
}

List<StudioAction> rankedActions(BuildContext context,
    {required String area,
    required SwipeSide side,
    required List<StudioAction> local,
    BlockHit? hit}) {
  final back = Navigator.canPop(context), open = TabDestinations.of(context);
  final rating = area.startsWith('section.classRating.');
  final list = [
    ...local,
    if (hit?.open != null)
      StudioAction('hit.open', 'Открыть блок «${hit!.label}»', hit.open!,
          priority: 94),
    if (back)
      StudioAction('back', 'Вернуться на предыдущий экран',
          () => Navigator.maybePop(context),
          priority: side == SwipeSide.right ? 88 : 58),
    if (open != null)
      for (final entry in const {
        NavTabId.school: 'Школа',
        NavTabId.marks: 'Оценки',
        NavTabId.homeworks: 'Задания',
        NavTabId.schedule: 'Расписание',
        NavTabId.events: 'События',
        NavTabId.profile: 'Профиль',
        NavTabId.reader: 'Читалка'
      }.entries)
        if (!area.startsWith('${entry.key.name}.') && area != entry.key.name)
          StudioAction('nav.${entry.key.name}', 'Перейти в «${entry.value}»',
              () => open(entry.key),
              priority: entry.key == NavTabId.school
                  ? (rating && side == SwipeSide.right ? 100 : 70)
                  : entry.key == NavTabId.marks && rating
                      ? 68
                      : 20 - entry.key.index)
  ];
  list.sort((a, b) {
    final p = b.priority.compareTo(a.priority);
    return p != 0 ? p : a.id.compareTo(b.id);
  });
  return list;
}
