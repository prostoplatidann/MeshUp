import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/utils/virtual_marks_math.dart';
import 'package:meshup_app/features/marks/goal_math.dart';
import 'package:meshup_app/features/marks/subject_goal_editor.dart';
import 'package:meshup_app/features/marks/subject_goal_row.dart';

void main() {
  group('SubjectGoalRow', () {
    testWidgets('shows goal label, remaining fives and edit callback',
        (tester) async {
      final status = SubjectGoalMath.evaluate(
        const MarksStats(
          average: 3.33,
          totalWeightedSum: 10,
          totalWeight: 3,
          countedCount: 3,
        ),
        SubjectGoal.forGrade(4),
      )!;
      var edited = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(12),
              child: SubjectGoalRow(
                status: status,
                label: SubjectGoalMath.goalLabel(status.goal),
                colorize: true,
                onEdit: () => edited++,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Цель 4 · от 3.50'), findsOneWidget);
      expect(find.textContaining('ещё 1 пятёрка (×1) до 3.50'), findsOneWidget);
      await tester.tap(find.byTooltip('Изменить цель'));
      expect(edited, 1);
    });

    testWidgets('shows reached state for a custom threshold', (tester) async {
      final status = SubjectGoalMath.evaluate(
        const MarksStats(
          average: 4.0,
          totalWeightedSum: 12,
          totalWeight: 3,
          countedCount: 3,
        ),
        const SubjectGoal(grade: 4, threshold: 3.75),
      )!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SubjectGoalRow(
              status: status,
              label: 'Цель 4 · от 3.75',
              colorize: true,
            ),
          ),
        ),
      );

      expect(find.text('Цель 4 · от 3.75'), findsOneWidget);
      expect(find.text('Цель по баллу достигнута'), findsOneWidget);
      expect(find.byTooltip('Изменить цель'), findsNothing);
    });

    testWidgets('fits at large text sizes on a narrow card', (tester) async {
      final pending = SubjectGoalMath.evaluate(
        const MarksStats(
          average: 3.33,
          totalWeightedSum: 10,
          totalWeight: 3,
          countedCount: 3,
        ),
        SubjectGoal.forGrade(4),
      )!;
      final reached = SubjectGoalMath.evaluate(
        const MarksStats(
          average: 4.0,
          totalWeightedSum: 12,
          totalWeight: 3,
          countedCount: 3,
        ),
        SubjectGoal.forGrade(4),
      )!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: SizedBox(
                width: 264,
                child: Column(
                  children: [
                    SubjectGoalRow(
                      status: pending,
                      label: SubjectGoalMath.goalLabel(pending.goal),
                      colorize: true,
                      onEdit: () {},
                    ),
                    SubjectGoalRow(
                      status: reached,
                      label: SubjectGoalMath.goalLabel(reached.goal, overall: true),
                      colorize: true,
                      onEdit: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      for (final text in [
        'Цель 4 · от 3.50',
        'Общая цель 4 · от 3.50',
        'Цель по баллу достигнута',
        'пятёрка',
      ]) {
        final label = find.textContaining(text).first;
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
        );
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('GoalEditorSheet', () {
    Widget host({
      required ValueChanged<GoalEditorResult> onSave,
      SubjectGoal initial = const SubjectGoal(grade: 4, threshold: 3.5),
      bool allowInherit = true,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: GoalEditorSheet(
            title: 'Цель по предмету',
            subtitle: 'Алгебра',
            initial: initial,
            allowInherit: allowInherit,
            onSave: onSave,
            onCancel: () {},
          ),
        ),
      );
    }

    String thresholdText(WidgetTester tester) => tester
        .widget<TextField>(find.byKey(const ValueKey('goal-threshold-field')))
        .controller!
        .text;

    testWidgets('grade 3/4/5 presets update the editable threshold',
        (tester) async {
      GoalEditorResult? saved;
      await tester.pumpWidget(host(onSave: (r) => saved = r));

      expect(thresholdText(tester), '3.50');

      await tester.tap(find.byKey(const ValueKey('goal-grade-5')));
      await tester.pump();
      expect(thresholdText(tester), '4.50');

      await tester.tap(find.byKey(const ValueKey('goal-grade-3')));
      await tester.pump();
      expect(thresholdText(tester), '2.50');

      await tester.tap(find.byKey(const ValueKey('goal-grade-4')));
      await tester.pump();
      expect(thresholdText(tester), '3.50');
      expect(saved, isNull);

      await tester.tap(find.byKey(const ValueKey('goal-save-button')));
      await tester.pump();
      expect(saved!.useGeneral, isFalse);
      expect(saved!.goal, const SubjectGoal(grade: 4, threshold: 3.5));
    });

    testWidgets('explicit custom threshold with comma is saved', (tester) async {
      GoalEditorResult? saved;
      await tester.pumpWidget(host(onSave: (r) => saved = r));

      await tester.enterText(
        find.byKey(const ValueKey('goal-threshold-field')),
        '3,75',
      );
      await tester.tap(find.byKey(const ValueKey('goal-save-button')));
      await tester.pump();

      expect(saved!.goal, const SubjectGoal(grade: 4, threshold: 3.75));
    });

    testWidgets('invalid threshold is rejected with a message', (tester) async {
      GoalEditorResult? saved;
      await tester.pumpWidget(host(onSave: (r) => saved = r));

      await tester.enterText(
        find.byKey(const ValueKey('goal-threshold-field')),
        '6.0',
      );
      await tester.tap(find.byKey(const ValueKey('goal-save-button')));
      await tester.pump();

      expect(saved, isNull);
      expect(find.text('Порог должен быть от 2.50 до 5.00'), findsOneWidget);
    });

    testWidgets('inherit button clears the subject-specific goal',
        (tester) async {
      GoalEditorResult? saved;
      await tester.pumpWidget(host(onSave: (r) => saved = r));

      await tester.tap(find.byKey(const ValueKey('goal-inherit-button')));
      await tester.pump();
      expect(saved!.useGeneral, isTrue);
      expect(saved!.goal, isNull);
    });

    testWidgets('general goal editor has no inherit action', (tester) async {
      GoalEditorResult? saved;
      await tester.pumpWidget(
        host(
          onSave: (r) => saved = r,
          initial: const SubjectGoal(grade: 5, threshold: 4.5),
          allowInherit: false,
        ),
      );

      expect(thresholdText(tester), '4.50');
      expect(find.byKey(const ValueKey('goal-inherit-button')), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('goal-threshold-field')),
        '4.25',
      );
      await tester.tap(find.byKey(const ValueKey('goal-save-button')));
      await tester.pump();
      expect(saved!.goal, const SubjectGoal(grade: 5, threshold: 4.25));
    });
  });
}
