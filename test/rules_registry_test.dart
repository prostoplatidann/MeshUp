import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/rules_registry_screen.dart';
import 'package:meshup_app/ui/studio/scoped_editor.dart';
import 'package:meshup_app/ui/studio/studio_block.dart';
import 'package:meshup_app/ui/studio/studio_host.dart';
import 'package:meshup_app/ui/studio/studio_pick.dart';
import 'package:meshup_app/ui/studio/studio_surface.dart';
import 'package:meshup_app/ui/studio/tab_destinations.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

void main() {
  test('rename rules keep their readable note and can be replaced or removed', () {
    const first = DisplayTarget('p/a/title', 'p/subject/xyz/title', '2026-11-19',
        defaultSelector: 'p/subject/xyz/title',
        alternatives: {
          'p/subject/xyz/title': 'Название «Алгебра» во всём дневнике'
        });
    final style = const InteractionStyle().setRule(
        first, const RuleWindow(DisplayPeriod.always), DisplayEffect.label,
        label: 'Математика',
        note: 'Текст «Алгебра»',
        family: first.defaultSelector);
    final saved = InteractionStyle.fromJson(style.toJson());
    final rule = saved.rules.single;
    expect(rule.note, 'Текст «Алгебра»');
    expect(rule.selector, 'p/subject/xyz/title');
    expect(saved.resolve(first, DisplayEffect.label)?.label, 'Математика');
    expect(saved.removeRule(rule.key).rules, isEmpty);
    final swapped = saved.setRule(
        first,
        const RuleWindow(DisplayPeriod.day, '2026-11-19', '2026-11-19'),
        DisplayEffect.label,
        label: 'Матем',
        note: 'Текст «Алгебра»',
        replaceKey: rule.key);
    expect(swapped.rules, hasLength(1));
    expect(swapped.rules.single.window.period, DisplayPeriod.day);
    expect(swapped.rules.single.note, 'Текст «Алгебра»');
  });

  test('gesture assignment can be unbound by its stored key', () {
    final style = const InteractionStyle()
        .bind('schedule', SwipeSide.right, null, 'day.next')
        .bind('olympiads', SwipeSide.left, 'lesson', 'hit.open');
    final key = InteractionStyle.bindingKey('schedule', SwipeSide.right);
    expect(style.unbindKey(key).bindings,
        {'olympiads/lesson:left': 'hit.open'});
    expect(style.unbindKey('nope/lesson:right').bindings, style.bindings);
  });

  test('registry decodes stored keys, actions and selectors', () {
    final parsed = parseBindingKey('olympiads/lesson:left');
    expect(parsed!.area, 'olympiads');
    expect(parsed.role, 'lesson');
    expect(parsed.side, SwipeSide.left);
    expect(parseBindingKey('broken'), isNull);
    expect(actionLabel('day.next'), contains('следующий день'));
    expect(actionLabel('tab.1'), 'Вкладка 2');
    expect(actionLabel('filter.tomorrow'), 'Задания: На завтра');
    expect(areaLabel('schedule'), 'Расписание');
    expect(areaLabel('section.classRating.0'), 'Разделы МЭШ');
    expect(windowLabel(const RuleWindow(DisplayPeriod.always)),
        'Все похожие · всегда');
    expect(windowLabel(const RuleWindow(DisplayPeriod.occurrence)),
        'Только этот элемент');
    expect(describeSelector('123/schedule/lesson-abc/bg'),
        'Фон блока · Расписание');
    expect(describeSelector('schedule/lesson-abc/bg'), 'Фон блока · Расписание');
    expect(describeSelector('chrome/nav/tab.school'), 'Подпись · нижняя панель');
    expect(areaActionIds('olympiads'), ['tab.0', 'tab.1']);
    expect(areaActionIds('school'), isEmpty);
  });

  testWidgets('rename editor defaults to «всегда» and diary-wide scope', (w) async {
    const target = DisplayTarget(
        'p/schedule/lesson-a/title', 'p/schedule/lesson-abc/title', '2026-11-19',
        defaultSelector: 'p/subject/alg/title',
        alternatives: {
          'p/subject/alg/title': 'Название «Алгебра» во всём дневнике'
        });
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ScopedEditor(
                key: const ValueKey('label'),
                title: 'Алгебра',
                similar: 'Такие подписи: «Алгебра»',
                target: target,
                isLabel: true,
                lesson: true))));
    expect(find.text('Все похожие · всегда'), findsOneWidget);
    expect(find.text('Название «Алгебра» во всём дневнике'), findsOneWidget);
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ScopedEditor(
                key: const ValueKey('color'),
                title: 'Алгебра',
                similar: 'Такие подписи: «Алгебра»',
                target: target,
                isLabel: false,
                lesson: false))));
    expect(find.text('Только этот элемент'), findsOneWidget);
  });

  testWidgets('chrome caption follows the shared color rules', (w) async {
    final c = AppController(storage: _Memory());
    await c.updateSettings(c.settings.copyWith(
        interactions: const InteractionStyle().setRule(
            DisplayTarget('chrome/nav/tab.school', 'chrome/nav/tab.school',
                '2026-11-19',
                alternatives: {'chrome/nav/all': 'Все кнопки нижней панели'}),
            const RuleWindow(DisplayPeriod.always),
            DisplayEffect.color,
            color: 0xff00cc66,
            family: 'chrome/nav/tab.school')));
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StudioChromeText(
                c, 'nav', 'tab.school', 'Школа',
                allLabel: 'Все кнопки нижней панели'))));
    expect(w.widget<Text>(find.text('Школа')).style?.color,
        const Color(0xff00cc66));
    final unpainted = AppController(storage: _Memory());
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StudioChromeText(
                unpainted, 'nav', 'tab.school', 'Школа',
                allLabel: 'Все кнопки нижней панели'))));
    expect(w.widget<Text>(find.text('Школа')).style?.color, isNull);
  });

  testWidgets('coloring mode asks paint-or-press and can press the button',
      (w) async {
    final c = AppController(storage: _Memory())..setStudioMode(StudioMode.colors);
    var pressed = 0;
    await w.pumpWidget(MaterialApp(
        home: StudioSurface(
            ctrl: c,
            child: Scaffold(
                body: Center(
                    child: TextButton(
                        onPressed: () => pressed++,
                        child: const Text('Кнопка')))))));
    await w.tap(find.text('Кнопка'));
    await w.pumpAndSettle();
    expect(find.text('Покрасить или нажать кнопку?'), findsOneWidget);
    expect(pressed, 0);
    await w.tap(find.text('Нажать кнопку под пальцем'));
    await w.pumpAndSettle();
    await w.pump(const Duration(milliseconds: 120));
    await w.pumpAndSettle();
    expect(pressed, 1);
    c.setStudioMode(StudioMode.off);
    await w.pumpAndSettle();
    await w.tap(find.text('Кнопка'));
    await w.pumpAndSettle();
    expect(pressed, 2);
  });

  testWidgets('coloring mode works when the surface sits above the navigator',
      (w) async {
    // The real app installs StudioSurface in MaterialApp.builder, above the
    // root Navigator; sheets must still open from a context below it.
    final c = AppController(storage: _Memory())..setStudioMode(StudioMode.colors);
    var pressed = 0;
    await w.pumpWidget(MaterialApp(
        builder: (_, child) =>
            StudioSurface(ctrl: c, child: child ?? const SizedBox.shrink()),
        home: Scaffold(
            body: Center(
                child: TextButton(
                    onPressed: () => pressed++,
                    child: const Text('Кнопка'))))));
    await w.tap(find.text('Кнопка'));
    await w.pumpAndSettle();
    expect(find.text('Покрасить или нажать кнопку?'), findsOneWidget);
    await w.tap(find.text('Нажать кнопку под пальцем'));
    await w.pumpAndSettle();
    await w.pump(const Duration(milliseconds: 120));
    await w.pumpAndSettle();
    expect(pressed, 1);
  });

  testWidgets('paint lookup reaches captions in the real builder layout',
      (w) async {
    // Mirrors main.dart: StudioSurface in MaterialApp.builder above the root
    // Navigator. The paint lookup must reuse the window hit test — a lookup
    // pinned to the boundary render object missed captions on the device.
    final c = AppController(storage: _Memory())..setStudioMode(StudioMode.colors);
    await w.pumpWidget(MaterialApp(
        builder: (context, child) => ColoredBox(
            color: const Color(0xff101418),
            child: MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.0)),
                child: Stack(fit: StackFit.expand, children: [
                  Offstage(
                      offstage: false,
                      child: ExcludeFocus(
                          child: TabDestinations(
                              open: (_) {},
                              child: StudioSurface(
                                  ctrl: c,
                                  child: child ?? const SizedBox.shrink())))),
                ]))),
        home: Scaffold(
            body: Center(
                child: MetaData(
                    metaData: const StudioElement(
                        DisplayTarget('t1', 't1', '2026-11-19'),
                        '',
                        'Физика',
                        'Такие подписи',
                        text: true),
                    behavior: HitTestBehavior.translucent,
                    child: const Text('Физика'))))));
    await w.tap(find.text('Физика'));
    await w.pumpAndSettle();
    expect(find.text('Покрасить или нажать кнопку?'), findsOneWidget);
    await w.tap(find.text('Покрасить здесь…'));
    await w.pumpAndSettle();
    // One caption under the finger: the chooser is skipped, the editor opens.
    expect(find.byType(ScopedEditor), findsOneWidget);
    expect(find.text('Здесь нет подписей для окраски'), findsNothing);
  });

  testWidgets('long-press on a caption offers paint and rename',
      (w) async {
    final c = AppController(storage: _Memory());
    await w.pumpWidget(MaterialApp(
        home: StudioSurface(
            ctrl: c,
            child: Scaffold(
                body: Center(
                    child: Builder(
                        builder: (context) => StudioChromeText.auto(context,
                            'settings', 'РАЗДЕЛ ДЕНЬ',
                            groupLabel: 'Заголовки разделов настроек')))))));
    await w.longPress(find.text('РАЗДЕЛ ДЕНЬ'));
    await w.pumpAndSettle();
    expect(find.text('Раскрасить элемент…'), findsOneWidget);
    await w.tap(find.text('Переименовать текст…'));
    await w.pumpAndSettle();
    expect(find.byType(ScopedEditor), findsOneWidget);
  });

  testWidgets('long-press on a diary card can paint its background',
      (w) async {
    final c = AppController(storage: _Memory());
    await w.pumpWidget(MaterialApp(
        builder: (_, child) => StudioSurface(ctrl: c, child: child!),
        home: Scaffold(
            body: StudioHost(
                ctrl: c,
                area: 'schedule',
                child: Center(
                    child: StudioBlock(
                        id: 'lesson-1',
                        role: 'lesson',
                        label: 'Физика',
                        builder: (color) => Card(
                            color: color,
                            child: const Padding(
                                padding: EdgeInsets.all(24),
                                child: StudioText('title', 'Физика')))))))));
    await w.longPress(find.text('Физика'));
    await w.pumpAndSettle();
    await w.tap(find.text('Раскрасить элемент…'));
    await w.pumpAndSettle();
    expect(find.text('Текст «Физика»'), findsOneWidget);
    await w.tap(find.text('Фон блока «Физика»'));
    await w.pumpAndSettle();
    expect(find.byType(ScopedEditor), findsOneWidget);
  });

  testWidgets('chrome title long press renames through the shared editor',
      (w) async {
    final c = AppController(storage: _Memory());
    await w.pumpWidget(MaterialApp(
        home: Scaffold(
            appBar: AppBar(
                title: ChromeTitle(c, 'homeworks', 'Задания',
                    style: const TextStyle(fontSize: 20))),
            body: const SizedBox.shrink())));
    await w.longPress(find.text('Задания'));
    await w.pumpAndSettle();
    expect(find.text('Что сделать с «Задания»?'), findsOneWidget);
    await w.tap(find.text('Переименовать текст…'));
    await w.pumpAndSettle();
    await w.enterText(find.byType(TextField), 'Мои задания');
    await w.pump();
    await w.tap(find.text('Применить'));
    await w.pumpAndSettle();
    final rule = c.settings.interactions.rules.single;
    expect(rule.effect, DisplayEffect.label);
    expect(rule.label, 'Мои задания');
    expect(rule.selector, 'chrome/appbar/homeworks');
    expect(find.text('Мои задания'), findsOneWidget);
  });
}
