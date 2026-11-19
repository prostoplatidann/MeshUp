import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/studio/studio_host.dart';
import 'package:meshup_app/ui/studio/studio_block.dart';
import 'package:meshup_app/ui/screens/homeworks_screen.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

void main() {
  testWidgets(
      'default horizontal navigation works on real screens; training offers homework filters and safe cancel',
      (w) async {
    final c = AppController(storage: _Memory());
    Future<void> show(Widget screen) => w.pumpWidget(MaterialApp(
        home: ListenableBuilder(listenable: c, builder: (_, child) => screen)));
    Future<void> swipe(bool left) async {
      await w.dragFrom(const Offset(400, 390), Offset(left ? -240 : 240, 0));
      await w.pumpAndSettle();
    }

    await show(HomeworksScreen(ctrl: c));
    await swipe(true);
    expect(c.settings.homeworkFilter, HomeworkFilter.tomorrow);
    await swipe(true);
    expect(c.settings.homeworkFilter, HomeworkFilter.withCdz);
    await swipe(false);
    expect(c.settings.homeworkFilter, HomeworkFilter.tomorrow);
    c.setStudioMode(StudioMode.gestures);
    await w.pumpAndSettle();
    await swipe(false);
    for (final label in ['Предстоящие', 'На завтра', 'С ЦДЗ'])
      expect(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.text(label)),
          findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Отмена'), findsOneWidget);
    await w.tap(find.text('Отмена'));
    await w.pumpAndSettle();
    expect(c.settings.interactions.bindings, isEmpty);
    c.setStudioMode(StudioMode.off);
    await c.updateSettings(c.settings.copyWith(
        compactCards: true, homeworkFilterLayout: HomeworkFilterLayout.hidden));
    await w.pumpAndSettle();
    await swipe(true);
    expect(c.settings.homeworkFilterLayout, HomeworkFilterLayout.hidden);
    expect(c.settings.homeworkFilter, HomeworkFilter.tomorrow);
    await show(MarksScreen(ctrl: c, onOpenSettings: () {}));
    await swipe(true);
    expect(w.widget<StudioHost>(find.byType(StudioHost)).area, 'marks.byDate');
    await swipe(false);
    expect(
        w.widget<StudioHost>(find.byType(StudioHost)).area, 'marks.bySubject');
    final start = c.selectedDate;
    await show(
        ScheduleScreen(ctrl: c, onOpenProfile: () {}, onOpenSchoolFood: () {}));
    await w.pumpAndSettle();
    await w.fling(find.byType(PageView), const Offset(-540, 0), 1200);
    await w.pumpAndSettle();
    expect(c.selectedDate, DateTime(start.year, start.month, start.day + 1));
    await w.pumpWidget(const SizedBox());
  });
  testWidgets(
      'tap-to-edit changes matching lesson names, not other subjects or the original tap',
      (w) async {
    final c = AppController(storage: _Memory())
      ..setStudioMode(StudioMode.labels);
    var opened = '';
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StudioHost(
                ctrl: c,
                area: 'schedule',
                child: Column(children: [
                  for (final e in const [
                    ('a', 'Физика'),
                    ('b', 'Физика'),
                    ('c', 'Алгебра')
                  ])
                    StudioBlock(
                        id: e.$1,
                        label: e.$2,
                        role: 'lesson',
                        subject: e.$2,
                        day: '2026-11-18',
                        builder: (bg) => TextButton(
                            onPressed: () => opened = e.$1,
                            child: StudioText('title', e.$2, lesson: true)))
                ])))));
    await w.tap(find.text('Физика').first);
    await w.pumpAndSettle();
    await w.tap(find.text('Только этот элемент'));
    await w.pumpAndSettle();
    await w.tap(find.text('Все похожие · всегда').last);
    await w.pumpAndSettle();
    await w.enterText(find.byType(TextField), 'Механика');
    await w.tap(find.text('Применить'));
    await w.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('Механика'), findsNWidgets(2));
    expect(find.text('Физика'), findsNWidgets(2));
    expect(find.text('Алгебра'), findsOneWidget);
    await w.tap(find.text('Механика').first);
    await w.pumpAndSettle();
    await w.tap(find.byType(Checkbox));
    await w.pump();
    await w.tap(find.text('Применить'));
    await w.pumpAndSettle();
    expect(find.text('Физика'), findsNothing);
    await w.tap(find.text('Готово'));
    await w.pumpAndSettle();
    await w.tap(find.text('Механика').last);
    await w.pumpAndSettle();
    expect(opened, 'b');
  });
}
