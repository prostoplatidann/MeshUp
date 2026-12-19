import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/ui/widgets/mark_badge.dart';

void main() {
  test('Mark colors survive export and import without transparency', () {
    final s = AppSettings.fromJson(const AppSettings().copyWith(
      markFills: {'5': 0x112233},
      outlineMarks: true,
      markOutlineColor: 0x998877,
    ).toJson());
    expect(s.markFills, {'5': 0xff112233});
    expect(s.outlineMarks, isTrue);
    expect(s.markOutlineColor, 0xff998877);
    expect(s.copyWith(clearMarkOutlineColor: true).markOutlineColor, isNull);
    expect(AppSettings.fromJson({}).markFills, isEmpty);
  });

  testWidgets('Grade fill, weight and outline stay legible on a colored lesson',
      (tester) async {
    for (final fill in [Colors.black, Colors.white]) {
      final ink = fill == Colors.black ? Colors.white : Colors.black;
      await tester.pumpWidget(MaterialApp(
          home: ColoredBox(
              color: Colors.red,
              child: Center(
                  child: MarkTileBadge(
                mark: const MarkItem(rawValue: '5', numericValue: 5, weight: 2),
                settings: AppSettings(
                    markFills: {'5': fill.toARGB32()},
                    outlineMarks: true,
                    showWeightedGpa: true),
              )))));
      final box = tester
          .widget<Container>(find.descendant(
              of: find.byType(MarkTileBadge), matching: find.byType(Container)))
          .decoration as BoxDecoration;
      expect(box.color, fill);
      expect(box.border!.top.color, ink);
      for (final value in ['5', '2']) {
        expect(tester.widget<Text>(find.text(value)).style!.color, ink);
      }
    }
  });

  testWidgets('A grade gets an edge when its fill matches the lesson color', (
    tester,
  ) async {
    const fill = Color(0xff263238);
    for (final backdrop in [fill, Colors.white, null]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MarkTileBadge(
            mark: const MarkItem(rawValue: '5', numericValue: 5),
            settings: const AppSettings(markFills: {'5': 0xff263238}),
            backdrop: backdrop,
          ),
        ),
      );
      final tile = tester.widget<Container>(
        find.descendant(
          of: find.byType(MarkTileBadge),
          matching: find.byType(Container),
        ),
      );
      final box = tile.decoration as BoxDecoration;
      expect(box.color, fill);
      expect(box.border?.top.color, backdrop == fill ? Colors.white : null);
      expect(tester.widget<Text>(find.text('5')).style!.color, Colors.white);
    }
  });
}
