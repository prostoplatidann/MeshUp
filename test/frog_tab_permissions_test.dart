import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/frog_presence.dart';

void main() {
  test(
      'seven tab permissions migrate independently and calendar follows school',
      () {
    final old = FrogLifeOptions.decode({
      'speech': true,
      'gradeReactions': true,
      'mediaReactions': false,
    });
    for (final p in FrogLifeOptions.places) {
      expect(old.movementAllowed(p), isTrue);
      expect(old.speechAllowed(p), isTrue);
    }
    final user = old
        .withTab('grades', movement: false)
        .withTab('reader', comments: false)
        .withTab('school', movement: false, comments: false);
    final after =
        AppSettings.fromJson(AppSettings(frogLife: user).toJson()).frogLife;
    expect(after, user);
    expect(after.movementAllowed('grades'), isFalse);
    expect(after.speechAllowed('grades'), isTrue);
    expect(after.movementAllowed('reader'), isTrue);
    expect(after.speechAllowed('reader'), isFalse);
    expect(after.movementAllowed('calendar'), isFalse);
    expect(after.speechAllowed('calendar'), isFalse);
    expect(after.movementAllowed('schedule'), isTrue);
    expect(after.speechAllowed('schedule'), isTrue);
    expect(after.copyWith(speech: false).speechAllowed('grades'), isFalse);
    expect(after.copyWith(speech: false).tabSpeechAllowed('grades'), isTrue);
    expect(after.movementAllowed('unknown'), isFalse);
    expect(after.speechAllowed('unknown'), isFalse);
    expect(after.mediaReactions, isFalse);
  });
}
