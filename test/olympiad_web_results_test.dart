import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/services/olympiad_web_results.dart';

void main() {
  test('imports visible municipal scores and keeps theory and practice distinct', () {
    final raw = jsonEncode(jsonEncode([
      {
        'title': 'Муниципальный этап по математике',
        'url': '/contests/mathematics/result',
        'text': 'Муниципальный этап по математике\n01.12.2026\nБаллы: 0 из 40',
      },
      {
        'text': 'Муниципальный этап по ТТ и ТТ Практика\nБаллы: 20,5 / 30',
      },
      {
        'text': 'Муниципальный этап по ТТ и ТТ Теория\nРезультат: 12',
      },
      {
        'text': 'Муниципальный этап по физике\nЗарегистрирован',
      },
    ]));
    final result = parseMeshWebResults(raw, Uri.parse('https://school.mos.ru/contests'));
    expect(result.map((event) => event.score), [0, 20.5, 12]);
    expect(result.map((event) => event.id).toSet(), hasLength(3));
    expect(result.first.startDate, '2026-12-01');
    expect(result.first.maxScore, 40);
    expect(result.first.contestId, 'mathematics');
    expect(result[1].name, contains('Практика'));
    expect(result[2].name, contains('Теория'));
  });
}
