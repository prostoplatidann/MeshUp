import '../utils/date_utils.dart';
import 'mesh_models.dart';

enum HomeworkFilterLayout {
  panel('Панель плашек'),
  menu('Значок фильтра'),
  hidden('Без фильтров');

  final String label;
  const HomeworkFilterLayout(this.label);
}

enum HomeworkFilter {
  upcoming('Предстоящие'),
  tomorrow('На завтра'),
  withCdz('С ЦДЗ'),
  all('Все задания'),
  unfinished('Невыполненные'),
  done('Выполненные');

  final String label;
  const HomeworkFilter(this.label);
  bool get includesHistory => this == all || this == done || this == unfinished;
}

/// A layout isn't another filter. Hidden mode deliberately ignores the last
/// selection, including a saved status or history filter.
class HomeworkView {
  final String today, tomorrow;
  HomeworkView(DateTime now)
      : today = MeshDateUtils.toIsoDate(now),
        tomorrow =
            MeshDateUtils.toIsoDate(DateTime(now.year, now.month, now.day + 1));

  bool _current(HomeworkItem h) =>
      MeshDateUtils.strictIsoDay(h.dueDate) != null &&
      h.dueDate.compareTo(today) >= 0;
  bool pending(HomeworkItem h) => !h.isDone && _current(h);

  List<HomeworkItem> select(Iterable<HomeworkItem> rows,
      HomeworkFilterLayout layout, HomeworkFilter filter,
      {String query = ''}) {
    final q = query.trim().toLowerCase();
    return rows.where((h) {
      final include = layout == HomeworkFilterLayout.hidden
          ? _current(h)
          : switch (filter) {
              HomeworkFilter.upcoming => pending(h),
              HomeworkFilter.tomorrow => h.dueDate == tomorrow,
              HomeworkFilter.withCdz => _current(h) && h.materials.isNotEmpty,
              HomeworkFilter.all => true,
              HomeworkFilter.unfinished => !h.isDone,
              HomeworkFilter.done => h.isDone,
            };
      return include &&
          (q.isEmpty ||
              h.subjectName.toLowerCase().contains(q) ||
              h.description.toLowerCase().contains(q));
    }).toList()
      ..sort((a, b) {
        final d = a.dueDate.compareTo(b.dueDate);
        return d != 0 ? d : a.subjectName.compareTo(b.subjectName);
      });
  }
}
