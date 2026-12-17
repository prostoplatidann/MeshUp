import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/rules_registry_screen.dart';
import 'package:meshup_app/ui/studio/scoped_editor.dart';
import 'package:meshup_app/ui/widgets/mesh_color_picker.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

/// Hosts [showMeshColorPicker] behind a button so tests can await its result.
Future<void> _pumpPickerHost(
    WidgetTester w, Color initial, void Function(Color?) save) async {
  await w.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              save(await showMeshColorPicker(context, initialColor: initial));
            },
            child: const Text('Открыть'),
          ),
        ),
      ),
    ),
  ));
  await w.tap(find.text('Открыть'));
  await w.pumpAndSettle();
}

void main() {
  testWidgets('picker shows pad, hue strip, swatches, preview and cancels',
      (w) async {
    var called = false;
    Color? result = const Color(0xff123456);
    await _pumpPickerHost(w, const Color(0xff3e61c4), (c) {
      called = true;
      result = c;
    });
    expect(find.text('Выбор цвета'), findsOneWidget);
    expect(find.byKey(MeshColorPicker.svKey), findsOneWidget);
    expect(find.byKey(MeshColorPicker.hueKey), findsOneWidget);
    expect(find.byKey(MeshColorPicker.previewKey), findsOneWidget);
    expect(find.byKey(MeshColorPicker.hexKey), findsOneWidget);
    expect(find.text('#3E61C4'), findsOneWidget);
    for (var i = 0; i < MeshColorPicker.swatches.length; i++) {
      expect(find.byKey(MeshColorPicker.swatchKey(i)), findsOneWidget);
    }
    await w.tap(find.byKey(MeshColorPicker.cancelKey));
    await w.pumpAndSettle();
    expect(called, isTrue);
    expect(result, isNull);
    expect(find.text('Выбор цвета'), findsNothing);
  });

  testWidgets('dragging the saturation/value pad and hue strip changes color',
      (w) async {
    Color? result;
    await _pumpPickerHost(w, const Color(0xff0000ff), (c) => result = c);
    expect(find.text('#0000FF'), findsOneWidget);
    final sv = w.getRect(find.byKey(MeshColorPicker.svKey));
    final pad = await w.startGesture(sv.center);
    await w.pump();
    await pad.moveTo(sv.center + const Offset(8, 0));
    await w.pump();
    // Top-left corner: zero saturation, full value → white.
    await pad.moveTo(Offset(sv.left - 10, sv.top - 10));
    await w.pump();
    expect(find.text('#FFFFFF'), findsOneWidget);
    // Top-right corner: full saturation, full value → the current hue.
    await pad.moveTo(Offset(sv.right + 10, sv.top - 10));
    await w.pump();
    expect(find.text('#0000FF'), findsOneWidget);
    await pad.up();
    await w.pump();

    final hue = w.getRect(find.byKey(MeshColorPicker.hueKey));
    final strip = await w.startGesture(hue.center);
    await w.pump();
    await strip.moveTo(hue.center + const Offset(-8, 0));
    await w.pump();
    await strip.moveTo(Offset(hue.left - 10, hue.center.dy));
    await w.pump();
    expect(find.text('#FF0000'), findsOneWidget);
    await strip.up();
    await w.pumpAndSettle();

    await w.tap(find.byKey(MeshColorPicker.confirmKey));
    await w.pumpAndSettle();
    expect(result, const Color(0xffff0000));
    expect(find.text('Выбор цвета'), findsNothing);
  });

  testWidgets('swatches update the preview and keep the initial transparency',
      (w) async {
    Color? result;
    await _pumpPickerHost(w, const Color(0x803e61c4), (c) => result = c);
    expect(find.text('#3E61C4'), findsOneWidget);
    expect(find.text('Прозрачность: 50%'), findsOneWidget);
    // Swatch 4 is #715BB1.
    await w.tap(find.byKey(MeshColorPicker.swatchKey(4)));
    await w.pump();
    expect(find.text('#715BB1'), findsOneWidget);
    final preview = w
        .widget<Container>(find.byKey(MeshColorPicker.previewKey))
        .decoration as BoxDecoration;
    expect(preview.color!.toARGB32() & 0xffffff, 0x715bb1);
    expect(preview.color!.a, closeTo(0x80 / 255, 0.002));
    await w.tap(find.byKey(MeshColorPicker.confirmKey));
    await w.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.toARGB32() & 0xffffff, 0x715bb1);
    expect(result!.a, closeTo(0x80 / 255, 0.002));
  });

  testWidgets('scoped editor opens the shared picker and keeps the hex option',
      (w) async {
    await w.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ScopedEditor(
          title: 'Алгебра',
          similar: 'Такие подписи: «Алгебра»',
          target:
              DisplayTarget('p/a/title', 'p/subject/alg/title', '2026-11-19'),
          isLabel: false,
          lesson: false,
        ),
      ),
    ));
    await w.tap(find.text('Выбрать цвет…'));
    await w.pumpAndSettle();
    expect(find.text('Выбор цвета'), findsOneWidget);
    // The editor starts without a color, so the picker opens on the fallback.
    expect(find.text('#3E61C4'), findsOneWidget);
    await w.tap(find.byKey(MeshColorPicker.swatchKey(2)));
    await w.pump();
    await w.tap(find.byKey(MeshColorPicker.confirmKey));
    await w.pumpAndSettle();
    expect(find.text('Выбор цвета'), findsNothing);
    final field = w.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '#AA454B');
    final apply =
        w.widget<FilledButton>(find.widgetWithText(FilledButton, 'Применить'));
    expect(apply.onPressed, isNotNull);
  });

  testWidgets('registry color dialogs save the shared picker result',
      (w) async {
    final c = AppController(storage: _Memory());
    await c.updateSettings(c.settings.copyWith(
        interactions: const InteractionStyle()
            .setRule(
                const DisplayTarget('schedule/lesson-abc/bg',
                    'schedule/lesson-abc/bg', '2026-11-19',
                    alternatives: {'schedule/all/bg': 'Все блоки расписания'}),
                const RuleWindow(DisplayPeriod.always),
                DisplayEffect.color,
                color: 0xff3e61c4,
                family: 'schedule/lesson-abc/bg')
            .paint('schedule/lesson-abc/title', 0xff238069)));
    await w.pumpWidget(MaterialApp(home: RulesRegistryScreen(ctrl: c)));
    await w.pumpAndSettle();

    await w.tap(find.text('Фон блока · Расписание'));
    await w.pumpAndSettle();
    await w.tap(find.text('Выбрать цвет…'));
    await w.pumpAndSettle();
    expect(find.text('Выбор цвета'), findsOneWidget);
    expect(w.widget<Text>(find.byKey(MeshColorPicker.hexKey)).data, '#3E61C4');
    await w.tap(find.byKey(MeshColorPicker.swatchKey(1)));
    await w.pump();
    await w.tap(find.byKey(MeshColorPicker.confirmKey));
    await w.pumpAndSettle();
    final field = w.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '#238069');
    await w.tap(find.widgetWithText(FilledButton, 'Сохранить'));
    await w.pumpAndSettle();
    expect(c.settings.interactions.rules.single.color, 0xff238069);

    await w.tap(find.text('Название · Расписание'));
    await w.pumpAndSettle();
    await w.tap(find.text('Выбрать цвет…'));
    await w.pumpAndSettle();
    expect(w.widget<Text>(find.byKey(MeshColorPicker.hexKey)).data, '#238069');
    await w.tap(find.byKey(MeshColorPicker.swatchKey(2)));
    await w.pump();
    await w.tap(find.byKey(MeshColorPicker.confirmKey));
    await w.pumpAndSettle();
    expect(w.widget<TextField>(find.byType(TextField)).controller!.text,
        '#AA454B');
    await w.tap(find.widgetWithText(FilledButton, 'Сохранить'));
    await w.pumpAndSettle();
    expect(c.settings.interactions.colors['schedule/lesson-abc/title'],
        0xffaa454b);
  });
}
