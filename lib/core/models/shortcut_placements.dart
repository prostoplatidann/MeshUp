part of 'app_settings.dart';

/// School's ordered list and the contextual shortcut IDs are the only storage.
/// There is no second visibility flag for a destination. Keep legacy IDs for
/// upgrades/backups; new contextual entries are identified by tab + tile.
class MeshExtraShortcut {
  final SchoolTileId tile;
  final NavTabId tab;
  const MeshExtraShortcut(this.tile, this.tab);
  static const marksRating = 'marks_rating',
      marksExamsDebts = 'marks_exams_debts',
      homeworksProjects = 'homeworks_projects',
      scheduleYearCalendar = 'schedule_year_calendar';
  String get id => switch ((tile, tab)) {
        (SchoolTileId.classRating, NavTabId.marks) => marksRating,
        (SchoolTileId.testAndExams, NavTabId.marks) => marksExamsDebts,
        (SchoolTileId.projectWorks, NavTabId.homeworks) => homeworksProjects,
        (SchoolTileId.yearCalendar, NavTabId.schedule) => scheduleYearCalendar,
        _ => '${tab.name}_${tile.name}'
      };
  String get title => tile.title;
  String get url => tile.meshWebUrl!;
  static final all = [
    for (final tile in SchoolTileId.values.where((t) => t.isOptionalMeshExtra))
      MeshExtraShortcut(tile, NavTabId.marks),
    const MeshExtraShortcut(SchoolTileId.projectWorks, NavTabId.homeworks),
    const MeshExtraShortcut(SchoolTileId.yearCalendar, NavTabId.schedule)
  ];
  static final validIds = all.map((s) => s.id).toSet();
  static Set<NavTabId> destinations(SchoolTileId tile) =>
      {NavTabId.school, ...all.where((s) => s.tile == tile).map((s) => s.tab)};
}

extension ShortcutPlacements on AppSettings {
  Set<NavTabId> placementsOf(SchoolTileId tile) => {
        if (schoolTiles.contains(tile)) NavTabId.school,
        for (final s in MeshExtraShortcut.all)
          if (s.tile == tile && isMeshExtraEnabled(s.id)) s.tab
      };
  AppSettings placeShortcut(SchoolTileId tile, Set<NavTabId> tabs) {
    if (!tile.isOptionalMeshExtra) return this;
    final school = [...schoolTiles];
    if (!tabs.contains(NavTabId.school)) {
      school.remove(tile);
    } else if (!school.contains(tile)) {
      school.add(tile);
    }
    final extras = enabledMeshExtras.toSet();
    for (final s in MeshExtraShortcut.all.where((s) => s.tile == tile)) {
      if (tabs.contains(s.tab)) {
        extras.add(s.id);
      } else {
        extras.remove(s.id);
      }
    }
    return copyWith(schoolTiles: school, enabledMeshExtras: extras.toList());
  }
}
