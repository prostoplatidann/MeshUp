import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/ui/widgets/clickable_homework_text.dart';

void main() {
  test('lesson preferences round-trip independently of tests', () {
    for (final mode in LessonMaterialMode.values) {
      final s = const AppSettings().copyWith(materialMode: mode);
      final copy = AppSettings.fromJson(s.toJson());
      expect(copy.materialMode, mode);
      expect(copy.showCdzButtons, isTrue);
    }
    expect(AppSettings.fromJson({}).materialMode, LessonMaterialMode.original);
    expect(LessonMaterialMode.numbered.title('Другое', 1), 'Материал 2');
  });

  testWidgets('short homework link keeps destination and recognizer', (tester) async {
    const url = 'https://example.org/a/b?c=1';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ClickableHomeworkText(text: 'Открыть $url!')),
    ));
    final rich = tester.widget<Text>(find.byType(Text).first);
    final span = rich.textSpan as TextSpan;
    expect(span.toPlainText(includeSemanticsLabels: false), 'Открыть example.org!');
    final link = span.children!.whereType<TextSpan>().firstWhere(
      (s) => s.recognizer != null,
    );
    expect(link.semanticsLabel, url);
  });
}
