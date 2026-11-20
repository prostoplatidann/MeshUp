import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';
import 'package:meshup_app/ui/screens/shortcut_placement_editor.dart';
import 'package:meshup_app/ui/studio/studio_host.dart';
import 'package:meshup_app/ui/studio/studio_surface.dart';
import 'package:meshup_app/ui/studio/tab_destinations.dart';
import 'package:meshup_app/ui/widgets/class_rank_tiles.dart';
import 'package:meshup_app/features/homework_answer/answer_target.dart';
import 'package:meshup_app/features/homework_answer/answer_button.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

const rows = [
  SectionRecord('Физика', value: 2),
  SectionRecord('Очень длинное название предмета',
      value: 12, facts: {'Средний балл': '4.2'}),
  SectionRecord('Класс', value: 3)
];
Widget host(AppController c,
        {VoidCallback? local, ValueChanged<NavTabId>? open}) =>
    MaterialApp(
        home: TabDestinations(
            open: open ?? (_) {},
            child: Scaffold(
                body: StudioHost(
                    ctrl: c,
                    area: 'section.classRating.0',
                    local: [
                      StudioAction(
                          'tab.1', 'Динамика за 4 недели', local ?? () {},
                          priority: 93)
                    ],
                    child: const Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                            width: 360, child: ClassRankTiles(rows)))))));

/// Coloring mode is handled app-wide by [StudioSurface], so color tests pump
/// it around the host.
Widget surfaceHost(AppController c,
        {VoidCallback? local, ValueChanged<NavTabId>? open}) =>
    MaterialApp(
        home: TabDestinations(
            open: open ?? (_) {},
            child: StudioSurface(
                ctrl: c,
                child: Scaffold(
                    body: StudioHost(
                        ctrl: c,
                        area: 'section.classRating.0',
                        local: [
                          StudioAction(
                              'tab.1', 'Динамика за 4 недели', local ?? () {},
                              priority: 93)
                        ],
                        child: const Align(
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                                width: 360, child: ClassRankTiles(rows))))))));
void main() {
  test(
      'new placements opt in; migration does not infer duplication; backup round-trips',
      () {
    const t = SchoolTileId.finalMarks;
    expect(const AppSettings().placementsOf(t), isEmpty);
    expect(AppSettings.fromJson({'showFinalMarksBanner': true}).placementsOf(t),
        {NavTabId.marks});
    expect(
        AppSettings.fromJson({
          'showFinalMarksBanner': true,
          'schoolTiles': ['finalMarks']
        }).placementsOf(t),
        {NavTabId.school});
    final s = const AppSettings()
        .placeShortcut(t, {NavTabId.school, NavTabId.marks}).copyWith(
            showOverallGpa: false,
            interactions: const InteractionStyle()
                .bind('marks.byDate', SwipeSide.right, null, 'tab.bySubject')
                .paint('marks.bySubject/overall/title', 0xff00cc66));
    final restored = AppSettings.fromJson(s.toJson());
    expect(restored.placementsOf(t), {NavTabId.marks, NavTabId.school});
    expect(restored.showOverallGpa, false);
    expect(restored.interactions.bindings, s.interactions.bindings);
    expect(restored.interactions.colors, s.interactions.colors);
    expect(restored.placeShortcut(t, {}).placementsOf(t), isEmpty);
  });
  testWidgets(
      'identical tile widths including incomplete row, long title and changed orientation',
      (w) async {
    for (final width in [302.0, 400.0, 680.0]) {
      await w.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                      width: width, child: const ClassRankTiles(rows))))));
      final widths = w
          .widgetList<Card>(find.byType(Card))
          .map((card) => w.getSize(find.byWidget(card)).width)
          .toSet();
      expect(widths, hasLength(1));
      expect(find.text('12 место'), findsOneWidget);
      expect(w.takeException(), isNull);
    }
  });
  testWidgets(
      'train on the hit tile: ranked immediately; cancel does not save, off runs saved action',
      (w) async {
    final c = AppController(storage: _Memory());
    var chosen = 0;
    c.setStudioMode(StudioMode.gestures);
    await w.pumpWidget(host(c, local: () => chosen++));
    Future<void> swipe() async {
      await w.drag(find.text('Физика'), const Offset(100, 0));
      await w.pumpAndSettle();
    }

    await swipe();
    expect(find.text('Свайп вправо — что сделать?'), findsOneWidget);
    final school = find.text('Перейти в «Школа»'),
        block = find.text('Открыть блок «Физика»'),
        local = find.text('Динамика за 4 недели');
    expect(w.getTopLeft(school).dy, lessThan(w.getTopLeft(block).dy));
    expect(w.getTopLeft(block).dy, lessThan(w.getTopLeft(local).dy));
    await w.tap(find.text('Отмена'));
    await w.pumpAndSettle();
    expect(c.settings.interactions.bindings, isEmpty);
    await swipe();
    await w.tap(local);
    await w.pumpAndSettle();
    expect(
        c.settings.interactions
            .binding('section.classRating.0', SwipeSide.right, 'rank'),
        'tab.1');
    expect(chosen, 0);
    await w.tap(find.text('Готово'));
    await w.pumpAndSettle();
    await swipe();
    expect(chosen, 1);
    expect(find.text('Свайп вправо — что сделать?'), findsNothing);
  });
  testWidgets(
      'paint hit title, not its enclosing tile; cancel then ordinary tap still opens details',
      (w) async {
    final c = AppController(storage: _Memory());
    c.setStudioMode(StudioMode.colors);
    await w.pumpWidget(surfaceHost(c));
    await w.tap(find.text('Физика'));
    await w.pumpAndSettle();
    // Coloring mode asks paint-or-press before opening the rule editor.
    await w.tap(find.text('Покрасить здесь…'));
    await w.pumpAndSettle();
    expect(find.text('Фон блока «Физика»'), findsOneWidget);
    await w.tap(find.text('Текст «Физика»'));
    await w.pumpAndSettle();
    await w.enterText(find.byType(TextField), '#076ABC');
    await w.pump();
    await w.tap(find.text('Применить'));
    await w.pumpAndSettle();
    final k =
        'section.classRating.0/rank-${InteractionStyle.elementKey('Физика')}';
    expect(c.settings.interactions.rules.single.selector, endsWith('$k/title'));
    expect(c.settings.interactions.rules.single.color,0xff076abc);
    expect(w.widget<Text>(find.text('Физика')).style?.color,
        const Color(0xff076abc));
    await w.tap(find.text('Физика'));
    await w.pumpAndSettle();
    await w.tap(find.text('Покрасить здесь…'));
    await w.pumpAndSettle();
    await w.tap(find.text('Фон блока «Физика»'));
    await w.pumpAndSettle();
    await w.tap(find.text('Отмена'));
    await w.pumpAndSettle();
    expect(c.settings.interactions.rules.length, 1);
    // Exit coloring mode through the interception sheet: the studio banner
    // sits under the overlay, so every tap goes through paint-or-press.
    await w.tap(find.text('Физика'));
    await w.pumpAndSettle();
    await w.tap(find.text('Готово — выйти из режима'));
    await w.pumpAndSettle();
    await w.tap(find.text('Физика'));
    await w.pumpAndSettle();
    expect(find.text('Закрыть'), findsOneWidget);
  });
  testWidgets(
      'marks offers opposite subview; GPA can be hidden without enabling extras',
      (w) async {
    final c = AppController(storage: _Memory());
    await c.updateSettings(c.settings.copyWith(showOverallGpa: false));
    c.setStudioMode(StudioMode.gestures);
    await w.pumpWidget(MaterialApp(
        home: TabDestinations(
            open: (_) {}, child: MarksScreen(ctrl: c, onOpenSettings: () {}))));
    expect(find.text('Общий средний балл'), findsNothing);
    await w.dragFrom(const Offset(190, 310), const Offset(-115, 0));
    await w.pumpAndSettle();
    expect(find.text('Перейти в «Школа»'), findsOneWidget);
    await w.tap(find.widgetWithText(ListTile, 'По датам'));
    await w.pumpAndSettle();
    await w.tap(find.text('Готово'));
    await w.pumpAndSettle();
    await w.dragFrom(const Offset(190, 310), const Offset(-115, 0));
    await w.pumpAndSettle();
    expect(find.text('История оценок пуста'), findsOneWidget);
  });
  testWidgets('placement dialog drafts until Save, supports both and neither',
      (w) async {
    final c = AppController(storage: _Memory());
    const tile = SchoolTileId.classRating;
    await w.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    onPressed: () => chooseShortcutPlacement(ctx, c, tile),
                    child: const Text('Редактор'))))));
    Future<void> click(String title) async {
      await w.tap(find.text(title));
      await w.pumpAndSettle();
    }

    await click('Редактор');
    await click('Школа');
    await click('Отмена');
    expect(c.settings.placementsOf(tile), isEmpty);
    await click('Редактор');
    await click('Школа');
    await click('Оценки');
    await click('Сохранить');
    expect(c.settings.placementsOf(tile), {NavTabId.school, NavTabId.marks});
  });
  test(
      'system browser form limited to official diary; unsupported lesson kinds and missing IDs fall back',
      () {
    expect(AnswerTarget.forLesson('42').uri.path, endsWith('/42_normal'));
    expect(AnswerTarget.forLesson('42', source: 'EC').uri.path,
        endsWith('/42_ec'));
    expect(AnswerTarget.forLesson('other-42').uri, AnswerTarget.assignments);
    expect(AnswerTarget.forLesson('3', source: 'EVENTS').uri,
        AnswerTarget.assignments);
    expect(AnswerTarget.isOfficialForm(AnswerTarget.assignments), true);
    for (final u in [
      'https://other.mos.ru/diary/',
      'https://school.mos.ru.fake.org/diary/',
      'http://school.mos.ru/diary/',
      'https://school.mos.ru/help/',
      'https://a@school.mos.ru/diary/'
    ]) {
      expect(AnswerTarget.isOfficialForm(Uri.parse(u)), false);
    }
  });
  testWidgets(
      'no account: answer action explains requirement without launching file picker',
      (w) async {
    final c = AppController(storage: _Memory());
    await w.pumpWidget(MaterialApp(
        home: Scaffold(body: AnswerButton(c, AnswerTarget.forLesson('1')))));
    await w.tap(find.text('Прикрепить файл к ДЗ'));
    await w.pumpAndSettle();
    expect(find.text('Открыть МЭШ'), findsNothing);
    expect(find.textContaining('нужен дневник ученика'), findsOneWidget);
  });
}
