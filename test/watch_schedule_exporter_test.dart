import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/watch_schedule_exporter.dart';

void main() {
  group('WatchScheduleExporter', () {
    LessonItem lesson({
      String subject = 'Геометрия',
      String start = '08:30',
      String end = '09:15',
      String room = ' 305 ',
      String teacher = 'Иванова  И. И.',
      String homework = '  №122–124  ',
      List<MarkItem> marks = const [],
      bool canceled = false,
    }) {
      return LessonItem(
        id: '1',
        subjectName: subject,
        date: '2026-12-16',
        startTime: start,
        endTime: end,
        room: room,
        teacherName: teacher,
        homeworkText: homework,
        marks: marks,
        isCanceled: canceled,
      );
    }

    MarkItem mark(
      String raw, {
      int? numeric,
      String date = '2026-12-16',
      String created = '2026-12-16T10:00:00',
      bool point = false,
    }) {
      return MarkItem(
        id: raw,
        rawValue: raw,
        numericValue: numeric,
        date: date,
        createdAt: created,
        isPoint: point,
      );
    }

    test('exports 7 calendar days from today with weekday labels', () {
      final byDate = <String, List<LessonItem>>{
        '2026-12-16': [lesson()],
        '2026-12-18': [lesson(subject: 'Физика', start: '', end: '10:20:00')],
      };
      final payload = WatchScheduleExporter.build(
        now: DateTime(2026, 12, 16, 22, 38),
        lessonsForDate: (iso) => byDate[iso] ?? const [],
      );

      expect(payload['type'], 'schedule');
      expect(payload['version'], 1);
      expect(payload['generatedAt'], contains('2026-12-16T22:38'));
      final days = payload['days'] as List;
      expect(days.length, 7);
      expect(days.first['date'], '2026-12-16');
      expect(days.last['date'], '2026-12-22');
      expect(
        days.map((d) => (d as Map)['weekday']).toList(),
        ['Ср', 'Чт', 'Пт', 'Сб', 'Вс', 'Пн', 'Вт'],
      );

      final firstLesson = (days.first['lessons'] as List).single as Map;
      expect(firstLesson, {
        'time': '08:30',
        'endTime': '09:15',
        'subject': 'Геометрия',
        'room': '305',
        'teacher': 'Иванова И. И.',
        'grade': null,
        'homework': '№122–124',
      });

      final fridayLesson = (days[2]['lessons'] as List).single as Map;
      expect(fridayLesson['time'], '10:20');

      // Payload must survive JSON round-trip for the interconnect channel.
      final decoded = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
      expect((decoded['days'] as List).length, 7);
    });

    test('picks the latest valid 1..5 mark and ignores points/labels', () {
      final payload = WatchScheduleExporter.build(
        now: DateTime(2026, 12, 16),
        lessonsForDate: (iso) => iso == '2026-12-16'
            ? [
                lesson(
                  marks: [
                    mark('4', numeric: 4, date: '2026-12-14'),
                    mark('5*', numeric: 5, date: '2026-12-16'),
                    mark('•', numeric: 2, date: '2026-12-17', point: true),
                  ],
                ),
                lesson(
                  subject: 'Алгебра',
                  homework: '',
                  marks: [
                    mark('•', numeric: 2, date: '2026-12-16', point: true),
                    mark('н/а', date: '2026-12-16'),
                  ],
                ),
              ]
            : const [],
      );
      final firstDay = payload['days'][0] as Map<String, dynamic>;
      final lessons = firstDay['lessons'] as List;
      expect((lessons[0] as Map)['grade'], 5);
      expect((lessons[0] as Map)['homework'], '№122–124');
      expect((lessons[1] as Map)['grade'], isNull);
      expect((lessons[1] as Map)['homework'], isNull);
    });

    test('falls back to rawValue digit when numericValue is missing', () {
      final payload = WatchScheduleExporter.build(
        now: DateTime(2026, 12, 16),
        lessonsForDate: (iso) => iso == '2026-12-16'
            ? [
                lesson(marks: [mark('3*', date: '2026-12-16')]),
              ]
            : const [],
      );
      final item = ((payload['days'][0] as Map)['lessons'] as List).single;
      expect((item as Map)['grade'], 3);
    });

    test('Sunday through Saturday, duplicate rows and separate periods', () {
      final result = WatchScheduleExporter.build(
        now: DateTime(2026, 12, 20),
        lessonsForDate: (date) => date == '2026-12-21'
            ? [
                lesson(),
                lesson(end: '09:15:00'),
                lesson(start: '09:30', end: '10:15')
              ]
            : [],
      );
      expect(result['days'].last['date'], '2026-12-26');
      expect(result['days'][0]['lessons'], isEmpty);
      final monday = result['days'][1]['lessons'] as List;
      expect(monday.length, 2);
      expect(monday.last['endTime'], '10:15');
    });

    test(
        'matches by date and lesson, omits ambiguous assignments and private links',
        () {
      final one = lesson(homework: '');
      const two = LessonItem(
          id: '2',
          subjectName: 'Геометрия',
          date: '2026-12-16',
          startTime: '10:00',
          endTime: '10:45');
      final tasks = [
        for (final id in ['a', 'b'])
          HomeworkItem(
              id: id,
              subjectName: 'Геометрия',
              lessonId: 2,
              description: 'Задача 12',
              dueDate: two.date),
        HomeworkItem(
            id: 'c',
            subjectName: 'Геометрия',
            description: 'Неясно',
            dueDate: two.date),
        const HomeworkItem(
            id: 'd',
            subjectName: 'Геометрия',
            lessonId: 1,
            description: 'Другой день',
            dueDate: '2026-12-17'),
        HomeworkItem(
            id: 'e',
            subjectName: 'Геометрия',
            lessonId: 1,
            description: '',
            dueDate: two.date,
            attachments: const [
              LessonAttachment(id: 'file', name: 'Задачи.pdf', url: 'private')
            ]),
      ];
      final result = WatchScheduleExporter.homeworkForDay([one, two], tasks);
      expect(result[one], 'Задачи.pdf');
      expect(result[two], 'Задача 12');
    });

    test('skips lessons without a subject name', () {
      final payload = WatchScheduleExporter.build(
        now: DateTime(2026, 12, 16),
        lessonsForDate: (iso) => iso == '2026-12-16'
            ? [lesson(subject: '   '), lesson(subject: 'История')]
            : const [],
      );
      final lessons = (payload['days'][0] as Map)['lessons'] as List;
      expect(lessons.length, 1);
      expect((lessons.single as Map)['subject'], 'История');
    });
  });
}
