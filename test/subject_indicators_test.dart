import 'package:meshup_app/features/marks/subject_goal_row.dart';
import 'package:meshup_app/features/marks/goal_math.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/features/marks/subject_indicators.dart';

void main() {
  testWidgets('A GPA goal can be met before attestation at large text sizes',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: SizedBox(
            width: 264,
            child: Column(children: [
              AttestationBadgeRow(
                status: const AttestationStatus(
                  currentCount: 3,
                  minRequired: 4,
                  recommendedCount: 5,
                  workloadHint: '2 часа в неделю',
                ),
                displayMode: 'min_only',
                onTap: () {},
              ),
              const SubjectGoalRow(
                label: '5',
                status: SubjectGoalStatus(
                    goal: SubjectGoal(grade: 5, threshold: 4.5),
                    currentAvg: 5,
                    reached: true,
                    fivesNeeded: 0,
                    fraction: 1),
                colorize: true,
              ),
            ]),
          ),
        ),
      ),
    ));
    for (final text in ['Цель по баллу достигнута', 'ещё 1 оценка (3 из 4)']) {
      final label = find.textContaining(text);
      expect(label, findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse);
    }
    expect(tester.takeException(), isNull);
  });
}
