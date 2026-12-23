import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/features/local_reader/reader_store.dart';
import 'package:meshup_app/ui/screens/homeworks_screen.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';
import 'package:meshup_app/ui/widgets/lesson_detail_sheet.dart';

import 'reader_attachment_test.dart' as fixture;

/// The real screen widgets receive a synthetic diary. Only the data source and
/// Android file handoff are mocked; every path begins at visible screen controls.
class _DiaryFixture extends fixture.FixtureCtrl {
  _DiaryFixture(super.api);

  static const subject = 'Учебный пример';
  static const homeworkAttachment = LessonAttachment(
    id: 'synthetic-homework',
    name: 'Задание.TXT',
    url: 'https://school.mos.ru/synthetic/homework?fixture=1',
  );

  @override
  List<LessonItem> lessonsForDate(String isoDate) => isoDate == selectedIso
      ? [
          LessonItem(
            id: '123',
            subjectName: subject,
            date: isoDate,
            startTime: '09:00',
            endTime: '09:45',
            homeworkText: 'Прочитайте учебный пример.',
            attachments: const [fixture.att],
            detailsLoaded: true,
          ),
        ]
      : const [];

  @override
  List<HomeworkItem> get homeworks => [
        HomeworkItem(
          id: 'synthetic-hw',
          subjectName: subject,
          description: 'Прочитайте прикреплённый учебный пример.',
          dueDate: selectedIso,
          attachments: const [homeworkAttachment],
        ),
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const reader = ReaderStore.channel;
  const native = MethodChannel('ru.meshup/native');
  final calls = <MethodCall>[];
  final nativeCalls = <MethodCall>[];
  late fixture.FixtureApi api;
  late _DiaryFixture ctrl;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    nativeCalls.clear();
    api = fixture.FixtureApi();
    ctrl = _DiaryFixture(api);
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      return true;
    });
    messenger.setMockMethodCallHandler(native, (call) async {
      nativeCalls.add(call);
      return true;
    });
  });
  tearDown(() {
    ctrl.dispose();
    messenger.setMockMethodCallHandler(reader, null);
    messenger.setMockMethodCallHandler(native, null);
  });

  void viewport(WidgetTester t) {
    t.view.physicalSize = const Size(420, 920);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Finder inLesson(String name) => find.descendant(
      of: find.byType(LessonDetailSheet), matching: find.text(name));
  Future<void> tapAttachment(WidgetTester t, String name,
      {bool inSheet = false}) async {
    final visible = inSheet ? inLesson(name) : find.text(name);
    expect(visible, findsOneWidget);
    await t.ensureVisible(visible);
    await t.tap(visible);
    await t.pumpAndSettle();
    expect(find.text('Как открыть вложение?'), findsOneWidget);
    expect(find.text('Читать здесь'), findsOneWidget);
    expect(find.text('Другое приложение'), findsOneWidget);
    expect(find.text('Отмена'), findsOneWidget);
  }

  void noIo() {
    expect(api.urls, isEmpty);
    expect(calls, isEmpty);
    expect(nativeCalls, isEmpty);
  }

  testWidgets(
      'real schedule card → attachment choice → cancel → local reader → back',
      (t) async {
    viewport(t);
    await t.pumpWidget(MaterialApp(
      home: ScheduleScreen(
        ctrl: ctrl,
        onOpenProfile: () {},
        onOpenSchoolFood: () {},
      ),
    ));
    await t.pumpAndSettle();
    expect(find.byType(ScheduleScreen), findsOneWidget);
    final lesson = find.text(_DiaryFixture.subject);
    expect(lesson, findsOneWidget);
    await t.tap(lesson);
    await t.pumpAndSettle();
    expect(find.byType(LessonDetailSheet), findsOneWidget);
    await tapAttachment(t, fixture.att.name, inSheet: true);
    noIo();
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(find.text('Как открыть вложение?'), findsNothing);
    expect(find.byType(LessonDetailSheet), findsOneWidget);
    noIo();

    await tapAttachment(t, fixture.att.name, inSheet: true);
    await fixture.chooseInternal(t);
    expect(
        find.text('Временное чтение · не сохранено на полку'), findsOneWidget);
    expect(find.textContaining('Синтетическое вложение для проверки.'),
        findsOneWidget);
    expect(api.urls, [fixture.att.url]);
    expect(api.limits, [2 * 1024 * 1024]);
    expect(calls, isEmpty);
    expect(nativeCalls, isEmpty);

    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Временное чтение · не сохранено на полку'), findsNothing);
    expect(find.byType(LessonDetailSheet), findsOneWidget);
    expect(inLesson(fixture.att.name), findsOneWidget);
    expect(api.urls, [fixture.att.url]);
    expect(calls, isEmpty);
    expect(nativeCalls, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'real homework screen → attachment choice → cancel → explicit Android handoff',
      (t) async {
    viewport(t);
    await t.pumpWidget(MaterialApp(home: HomeworksScreen(ctrl: ctrl)));
    await t.pumpAndSettle();
    expect(find.byType(HomeworksScreen), findsOneWidget);
    final attachment = _DiaryFixture.homeworkAttachment;
    await tapAttachment(t, attachment.name);
    noIo();
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    noIo();
    expect(find.text('Как открыть вложение?'), findsNothing);
    expect(find.text(attachment.name), findsOneWidget);

    await tapAttachment(t, attachment.name);
    noIo();
    await t.tap(find.text('Другое приложение'));
    await t.pumpAndSettle();
    expect(find.text('Временное чтение · не сохранено на полку'), findsNothing);
    expect(find.text(attachment.name), findsOneWidget);
    expect(api.urls, [attachment.url]);
    expect(api.limits, [2 * 1024 * 1024]);
    expect(calls.map((x) => x.method), ['openAttachmentExternal']);
    final args = calls.single.arguments as Map;
    expect(args.keys.toSet(), {'owner', 'name', 'bytes', 'ttlMs'});
    expect(args['name'], 'document.txt');
    expect(args.values, isNot(contains(attachment.name)),
        reason: 'the external viewer does not receive the school filename');
    expect(args['bytes'], api.data);
    expect(args['ttlMs'], 120000);
    expect(args['owner'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(nativeCalls, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
