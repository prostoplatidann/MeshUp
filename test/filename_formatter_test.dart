import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/utils/filename_formatter.dart';

void main() {
  group('MeshUpFilenameFormatter', () {
    test('formats filename with default Russian template', () {
      const cfg = FilenameConfig();
      final result = MeshUpFilenameFormatter.formatDownloadName(
        'Рабочий лист.pdf',
        const FilenameMeta(
          subject: 'Русский язык',
          teacher: 'Ганабова Оксана Анатольевна',
        ),
        cfg,
        nowDate: DateTime(2026, 11, 16),
      );
      expect(
        result,
        'Рабочий лист — Русский язык — Ганабова О.А. — 16.11.2026.pdf',
      );
    });

    test('sanitizes illegal characters and supports custom order + separator', () {
      const cfg = FilenameConfig(
        tokens: ['date', 'subject', 'filename', 'teacher', 'day'],
        enabled: {
          'filename': true,
          'subject': true,
          'teacher': false,
          'date': true,
          'day': false,
        },
        separator: '_',
        dateFormat: 'iso',
      );
      final result = MeshUpFilenameFormatter.formatDownloadName(
        'Задания: вариант*1?.docx',
        const FilenameMeta(subject: 'Алгебра/9А'),
        cfg,
        nowDate: DateTime(2026, 11, 16),
      );
      expect(result, '2026-11-16_Алгебра_9А_Задания_ вариант_1_.docx');
    });

    test('formats teacher in short, full, and last modes', () {
      expect(
        MeshUpFilenameFormatter.formatTeacher('Гуляева Татьяна Владимировна', 'short'),
        'Гуляева Т.В.',
      );
      expect(
        MeshUpFilenameFormatter.formatTeacher('Гуляева Татьяна Владимировна', 'full'),
        'Гуляева Татьяна Владимировна',
      );
      expect(
        MeshUpFilenameFormatter.formatTeacher('Гуляева Татьяна Владимировна', 'last'),
        'Гуляева',
      );
    });
  });
}
