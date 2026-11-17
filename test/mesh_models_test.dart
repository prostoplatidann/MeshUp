import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';

void main() {
  group('MESH Models', () {
    test('extracts token and role from CookieManager strings', () {
      final session = AuthSession.parseFromCookies({
        'https://school.mos.ru/':
            'aupd_token=eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjQ3OTAwMDAwMDB9.sig; aupd_current_role=student:12345; profile_id=987654',
      });
      expect(session, isNotNull);
      expect(session!.role, 'student');
      expect(session.roleId, '12345');
      expect(session.profileId, 987654);
      expect(session.isExpired, isFalse);
    });

    test('distinguishes ЦДЗ test from secondary learn material', () {
      const testMat = CdzMaterial(
        id: '1',
        uuid: 'uuid-test',
        title: 'Тест',
        type: 'test_spec_binding',
        actionId: 2,
        selectedMode: 'execute',
      );
      const videoMat = CdzMaterial(
        id: '2',
        uuid: 'uuid-vid',
        title: 'Видеоурок',
        type: 'atomic_object',
        actionId: 1,
        selectedMode: 'learn',
      );
      expect(testMat.isTest, isTrue);
      expect(videoMat.isTest, isFalse);
      expect(videoMat.isSecondaryMaterial, isTrue);
    });

    test('parses LRS score badge and meal complex price', () {
      final lrs = LrsResult.fromJson({
        'material_id': 'uuid-test',
        'status': 'passed',
        'score': {'raw': 9, 'max': 10, 'scaled': 0.9},
      });
      expect(lrs.isCompleted, isTrue);
      expect(lrs.badgeText, '9/10 (90%)');

      final meal = MealComplex.fromJson({
        'id': 42,
        'name': 'Горячий завтрак 1–11 кл.',
        'price': 14550,
        'items': [
          {'title': 'Омлет', 'weight': 160, 'calories': 220},
        ],
      });
      expect(meal.kind, 'breakfast');
      expect(meal.priceRub, 145.5);
      expect(meal.calories, 220);
    });
  });
}
