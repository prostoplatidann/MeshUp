import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/controller.dart';
import 'package:meshup_app/features/frog_guide/progress_store.dart';
import 'package:meshup_app/features/frog_guide/scenarios/scenarios.dart';
import 'package:meshup_app/core/services/app_updater_service.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/diary_guide.dart';

class CheckCtrl extends AppController {
  CheckCtrl() : super(storage: SettingsService());
  @override
  bool isAuthenticated = true;
  @override
  bool isAppLocked = false;
  @override
  bool isDemo = false;
  @override
  bool authExpiredNotice = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('unchanged availability gate, including expired and demo', () {
    final c = CheckCtrl();
    expect(DiaryGuide.available(c, automatic: true), isTrue);
    c.isDemo = true;
    expect(DiaryGuide.available(c), isTrue);
    expect(DiaryGuide.available(c, automatic: true), isFalse);
    c.isAppLocked = true;
    expect(DiaryGuide.available(c), isFalse);
    c.isAppLocked = false;
    c.authExpiredNotice = true;
    expect(DiaryGuide.available(c), isFalse);
    c.authExpiredNotice = false;
    c.isAuthenticated = false;
    c.isDemo = false;
    expect(DiaryGuide.available(c), isFalse);
    c.dispose();
  });
  test('exact changelog section kept independent from walkthrough', () {
    const v = AppUpdaterService.currentVersion;
    expect(
        DiaryGuide.currentNotes(
            '## ${v}0\nWrong\n## $v (date)\r\n- **New**\r\n## Old\nOther'),
        '• New');
    expect(DiaryGuide.currentNotes('## Old\nOther'), isEmpty);
  });
  test('legacy marker is never a completion; decline is offered only once',
      () async {
    SharedPreferences.setMockInitialValues({FrogProgressStore.legacy: '0.3'});
    final c = FrogController(FrogProgressStore(), '1');
    await c.automatic(readNotes: () async => '');
    expect(c.phase, FrogPhase.offer);
    expect(c.history!.done, isEmpty);
    c.decline();
    await c.store.flushed;
    c.dispose();
    final b = FrogController(FrogProgressStore(), '1');
    await b.automatic(readNotes: () async => '');
    expect(b.phase, FrogPhase.hidden);
    expect(b.history!.declined, contains('intro'));
    await b.reset();
    await b.automatic(readNotes: () async => '');
    expect(b.phase, FrogPhase.offer);
    b.dispose();
  });
  test(
      'accept, real event only, skip single, pause, restore, complete and replay',
      () async {
    SharedPreferences.setMockInitialValues({});
    final c = FrogController(FrogProgressStore(), '1');
    await c.automatic(readNotes: () async => '');
    c.accept();
    expect(c.step.id, 'goSchedule');
    c.action('lesson.open');
    expect(c.step.id, 'goSchedule');
    c.action('navigation.schedule');
    expect(c.step.id, 'lesson');
    c.advance();
    expect(c.step.id, 'lessonDetails');
    c.action('navigation.profile');
    expect(c.phase, FrogPhase.hidden);
    await c.store.flushed;
    c.dispose();
    final d = FrogController(FrogProgressStore(), '1');
    await d.manual('intro', resume: true);
    expect(d.step.id, 'lessonDetails');
    while (d.phase == FrogPhase.step) {
      d.advance();
    }
    expect(d.history!.done, contains('intro'));
    expect(d.history!.active, isEmpty);
    await d.manual('calculator');
    expect(d.step.id, 'goMarks');
    d.decline();
    expect(d.history!.declined, contains('calculator'));
    d.dispose();
  });
  test(
      'unknown update shows plain notes, known update selects only a curated mini-tour',
      () async {
    SharedPreferences.setMockInitialValues({});
    final c = FrogController(FrogProgressStore(), 'old');
    await c.manual('intro');
    c.decline();
    await c.store.flushed;
    final d = FrogController(FrogProgressStore(), 'next');
    await d.automatic(readNotes: () async => 'Новые цвета');
    d.accept();
    expect(d.phase, FrogPhase.notes);
    expect(d.notes, 'Новые цвета');
    d.pause();
    await d.store.flushed;
    final e = FrogController(FrogProgressStore(), '1.11.1-beta.1');
    await e.automatic(
        readNotes: () async => throw StateError('must not parse steps'));
    e.accept();
    expect(e.tour.id, 'release-picker');
    expect(e.step.id, 'goProfile');
    c.dispose();
    d.dispose();
    e.dispose();
  });
  test('demo is manual-only and never reads or writes real progress', () async {
    final initial = GuideHistory()
      ..version = 'old'
      ..active = 'intro'
      ..step = 'lesson';
    SharedPreferences.setMockInitialValues(
        {FrogProgressStore.key: initial.encode()});
    final c = FrogController(FrogProgressStore(demo: true), '1');
    await c.automatic(readNotes: () async => '');
    expect(c.phase, FrogPhase.hidden);
    await c.manual('interface');
    c.decline();
    await c.store.flushed;
    expect(
        (await SharedPreferences.getInstance())
            .getString(FrogProgressStore.key),
        initial.encode());
    c.dispose();
  });
  test('interrupted pending start cannot revive a closed guide', () async {
    SharedPreferences.setMockInitialValues({});
    final c = FrogController(FrogProgressStore(), '1');
    final f = c.manual('intro');
    c.pause();
    await f;
    expect(c.phase, FrogPhase.hidden);
    for (final tour in tours.values) {
      expect(tour.steps.map((s) => s.id).toSet().length, tour.steps.length);
    }
    c.dispose();
  });
}
